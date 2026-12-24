# Host hardening

Read by the **Host | Hardening** job (`ansible/playbooks/deployment/host-hardening.yaml`), which runs the `host_hardening` role on every host in `host_hardening`. Every option and its default is in [the role's defaults](../../ansible/roles/host_hardening/defaults/main.yaml).

## What every host gets

- SSH accepts keys and certificates only: password and keyboard-interactive logins are off.
- Root cannot log in over SSH (`PermitRootLogin no`). Admins log in as themselves and use sudo.
- Root's password is locked, so nobody becomes root by password (`su`, console).
- Unused default accounts (`host_hardening_remove_users`, default `debian`) are removed with their home folders.
- Key-only accounts (`host_hardening_no_password_users`, default `ansible`) have no usable password.
- Admin accounts keep their passwords: sudo asks for them, and they are the console way in when SSH is down.

- A weekly Lynis audit (`lynis_audit` role, Sundays around 04:00 host time) reports the hardening index, warning and suggestion counts and one `lynis_warning{test=...}` series per warning, through Alloy's textfile collector (needs the monitoring client). Each finding is also logged, one line each, so the full reports are in Loki (`{unit="lynis-audit.service"}`, kept for the log retention period). The first audit runs straight after the role is applied. Tests that don't apply go in `lynis_audit_skip_tests`.

The settings go in `/etc/ssh/sshd_config.d/10-hardening.conf`, which sshd reads before cloud-init's own file, so they win.

## Safety checks

- Before changing anything, the last 30 days of sshd logs are searched for logins the new settings would refuse (password logins, root logins, accounts due for removal). If there are any, the run stops and lists them: give those users a key first, or set `host_hardening_force: true`.
- Before sshd reloads, it is asked how it would treat this run's own login; if that would be refused, or another sshd file overrides the settings, the file comes back out and the run fails.
- A check-mode run shows the file it would write and runs the log search, so it lists anything that would break.

Leave out hosts whose own tooling needs password or root SSH, such as hypervisors and storage appliances.
