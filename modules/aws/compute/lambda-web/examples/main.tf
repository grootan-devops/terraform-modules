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
  region = "eu-west-1"
}

locals {
  revision_arns = [for name in ["web", "landing-page"] : "arn:aws:lambda:eu-west-1:111122223333:web-function/shop-prod-${name}/revision/*"]
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "web"

  service_principals = {
    revisions = {
      service     = "lambda.amazonaws.com"
      actions     = ["kms:Decrypt"]
      source_arns = local.revision_arns
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:*"] }]
    }
  }
}

module "releases" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "releases"
  kms_key_arn = module.kms.arn

  policy_statements = {
    LambdaReadsCode = {
      actions           = ["s3:GetObject", "s3:GetObjectVersion"]
      resource_suffixes = ["/*"]
      principals        = [{ type = "Service", identifiers = ["lambda.amazonaws.com"] }]
      conditions        = [{ test = "ArnLike", variable = "aws:SourceArn", values = local.revision_arns }]
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "web"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.10.0/24", "eu-west-1b" = "10.0.11.0/24" }
    }
  }
}

module "web_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "web"
  vpc_id      = module.vpc.id
  egress      = { database = { cidr_ipv4 = "10.0.10.0/23", from_port = 5432, to_port = 5432, description = "PostgreSQL" } }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "web"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }
}

module "shop" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda-web?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "web"
  tags        = { Team = "shop" }
  kms_key_arn = module.kms.arn

  revisions = {
    v1 = {
      code                  = { bucket = module.releases.ready.name, key = "web/1.0.0.zip" }
      runtime               = "nodejs24.x"
      environment_variables = { APP_VERSION = "1.0.0" }
    }
    v2 = {
      code                     = { bucket = module.releases.ready.name, key = "web/1.1.0.zip" }
      runtime                  = "nodejs24.x"
      description              = "New basket"
      environment_variables    = { APP_VERSION = "1.1.0" }
      timeout_seconds          = 60
      requests_per_environment = 32
    }
  }

  endpoints = {
    live = {
      weights             = { v1 = 90, v2 = 10 }
      max_environments    = 100
      requests_per_second = 1000
      description         = "For the shop"
    }
    test = {
      weights             = { v2 = 100 }
      max_environments    = 2
      requests_per_second = 100
    }
  }

  callers = {
    partner = { role_arns = ["arn:aws:iam::444455556666:role/orders"], endpoints = ["live"] }
    company = { organization_id = "o-a1b2c3d4e5", endpoints = ["test"] }
  }

  network = {
    subnet_ids         = module.vpc.subnet_ids["private"]
    security_group_ids = [module.web_security_group.id]
  }

  execution_role = {
    managed_policy_arns = ["arn:aws:iam::aws:policy/AWSXrayWriteOnlyAccess"]
    inline_policies = {
      read-orders = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Effect   = "Allow"
          Action   = ["dynamodb:GetItem", "dynamodb:Query"]
          Resource = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders"
        }]
      })
    }
  }

  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"

  logs = { create = true, retention_in_days = 30, application_level = "WARN" }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { live_errors = 20, live_requests = 1000000 }
    disabled      = ["test_errors"]
  }
}

module "landing_page" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda-web?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "landing-page"
  encryption  = "aws_key"

  revisions = {
    v1 = { code = { bucket = module.releases.ready.name, key = "landing-page/1.0.0.zip" } }
  }
}

output "address" {
  value       = "https://${module.shop.endpoint_domain_names["live"]}"
  description = "Address of the shop."
}
