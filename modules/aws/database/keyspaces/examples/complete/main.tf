terraform {
  required_version = ">= 1.9.0"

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

variable "deployer_role_arn" {
  description = "Existing IAM role that runs Terraform for this stack. It creates the tables, so it is a key user and may create grants for AWS resources (KP1 in the module README)."
  type        = string
}

variable "alarm_topic_arn" {
  description = "SNS topic ARN that receives alarm notifications."
  type        = string
}

# Key for the tables. The deployer is a key user and grant user. The account root statement that
# security/kms always writes lets the application roles below use the key through their own IAM
# policies (the module's policy JSON, scoped with kms:ViaService), so the key policy does not name
# roles created in this apply (no IAM eventual-consistency retry).
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "orders"
  environment = "prod"
  name        = "orders-keyspace"

  key_user_arns = {
    deployer = var.deployer_role_arn
  }

  grant_user_arns = {
    deployer = var.deployer_role_arn
  }
}

module "keyspaces" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/keyspaces?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn

  tags = {
    DataClass = "confidential"
  }

  tables = {
    orders = {
      columns = {
        customer_id = "uuid"
        order_time  = "timestamp"
        order_id    = "uuid"
        status      = "text"
        items       = "map<text, int>"
        customer    = "text"
      }
      partition_keys = ["customer_id"]
      clustering_keys = [
        { name = "order_time", order_by = "DESC" },
        { name = "order_id" },
      ]
      static_columns = ["customer"]
      comment        = "Orders per customer, newest first"
    }

    sessions = {
      columns        = { session_id = "uuid", user_id = "uuid", data = "text" }
      partition_keys = ["session_id"]
      ttl            = { custom_enabled = true, default_seconds = 86400 }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    thresholds    = { read_throttle_events = 50 }
  }
}

# Application roles. Keyspaces has no resource-based policy, so access is the identity policy only.
module "api_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "orders"
  environment      = "prod"
  name             = "orders-api"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    keyspaces-read = module.keyspaces.reader_policy_json
  }
}

module "ingest_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "orders"
  environment      = "prod"
  name             = "orders-ingest"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    keyspaces-write = module.keyspaces.writer_policy_json
  }
}

output "keyspace_arn" {
  description = "Keyspace ARN."
  value       = module.keyspaces.arn
}

output "table_arns" {
  description = "Table key to ARN."
  value       = module.keyspaces.table_arns
}

output "alarm_arns" {
  description = "<table_key>/<alarm_key> to alarm ARN."
  value       = module.keyspaces.alarm_arns
}

output "api_role_arn" {
  description = "Reader role ARN."
  value       = module.api_role.arn
}

output "ingest_role_arn" {
  description = "Writer role ARN."
  value       = module.ingest_role.arn
}
