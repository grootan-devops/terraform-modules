terraform {
  # 1.11.0: master_password_wo is a write-only argument fed by an ephemeral input variable.
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}
