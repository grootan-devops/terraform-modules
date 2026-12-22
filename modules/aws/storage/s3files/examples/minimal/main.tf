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

# The key comes from security/kms, the bucket (versioning on) from storage/s3, and the subnet,
# security group and client role from the stack. Placeholder values are shown here.
module "shared_files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3files?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "shared"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  bucket_arn  = "arn:aws:s3:::shop-dev-shared"

  network = {
    security_group_ids = ["sg-0123456789abcdef0"]
    mount_targets = {
      a = {
        subnet_id = "subnet-0123456789abcdef0"
      }
    }
  }

  clients = {
    app = {
      role_arn = "arn:aws:iam::111122223333:role/shop-dev-app"
    }
  }
}

output "file_system_id" {
  value = module.shared_files.id
}

output "client_read_policy_json" {
  value = module.shared_files.client_policy_json["read"]
}
