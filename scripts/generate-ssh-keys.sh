#!/usr/bin/env bash
# Creates one SSH key pair per VM, matching vm-fleet/terraform.tfvars.json.
set -euo pipefail
for k in web-01-key app-01-key db-primary-key cache-01-key batch-01-key; do
  [ -f "$HOME/.ssh/$k" ] || ssh-keygen -t ed25519 -N "" -C "$k" -f "$HOME/.ssh/$k"
done
