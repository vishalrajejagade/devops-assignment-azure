#!/usr/bin/env bash
# Creates a GitHub repository from this folder and pushes it.
# Requires the GitHub CLI (https://cli.github.com) logged in: gh auth login
set -euo pipefail
REPO_NAME="${1:-devops-assignment}"
VISIBILITY="${2:---public}"   # use --private and add the reviewer as a collaborator if preferred

cd "$(dirname "$0")/.."
[ -d .git ] || git init -b main
git add -A
git commit -m "DevOps assignment: Terraform on Azure: VM fleet, remote state, cross-subscription RBAC, least-privilege CI roles, bug fix" || true
gh repo create "$REPO_NAME" "$VISIBILITY" --source=. --remote=origin --push
gh repo view "$REPO_NAME" --json url -q .url
