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

# In a real stack these come from security/kms (arn), storage/s3 (arn, with versioning on and
# SSE-KMS), network/vpc (subnet IDs), the stack's security group, integration/sns (arn) and the
# client roles' own modules. Placeholders are shown.
locals {
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  bucket_kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/abcd1234-12ab-34cd-86ef-1234567890ab"
  bucket_arn         = "arn:aws:s3:::shop-prod-datasets"
  alerts_topic_arn   = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
}

module "datasets_files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3files?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "datasets"
  kms_key_arn         = local.kms_key_arn
  bucket_arn          = local.bucket_arn
  bucket_kms_key_arns = [local.bucket_kms_key_arn]

  file_system = {
    prefix                = "datasets/"
    accept_bucket_warning = false
  }

  ha = {
    multi_az = true
  }

  network = {
    security_group_ids = ["sg-0123456789abcdef0"]
    mount_targets = {
      az1 = {
        subnet_id = "subnet-0123456789abcdef0"
      }
      az2 = {
        subnet_id = "subnet-0123456789abcdef1"
      }
    }
  }

  access_points = {
    training = {
      posix_user = {
        uid            = 1001
        gid            = 1001
        secondary_gids = [2001]
      }
      root_directory = {
        path = "/training"
        creation_permissions = {
          owner_uid   = 1001
          owner_gid   = 1001
          permissions = "0750"
        }
      }
    }
  }

  clients = {
    trainer = {
      role_arn         = "arn:aws:iam::111122223333:role/shop-prod-trainer"
      access           = "write"
      access_point_key = "training"
    }
    analyst = {
      role_arn        = "arn:aws:iam::111122223333:role/shop-prod-analyst"
      endpoint_access = true
    }
  }

  synchronization = {
    create = true
    import_rules = [
      {
        prefix         = ""
        size_less_than = 131072
        trigger        = "ON_DIRECTORY_FIRST_ACCESS"
      },
      {
        prefix         = "archive/"
        size_less_than = 0
        trigger        = "ON_FILE_ACCESS"
      },
    ]
    expiration_days_after_last_access = 7
  }

  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-prod-boundary"

  alarms = {
    create        = true
    sns_topic_arn = local.alerts_topic_arn
    thresholds = {
      lost_and_found_files = 1
    }
  }

  tags = {
    Team = "ml"
  }
}

output "file_system_id" {
  value = module.datasets_files.id
}

output "access_point_arns" {
  value = module.datasets_files.access_point_arns
}

# Attach these to the client roles in their own role modules.
output "client_policy_json" {
  value = module.datasets_files.client_policy_json
}
