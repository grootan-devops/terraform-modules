terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "appconfig" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/appconfig?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "checkout"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  environments = {
    dev = {}
  }

  profiles = {
    flags = {
      type = "AWS.AppConfig.FeatureFlags"
      hosted = {
        content = jsonencode({
          version = "1"
          flags   = { new-checkout = { enabled = false } }
          values  = {}
        })
      }
    }
  }

  deployments = {
    flags-dev = {
      environment = "dev"
      profile     = "flags"
      strategy    = "AppConfig.AllAtOnce"
    }
  }
}

output "application_id" {
  value = module.appconfig.application_id
}
