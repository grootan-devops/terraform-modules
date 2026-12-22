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

# Region of the global table replica and of the replica key.
provider "aws" {
  alias  = "us_west_2"
  region = "us-west-2"
}

variable "deployer_role_arn" {
  description = "Existing IAM role that runs Terraform for this stack (KP1). It selects the key when the table is created or updated."
  type        = string
}

variable "reader_role_arn" {
  description = "Existing IAM role in this account that reads the table (for example an API service role)."
  type        = string
}

variable "writer_role_arn" {
  description = "Existing IAM role in this account that writes the table (for example an ingest Lambda execution role)."
  type        = string
}

variable "kinesis_stream_arn" {
  description = "Existing Kinesis data stream in this account and us-east-1 that receives item-level changes."
  type        = string
}

variable "alarm_topic_arn" {
  description = "SNS topic ARN that receives alarm notifications."
  type        = string
}

# Key for the table. KP1: the deployer is a key user (broader than AWS's kms:ViaService example; an
# IAM policy on the deployer scoped to this key is the narrower choice). KP3 and KP4: the reader and
# writer roles get kms:Decrypt. The roles exist before this apply (IAM eventual consistency).
# multi_region with a replica in us-west-2 gives the global table replica its key (KP6) with the
# same key policy.
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws.us_west_2
  }

  application  = "orders"
  environment  = "prod"
  name         = "orders-table"
  multi_region = true

  replica = {
    create = true
  }

  key_user_arns = {
    deployer = var.deployer_role_arn
  }

  decrypt_only_arns = {
    reader = var.reader_role_arn
    writer = var.writer_role_arn
  }
}

module "dynamodb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dynamodb?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn

  tags = {
    DataClass = "confidential"
  }

  key = {
    hash  = { name = "pk", type = "S" }
    range = { name = "sk", type = "S" }
  }

  global_secondary_indexes = {
    by_status = {
      hash_keys  = [{ name = "status", type = "S" }]
      range_keys = [{ name = "created_at", type = "N" }]
    }
    by_customer = {
      hash_keys          = [{ name = "tenant_id", type = "S" }, { name = "customer_id", type = "S" }]
      projection_type    = "INCLUDE"
      non_key_attributes = ["total", "currency"]
    }
  }

  local_secondary_indexes = {
    by_updated = {
      range_key       = { name = "updated_at", type = "N" }
      projection_type = "KEYS_ONLY"
    }
  }

  capacity = {
    mode                      = "on_demand"
    on_demand_max_read_units  = 4000
    on_demand_max_write_units = 2000
  }

  table = {
    table_class         = "STANDARD"
    deletion_protection = true
    pitr_recovery_days  = 35
  }

  stream = {
    enabled   = true
    view_type = "NEW_AND_OLD_IMAGES"
  }

  ttl = {
    attribute_name = "expires_at"
  }

  contributor_insights = {
    enabled   = true
    mode      = "THROTTLED_KEYS"
    gsi_names = ["by_status"]
  }

  reader_role_arns = {
    api = var.reader_role_arn
  }

  writer_role_arns = {
    ingest = var.writer_role_arn
  }

  kinesis = {
    enabled    = true
    stream_arn = var.kinesis_stream_arn
  }

  # Global table replica in us-west-2 (needs the stream above with NEW_AND_OLD_IMAGES and on-demand
  # capacity). deletion_protection and point_in_time_recovery default to true.
  replicas = {
    "us-west-2" = {
      kms_key_arn = module.kms.replica_arn
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    thresholds = {
      read_key_range_throttle = 5
    }
  }
}

output "table_arn" {
  description = "Table ARN."
  value       = module.dynamodb.arn
}

output "stream_arn" {
  description = "DynamoDB stream ARN, for a compute/lambda event source."
  value       = module.dynamodb.stream_arn
}

output "replica_arns" {
  description = "Replica Region to replica table ARN."
  value       = module.dynamodb.replica_arns
}

output "replica_stream_arns" {
  description = "Replica Region to the replica's stream ARN."
  value       = module.dynamodb.replica_stream_arns
}

output "index_arns" {
  description = "Index name to index ARN."
  value       = module.dynamodb.index_arns
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN."
  value       = module.dynamodb.alarm_arns
}
