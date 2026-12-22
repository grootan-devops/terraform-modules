terraform {
  required_version = ">= 1.11.0"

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

locals {
  application = "orders"
  environment = "dev"
}

# The key policy names no proxy role (KP1 is optional): key, secret and proxy form no cycle.
module "kms" {
  source = "../../../../../../security/kms"

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  application = local.application
  environment = local.environment
  name        = "data"
}

module "vpc" {
  source = "../../../../../../network/vpc"

  application = local.application
  environment = local.environment
  name        = "core"
  kms_key_arn = module.kms.arn
  cidr_block  = "10.0.0.0/16"

  subnets = {
    private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
  }

  nat     = { mode = "none" }
  logging = { create = false }
}

# Caller-owned proxy security group. Rules (5432 from clients, 5432 to the database) are the caller's.
resource "aws_security_group" "proxy" {
  name        = "${local.application}-${local.environment}-proxy"
  description = "RDS Proxy for ${local.application}-${local.environment}"
  vpc_id      = module.vpc.id
}

module "secret" {
  source = "../../../../../../security/secrets-manager"

  application = local.application
  environment = local.environment
  name        = "app-db"
  kms_key_arn = module.kms.arn
}

# The database is created in the same apply: its arn is unknown at plan and feeds target.arn.
resource "aws_db_subnet_group" "db" {
  name       = "${local.application}-${local.environment}-db"
  subnet_ids = module.vpc.subnet_ids["private"]
}

resource "aws_rds_cluster" "db" {
  cluster_identifier            = "${local.application}-${local.environment}-db"
  engine                        = "aurora-postgresql"
  master_username               = "orders_admin"
  manage_master_user_password   = true
  master_user_secret_kms_key_id = module.kms.arn
  storage_encrypted             = true
  kms_key_id                    = module.kms.arn
  db_subnet_group_name          = aws_db_subnet_group.db.name
  vpc_security_group_ids        = [aws_security_group.proxy.id]
  skip_final_snapshot           = true
}

module "proxy" {
  source = "../../.."

  application = local.application
  environment = local.environment
  name        = "core"

  # Labels are static (az0, az1, az2); only the list length must be known at plan.
  network = {
    subnets            = { for index, id in module.vpc.subnet_ids["private"] : "az${index}" => id }
    security_group_ids = [aws_security_group.proxy.id]
  }

  secret_arns = {
    app = module.secret.arn
  }

  # type is a literal (known at plan); the ARN is unknown until the cluster exists.
  target = {
    type = "cluster"
    arn  = aws_rds_cluster.db.arn
  }
}

output "proxy" {
  description = "Proxy module outputs the composition checks."
  value = {
    name       = module.proxy.name
    role_arn   = module.proxy.role_arn
    alarm_arns = module.proxy.alarm_arns
    endpoints  = module.proxy.endpoints
  }
}
