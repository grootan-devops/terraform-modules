terraform {
  # 1.11.0: write-only arguments (passwords_wo) and ephemeral variables.
  required_version = ">= 1.11.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}
