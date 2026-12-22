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

# Key, IAM roles and subnets come from the caller's stacks. Placeholder ARNs and IDs are shown.
module "warehouse" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/redshift?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "warehouse"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  admin_username = "shop_admin"
  db_name        = "shop"

  iam_role_arns = [
    "arn:aws:iam::111122223333:role/shop-prod-redshift-copy",
  ]
  default_iam_role_arn = "arn:aws:iam::111122223333:role/shop-prod-redshift-copy"

  log_exports = ["userlog", "connectionlog", "useractivitylog"]

  tags = {
    Team = "data"
  }

  workgroup = {
    base_capacity        = 64
    max_capacity         = 256
    subnet_ids           = ["subnet-0aaa1111", "subnet-0bbb2222", "subnet-0ccc3333"]
    security_group_ids   = ["sg-0123456789abcdef0"]
    port                 = 5439
    enhanced_vpc_routing = true
    publicly_accessible  = false
  }
}

output "endpoint_address" {
  value = module.warehouse.endpoint_address
}

output "admin_password_secret_arn" {
  value = module.warehouse.admin_password_secret_arn
}
