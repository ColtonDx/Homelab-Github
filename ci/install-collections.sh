#!/bin/sh
# Installs the Ansible collections CI needs: from Galaxy, or from each collection's tagged source when Galaxy is down.
# Versions match runner_collection_pins in ansible/playbooks/deployment/semaphore-runner.yaml.
set -eu

# name, version, source repo and its tag for that version
PINS='
community.general 14.1.0 ansible-collections/community.general 14.1.0
community.hashi_vault 7.1.0 ansible-collections/community.hashi_vault 7.1.0
ansible.posix 2.2.2 ansible-collections/ansible.posix 2.2.2
lucasheld.uptime_kuma 1.2.0 lucasheld/ansible-uptime-kuma 1.2.0
oxlorg.opnsense 26.7.11 O-X-L/ansible-opnsense 26.7.11
netbox.netbox 3.24.0 netbox-community/ansible_modules v3.24.0
community.network 5.1.0 ansible-collections/community.network 5.1.0
ansible.netcommon 8.8.1 ansible-collections/ansible.netcommon v8.8.1
'
# Dependency Galaxy would resolve by itself (ansible.netcommon needs it); only installed from source in the fallback
DEPS='ansible.utils 6.1.1 ansible-collections/ansible.utils v6.1.1'

galaxy_args=$(echo "$PINS" | awk 'NF { printf "%s:==%s ", $1, $2 }')
# shellcheck disable=SC2086
if ansible-galaxy collection install --timeout 30 $galaxy_args; then
  exit 0
fi

echo "Galaxy unavailable; installing the same versions from their source tags" >&2
git_args=$(printf '%s\n%s\n' "$PINS" "$DEPS" | awk 'NF { printf "git+https://github.com/%s.git,%s ", $3, $4 }')
# shellcheck disable=SC2086
ansible-galaxy collection install --no-deps --force $git_args
