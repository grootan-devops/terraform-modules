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

provider "aws" {
  alias  = "replica"
  region = "us-east-1"
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  application = "orders"
  environment = "dev"
  name        = "ledger"

  # The rendered name is 17 characters, so the DB identifier equals it.
  identifier = "${local.application}-${local.environment}-${local.name}"
  log_types  = ["postgresql", "upgrade"]

  logs_arn_prefix = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:"

  # KP2: one CloudWatch Logs statement per RDS log group, plus the VPC flow log group.
  log_group_arns = merge(
    { for type in local.log_types : "rds${replace(type, "-", "")}" => "${local.logs_arn_prefix}/aws/rds/instance/${local.identifier}/${type}" },
    { flowlogs = "${local.logs_arn_prefix}/aws/vpc/${local.application}-${local.environment}-core/flow-logs" },
  )

  logs_key_actions = [
    "kms:Encrypt",
    "kms:Decrypt",
    "kms:ReEncryptFrom",
    "kms:ReEncryptTo",
    "kms:GenerateDataKey",
    "kms:GenerateDataKeyWithoutPlaintext",
    "kms:DescribeKey",
  ]

  terraform_role_arn = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/terraform"
}

# One key for the VPC flow logs, the topic and the database. KP1: the Terraform role as key user and
# grant user (RDS and Secrets Manager create grants). KP2: CloudWatch Logs per log group. The SNS
# statement lets CloudWatch alarms publish to the encrypted topic.
module "kms" {
  source = "../../../../../../security/kms"

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  application = local.application
  environment = local.environment
  name        = "data"

  key_user_arns   = { terraform = local.terraform_role_arn }
  grant_user_arns = { terraform = local.terraform_role_arn }

  service_principals = merge(
    {
      for key, arn in local.log_group_arns : key => {
        service            = "logs.${data.aws_region.current.region}.amazonaws.com"
        actions            = local.logs_key_actions
        encryption_context = { "aws:logs:arn" = arn }
      }
    },
    {
      cloudwatch = {
        service         = "cloudwatch.amazonaws.com"
        actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
        source_accounts = [data.aws_caller_identity.current.account_id]
        source_arns     = ["arn:${data.aws_partition.current.partition}:cloudwatch:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:alarm:*"]
      }
    },
  )
}

module "vpc" {
  source = "../../../../../../network/vpc"

  application = local.application
  environment = local.environment
  name        = "core"
  kms_key_arn = module.kms.arn
  cidr_block  = "10.0.0.0/16"

  subnets = {
    public  = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"] }
    private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
  }
}

module "sns" {
  source = "../../../../../../integration/sns"

  application = local.application
  environment = local.environment
  name        = "ops-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    rdsalarms = "arn:${data.aws_partition.current.partition}:cloudwatch:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:alarm:${local.identifier}-*"
  }
}

# The caller owns the database security group; the RDS module creates none.
resource "aws_security_group" "database" {
  name        = "${local.identifier}-db"
  description = "PostgreSQL clients of ${local.identifier}"
  vpc_id      = module.vpc.id

  tags = {
    Name = "${local.identifier}-db"
  }
}

module "rds" {
  source = "../../.."

  application = local.application
  environment = local.environment
  name        = local.name
  kms_key_arn = module.kms.arn

  network = {
    subnet_ids         = module.vpc.subnet_ids["private"]
    security_group_ids = [aws_security_group.database.id]
  }

  database = {
    instance_class = "db.t4g.medium"
    engine_version = "17"
  }

  logging = {
    exports = local.log_types
  }

  alarms = {
    create        = true
    sns_topic_arn = module.sns.arn
  }
}

output "kms_key_arn" {
  description = "Key created by security/kms."
  value       = module.kms.arn
}

output "rds_log_group_arns_in_key_policy" {
  description = "RDS log group ARNs the key policy names in its encryption contexts."
  value       = { for type in local.log_types : type => local.log_group_arns["rds${replace(type, "-", "")}"] }
}

output "private_subnet_ids" {
  description = "Subnets network/vpc hands to the RDS module."
  value       = module.vpc.subnet_ids["private"]
}

output "sns_topic_arn" {
  description = "Topic the RDS alarms notify."
  value       = module.sns.arn
}

output "rds" {
  description = "RDS module outputs the composition checks."
  value = {
    name                   = module.rds.name
    kms_key_arn            = module.rds.kms_key_arn
    endpoint               = module.rds.endpoint
    master_user_secret_arn = module.rds.master_user_secret_arn
    role_arn               = module.rds.role_arn
    log_group_arns         = module.rds.log_group_arns
    db_subnet_group_name   = module.rds.db_subnet_group_name
    alarm_arns             = module.rds.alarm_arns
  }
}
