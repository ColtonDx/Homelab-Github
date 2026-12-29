#!/bin/sh
# Installs the Ansible collections in ansible/collection-pins.yaml (the runner's set) from their Git sources, not Galaxy
set -eu

pins=$(python3 -c '
import yaml
for p in yaml.safe_load(open("ansible/collection-pins.yaml"))["collection_pins"]:
    print("git+https://github.com/{}.git,{}".format(p["source"], p["commit"]))
')
# shellcheck disable=SC2086
ansible-galaxy collection install --no-deps $pins
