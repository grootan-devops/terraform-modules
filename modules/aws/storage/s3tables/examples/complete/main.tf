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

# In a real stack these come from security/kms (arn), the role modules (arn) and
# integration/sns (arn). Placeholders are shown.
locals {
  kms_key_arn      = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  alerts_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
}

module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3tables?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
  kms_key_arn = local.kms_key_arn

  table_bucket = {
    force_destroy = false
    maintenance = {
      unreferenced_file_removal = {
        status            = "enabled"
        unreferenced_days = 3
        non_current_days  = 10
      }
    }
  }

  namespaces = ["sales", "web_events"]

  bucket_policy = {
    create = true
    readers = {
      analyst = "arn:aws:iam::111122223333:role/shop-prod-analyst"
    }
    writers = {
      etl = "arn:aws:iam::111122223333:role/shop-prod-etl"
    }
    statements = {
      Steward = {
        actions = ["s3tables:PutTableBucketMaintenanceConfiguration"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-prod-steward"]
          },
        ]
        resources = ["bucket"]
      }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = local.alerts_topic_arn
  }

  tags = {
    Team = "data"
  }
}

output "table_bucket_arn" {
  value = module.lake.arn
}

output "namespaces" {
  value = module.lake.namespaces
}

output "writer_policy_json" {
  value = module.lake.writer_policy_json
}
