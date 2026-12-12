# Host hardening

Read by the **Host | Hardening** job (`ansible/playbooks/deployment/host-hardening.yaml`), which runs the `host_hardening` role on every host in `host_hardening`. Every option and its default is in [the role's defaults](../../ansible/roles/host_hardening/defaults/main.yaml).

## What every host gets

- SSH accepts keys and certificates only: password and keyboard-interactive logins are off.
- Root cannot log in over SSH (`PermitRootLogin no`). Admins log in as themselves and use sudo.

The settings go in `/etc/ssh/sshd_config.d/10-hardening.conf`, which sshd reads before cloud-init's own file, so they win.

## Safety checks

- Before changing anything, the last 30 days of sshd logs are searched for logins the new settings would refuse (password logins, root logins). If there are any, the run stops and lists them: give those users a key first, or set `host_hardening_force: true`.
- Before sshd reloads, it is asked how it would treat this run's own login; if that would be refused, or another sshd file overrides the settings, the file comes back out and the run fails.
- A check-mode run shows the file it would write and runs the log search, so it lists anything that would break.

Leave out hosts whose own tooling needs password or root SSH, such as hypervisors and storage appliances.
