# DevOps Assignment Notes

## Task 1 - VM Provisioning
Created 5 Azure VMs using a single Terraform input map with different VM sizes, disks, and SSH keys.

`db-primary` is protected with `prevent_destroy` to avoid accidental deletion.

## Task 2 - Remote State
Terraform state is stored remotely in Azure Storage.

Azure Blob lease provides state locking and prevents two Terraform operations from changing the same state at the same time.

## Task 3 - Identity and Access
Used Microsoft Entra ID and Azure RBAC as the Azure equivalent of AWS IAM.

Cross-subscription access is limited to the required identity and resource.

### Q1
In production, I would avoid long-lived credentials and use managed identity or workload identity federation.

### Q2
I would grant access to a specific identity instead of the whole account/subscription to follow least privilege.

## Task 4 - Least Privilege
Created CI permissions only for pushing images to ACR, deploying the application, and reading build artifacts from Azure Storage.

Unnecessary delete and administrative permissions are not included.

## Task 5 - Bug Fix
The AWS example incorrectly used `roleB` as a user instead of a role.

The S3 policy was also too broad. It was corrected to allow access only to the required bucket.

The Azure equivalent limits access to the required managed identity and storage container.
