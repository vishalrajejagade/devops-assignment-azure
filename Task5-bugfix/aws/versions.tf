terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# roleC lives in Account B, so this configuration must run with Account B credentials.
provider "aws" {
  region              = "us-east-1"
  profile             = "account-b"
  allowed_account_ids = ["111111111111"]
}
