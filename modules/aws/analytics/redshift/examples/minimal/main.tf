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

# The key comes from security/kms and the subnets from the network stack. Placeholder IDs are shown.
module "warehouse" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/redshift?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "warehouse"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  workgroup = {
    subnet_ids = ["subnet-0aaa1111", "subnet-0bbb2222", "subnet-0ccc3333"]
  }
}

output "workgroup_name" {
  value = module.warehouse.workgroup_name
}
