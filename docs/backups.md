# Backups and restores

How each backup is made, where it ends up, how to run one by hand, and how to restore from it. The reasoning behind the layers is in [design.md](../design.md#backups).

| What | Made by | Lands in | Encrypted |
|---|---|---|---|
| GitLab data and configuration | Backup \| Gitlab (`ansible/playbooks/backups/gitlab-backup.yaml`) | `<backup_push_root>/Gitlab` | age |
| Vault data, configuration and TLS files | Backup \| Vault (`ansible/playbooks/backups/vault-backup.yaml`) | `<backup_push_root>/Hashicorp` | age |
| OpenBao cluster (Raft snapshot) | Backup \| OpenBao (`ansible/playbooks/backups/openbao-backup.yaml`), from the runner | `<backup_push_root>/OpenBao` | age; restoring also needs the seal key (kept offline, never with these backups) |
| OPNsense configuration | Backup \| OPNsense (`ansible/playbooks/backups/opnsense-backup.yaml`) | `<backup_push_root>/Opnsense` | age |
| Plex data | Backup \| Plex (`ansible/playbooks/backups/plex-backup.yaml`), relayed by the runner in parts | `<backup_push_root>/Plex` | age |
| Docker volumes | DVBMv3, for every container with a `Backup` label ([docker/dvbm.md](docker/dvbm.md)) | DVBMv3's own storage | DVBMv3 |
| Proxmox VMs | vzdump jobs set by `ansible/playbooks/proxmox/tasks/backup.yaml` (inventory `proxmox_backup`) | The `proxmox_backup` storage | No |

A backup that stops a service opens an Uptime Kuma maintenance window for that host's monitors first and closes it once the service is back (also on failure), with `ansible/playbooks/backups/tasks/kuma_window.yaml`; Plex does this today. DVBMv3 handles its own windows through its Uptime Kuma integration.

The backup server snapshots and replicates the backups dataset, so older copies come from its snapshots, not from the hosts (each host keeps only its newest few).

## The encryption key

The app backups are encrypted with [age](https://github.com/FiloSottile/age) to the public keys in inventory `backup_age_recipients`. Hosts can write backups but never read them back.

- The private key (the whole `AGE-SECRET-KEY-1…` line) is kept in Vault and in an offline password manager. Use the offline copy when Vault itself is what needs restoring.
- Decrypt on an admin workstation, never on a server or the runner. Keep the key in a temporary file, and delete it and every decrypted file when you're done.

```sh
age -d -i key.txt -o out.file in.file.age        # decrypt to a file
age -d -i key.txt in.tar.gz.age | tar -tzf -      # list a gzipped archive without writing it out
```

## Running a backup by hand

Start the matching Semaphore template (Backup | Gitlab, Backup | Vault, Backup | OPNsense, Backup | Plex, or Backup | DVBM Job with the job name). Each one fails loudly if any step fails, and Scheduled Job Alerts reports failed scheduled runs. For a Proxmox VM, use **Backup now** on the VM in the Proxmox UI and pick the backup storage.

## Testing a backup

Do this regularly, and after any change to the backup jobs or the key. It proves the offline key matches the recipients and that the files are complete.

1. Copy the newest file of each kind from the backup share to your workstation.
2. Decrypt each one:
   - OPNsense: decrypt it and check it parses (`xmllint --noout config.xml`, starts with `<opnsense>`).
   - Vault and GitLab configuration: list the archive (`age -d -i key.txt FILE | tar -tzf -`).
   - GitLab data: list it to the end (`age -d -i key.txt FILE | tar -tf - | tail`), which reads the whole archive and catches a truncated file.
3. Delete the key file and anything decrypted.

A full restore test (the GitLab or Vault steps below on a scratch VM) is the next level up.

## Restoring

When several things are down, restore in this order: OPNsense (the network), Proxmox VMs, Vault (everything else reads its secrets), GitLab, then the rest.

### OPNsense

1. Decrypt `opnsense_config_<stamp>.xml.age` to `config.xml`.
2. On a working OPNsense, go to **System > Configuration > Backups**, choose **Restore**, upload `config.xml`, and reboot when asked.
3. On a fresh install, assign just enough interfaces to reach the web UI, then do step 2. The installer can also import a configuration from a USB stick (`/conf/config.xml`).

### Vault

The archive holds Vault's storage folder, configuration and TLS files, with absolute paths. Vault's storage stays encrypted, so the unseal keys are needed after a restore.

1. Build or reach the Vault VM (Terraform project, then the Vault install playbook) so the same paths and the `vault` user exist.
2. Stop Vault: `systemctl stop vault`.
3. Copy the encrypted archive to the VM and unpack it in place as root, from your workstation's decrypt:
   ```sh
   age -d -i key.txt vault_<stamp>.tar.gz.age | ssh <admin>@<vault> 'sudo tar -xzpf - --absolute-names'
   ```
   Move the existing storage folder aside first if you might want it back.
4. Start Vault (`systemctl start vault`) and unseal it with the unseal keys.
5. Check: `vault status` shows unsealed, and a known secret path reads.

### OpenBao

1. Get a running cluster with the same seal key: either the existing members, or rebuilt ones with the key restored from its offline copy onto each seal disk.
2. Decrypt the snapshot: `age -d -i key.txt openbao_<stamp>.snap.age > openbao.snap`.
3. On one member, logged in with a token allowed to restore: `bao operator raft snapshot restore -force openbao.snap`. The other members follow it.
4. Check `bao status` on each member and read one known secret.

### GitLab

GitLab restores only onto the **same GitLab version** that made the backup. Both files from the same run are needed: the configuration archive holds `gitlab-secrets.json`, without which the database's encrypted columns (CI variables, 2FA, tokens) can't be read.

1. Build the VM and install the same GitLab version (`dpkg -l gitlab-ce` on the old host, or the version in the backup's `backup_information.yml`).
2. Restore the configuration:
   ```sh
   age -d -i key.txt gitlab_config_<stamp>.tar.gz.age | ssh <admin>@<gitlab> 'sudo tar -xzpf - -C /etc'
   sudo gitlab-ctl reconfigure
   ```
3. Put the data backup where GitLab looks for it, named as it expects:
   ```sh
   age -d -i key.txt gitlab_data_<stamp>.tar.age | ssh <admin>@<gitlab> 'sudo tee /var/opt/gitlab/backups/<stamp>_gitlab_backup.tar >/dev/null'
   sudo chown git:git /var/opt/gitlab/backups/<stamp>_gitlab_backup.tar
   ```
4. Restore it:
   ```sh
   sudo gitlab-ctl stop puma && sudo gitlab-ctl stop sidekiq
   sudo gitlab-backup restore BACKUP=<stamp>
   sudo gitlab-ctl reconfigure && sudo gitlab-ctl restart
   sudo gitlab-rake gitlab:check SANITIZE=true
   ```
5. Delete the plain `<stamp>_gitlab_backup.tar`; it holds every repository and the database.

The container registry, CI artifacts and job logs are skipped by the backup (`gitlab_backup_skip`); CI rebuilds them.

### Plex

1. Stop Plex: `systemctl stop plexmediaserver`.
2. The backup is stored in parts (`plex_backup_<stamp>.tar.gz.age.part-0000`, `-0001`, …): join them in order and decrypt (`cat plex_backup_<stamp>.tar.gz.age.part-* | age -d -i <key> > plex.tar.gz`), then list it (`tar -tzf`) to see its top folder.
3. Unpack it and copy its items (`Metadata`, `Media`, `Plug-in Support`, `Preferences.xml`, …) over the data folder (`plex_data_dir`).
4. `chown -R plex:plex` the data folder, start Plex, and check the libraries load.

### Docker volumes (DVBMv3)

Restore in DVBMv3 itself: pick the job and backup, and restore. Stop the app's stack in Portainer first so nothing writes while the volume is replaced, then start it again. Portainer Stack Update reports the backup ID it took before each update.

### Proxmox VMs

1. In the Proxmox UI, open the backup storage, choose the backup and **Restore**, or on a node: `qmrestore <file> <vmid>`.
2. Restoring to the same VM ID keeps Terraform's state matching. To test without touching the running VM, restore to a spare ID with networking disconnected, then delete it.
3. Run a Terraform plan for that VM's project afterwards to confirm no drift.
