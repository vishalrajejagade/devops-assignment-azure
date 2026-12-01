# DevOps Assignment — Terraform on Microsoft Azure

Solutions to the five tasks, implemented on Azure. The brief is written in AWS terms;
**[NOTES.md](NOTES.md)** starts with a table mapping each AWS service to the Azure one used,
then has every written answer and design decision.

| Task | What | Where |
|---|---|---|
| 1 | 5 Linux VMs from one variable, Premium SSD v2 (io1/io2 equivalent), tags, `prevent_destroy` + delete lock, ID/IP outputs | `modules/vm-fleet/`, `vm-fleet/` |
| 2 | Remote state in Azure Blob Storage with blob-lease locking | `bootstrap-state/`, `vm-fleet/backend.tf` |
| 3 | Entra ID groups/users/service principals, roleA, roleB (managed identity), roleC across subscriptions | `identity-cross-subscription/` |
| 4 | Least-privilege custom roles for the `ci` identity | `policies/` |
| 5 | The brief's broken AWS snippet fixed, plus the same bugs in Azure | `bugfix/aws/`, `bugfix/azure/` |

## Layout

```
.
├── modules/vm-fleet/              # reusable module (Task 1)
├── vm-fleet/                      # root: network + module + azurerm backend (Tasks 1-2)
├── bootstrap-state/               # creates the state storage account + container (Task 2)
├── identity-cross-subscription/   # Entra ID + RBAC across subscriptions A and B (Tasks 3-4)
├── policies/                      # ci custom role templates + rendered JSON (Task 4)
├── bugfix/aws, bugfix/azure       # Task 5
├── scripts/                       # validate.py, generate-ssh-keys.sh, publish-to-github.sh
├── .github/workflows/validate.yml # CI: fmt, init, validate, tflint, checkov
└── NOTES.md
```

## How to run

Prerequisites: Terraform >= 1.5, Azure CLI signed in (`az login`) with Owner on both
subscriptions and rights to create Entra ID users, groups and app registrations.

```bash
# SSH keys for the five VMs
./scripts/generate-ssh-keys.sh

# Task 2 first: create the remote-state storage (local state, run once)
terraform -chdir=bootstrap-state init
terraform -chdir=bootstrap-state apply

# Tasks 1 + 2: the VM fleet using the azurerm backend
terraform -chdir=vm-fleet init
terraform -chdir=vm-fleet plan        # terraform.tfvars.json is loaded automatically
terraform -chdir=vm-fleet apply
terraform -chdir=vm-fleet output instance_ids
terraform -chdir=vm-fleet output private_ips

# Tasks 3 + 4: identities and RBAC in subscriptions A and B
terraform -chdir=identity-cross-subscription init
terraform -chdir=identity-cross-subscription apply
```

Replace the placeholder subscription IDs, tenant ID, domain and globally unique names
(storage accounts, registry) with real values first. The `location` must support
availability zones and Premium SSD v2 (for example `eastus`, `westeurope`,
`centralindia`). The Task 4 roles are assigned on an existing registry, Container App and
artifacts container; create those or point the `ci_*` variables at yours.

## Validation

```bash
python3 scripts/validate.py
```

Checks HCL syntax and `terraform fmt` alignment, every JSON file and custom role, that each
role template renders to the committed JSON, and each task requirement (5 VMs with different
sizes / OS disk types / sizes / SSH keys, a provisioned-IOPS disk within Azure's limits,
`prevent_destroy` and a delete lock on exactly one VM, azurerm backend, roleC assigned to
roleB only on one container, no wildcard or write actions for CI, both Task 5 fixes). When
`terraform` is on the PATH it also runs `fmt -check`, `init -backend=false` and `validate`
for every root.

GitHub Actions runs `terraform fmt`, `init`/`validate` on every root, `scripts/validate.py`
and `tflint` on every push, plus an advisory `checkov` security scan.
