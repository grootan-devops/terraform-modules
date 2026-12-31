terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

data "aws_region" "current" {}

variable "network_version" {
  description = "Stands for a change in something that the call names in depends_on."
  type        = string
}

resource "terraform_data" "network" {
  input = var.network_version
}

module "database" {
  source = "../.."

  application         = "shop"
  environment         = "prod"
  name                = "orders"
  engine              = "mysql"
  engine_version      = "8.4"
  instance_class      = "db.r8g.large"
  subnet_ids          = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids  = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn         = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  master_user         = { name = "dbadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" }
  backup_copy         = { region = "us-west-2", kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/11111111-1111-4111-8111-111111111111" }
  replicas            = { reports = {} }
  integrations        = { analytics = { target_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:11111111-1111-4111-8111-111111111111" } }
  enhanced_monitoring = { interval_seconds = 60 }
  logs                = { create = true }
  iam_users           = ["orders_app"]
  proxy               = {}
  alarms              = { create = true }

  depends_on = [terraform_data.network]
}

output "region" {
  description = "Region of the test."
  type        = string
  value       = data.aws_region.current.region
}

output "id" {
  description = "Name of the database."
  type        = string
  value       = module.database.id
}

output "resource_id" {
  description = "ID of the database, which a replacement would change."
  type        = string
  value       = module.database.resource_id
}
