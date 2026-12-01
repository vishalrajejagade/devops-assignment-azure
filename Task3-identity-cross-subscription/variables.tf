variable "tenant_id" {
  description = "Microsoft Entra tenant that owns both subscriptions."
  type        = string
  default     = "99999999-9999-9999-9999-999999999999"
}

variable "subscription_a_id" {
  description = "Subscription A (the brief's Account A, 000000000000)."
  type        = string
  default     = "00000000-0000-0000-0000-000000000000"
}

variable "subscription_b_id" {
  description = "Subscription B (the brief's Account B, 111111111111)."
  type        = string
  default     = "11111111-1111-1111-1111-111111111111"
}

variable "location" {
  description = "Region for the resources this stack creates."
  type        = string
  default     = "eastus"
}

variable "user_domain" {
  description = "Verified domain for the group2 user principal names."
  type        = string
  default     = "contoso.onmicrosoft.com"
}

variable "programmatic_identities" {
  description = "group1 members: workload identities (service principals), programmatic access only."
  type        = list(string)
  default     = ["engine", "ci"]
}

variable "console_users" {
  description = "group2 members: people with portal + CLI access."
  type        = list(string)
  default     = ["alice.admin", "bob.admin"]
}

variable "ci_github_subject" {
  description = "GitHub OIDC subject allowed to sign in as the ci identity (no secret is ever created)."
  type        = string
  default     = "repo:my-org/my-app:environment:production"
}

variable "shared_storage_account_name" {
  description = "Storage account in subscription B that holds the shared container."
  type        = string
  default     = "stacmeshared111"
}

variable "shared_container_name" {
  description = "The single blob container (the brief's 'single named S3 bucket') roleC can fully access."
  type        = string
  default     = "shared-data"
}

# Task 4 inputs: the existing resources the ci identity may touch (subscription A).
variable "ci_app_resource_group" {
  description = "Resource group that holds the app's registry, Container App and artifacts storage."
  type        = string
  default     = "rg-app"
}

variable "ci_acr_name" {
  description = "Container registry the pipeline pushes to (dedicated to this app)."
  type        = string
  default     = "acrdevopsapp"
}

variable "ci_container_app" {
  description = "Container App the pipeline deploys (the ECS-service equivalent)."
  type        = string
  default     = "ca-app"
}

variable "ci_container_app_environment" {
  description = "Container Apps environment that hosts the app."
  type        = string
  default     = "cae-app"
}

variable "ci_artifacts_storage_account" {
  description = "Storage account holding build artifacts."
  type        = string
  default     = "stbuildartifacts000"
}

variable "ci_artifacts_container" {
  description = "Blob container with build artifacts (read-only for CI)."
  type        = string
  default     = "build-artifacts"
}
