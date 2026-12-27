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
  region = local.region
}

provider "aws" {
  alias  = "ireland"
  region = "eu-west-1"
}

provider "aws" {
  alias  = "sydney"
  region = "ap-southeast-2"
}

locals {
  account_id      = "111122223333"
  shop_account    = "444455556666"
  siem_account    = "777788889999"
  region          = "us-east-1"
  alarm_topic_arn = "arn:aws:sns:${local.region}:${local.account_id}:platform-prod-security-lake-alarms"

  key_policy_statements = {
    security-lake-roles = {
      principals = { AWS = ["*"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringEquals", variable = "kms:CallerAccount", values = [local.account_id] },
        {
          test     = "ArnLike"
          variable = "aws:PrincipalArn"
          values = [
            "arn:aws:iam::${local.account_id}:role/AmazonSecurityLake*",
            "arn:aws:iam::${local.account_id}:role/service-role/AmazonSecurityLake*",
            "arn:aws:iam::${local.account_id}:role/aws-service-role/lakeformation.amazonaws.com/AWSServiceRoleForLakeFormationDataAccess",
          ]
        },
      ]
    }

    security-lake-queues = {
      principals = { Service = ["s3.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application           = "platform"
  environment           = "prod"
  name                  = "security-lake"
  key_policy_statements = local.key_policy_statements
}

module "kms_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.ireland }

  application           = "platform"
  environment           = "prod"
  name                  = "security-lake"
  key_policy_statements = local.key_policy_statements
}

module "kms_sydney" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.sydney }

  application           = "platform"
  environment           = "prod"
  name                  = "security-lake"
  key_policy_statements = local.key_policy_statements
}

module "kms_alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "security-lake-alarms"

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.alarm_topic_arn }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "security-lake-alarms"
  kms_key_arn = module.kms_alarms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }
}

module "security_lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-lake?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "logs"
  tags        = { Team = "security" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  retention = {
    delete_after_days = 365
    move_after_days   = { STANDARD_IA = 30, GLACIER_IR = 90 }
  }

  other_regions = {
    eu-west-1 = {
      kms_key_arn         = module.kms_ireland.arn
      copy_to_main_region = true
      retention           = { delete_after_days = 30 }
    }

    ap-southeast-2 = {
      kms_key_arn = module.kms_sydney.arn
    }
  }

  sources = {
    CLOUD_TRAIL_MGMT = {}
    EKS_AUDIT        = {}
    ROUTE53          = {}
    SH_FINDINGS      = {}
    LAMBDA_EXECUTION = { accounts = [local.shop_account] }
    S3_DATA          = { accounts = [local.shop_account], regions = [local.region] }
    VPC_FLOW         = { regions = [local.region, "eu-west-1"], version = "2.0" }
    WAF              = { regions = [local.region] }
  }

  custom_sources = {
    OKTA = {
      principal     = local.shop_account
      external_id   = "okta-7f3c"
      event_classes = ["AUTHENTICATION"]
      regions       = [local.region, "eu-west-1"]
      version       = "1.0"
    }
  }

  subscribers = {
    siem = {
      principal      = local.siem_account
      external_id    = "siem-91ab"
      description    = "The SIEM reads new files from a queue."
      access         = "data"
      sources        = ["CLOUD_TRAIL_MGMT", "SH_FINDINGS", "VPC_FLOW"]
      custom_sources = ["OKTA"]
      notification   = {}
    }

    archive = {
      principal    = local.siem_account
      external_id  = "archive-20cd"
      sources      = ["WAF"]
      notification = { https = { endpoint = "https://siem.example.com/new-files", method = "PUT" } }
    }

    analysts = {
      principal   = local.shop_account
      external_id = "analysts-5e6f"
      access      = "query"
      region      = "ap-southeast-2"
      sources     = ["ROUTE53", "SH_FINDINGS"]
    }
  }

  roles = {
    metastore    = { managed_policy_arns = [], permissions_boundary_arn = null }
    replication  = { permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/platform-boundary" }
    crawler      = { permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/platform-boundary" }
    notification = { role = { arn = "arn:aws:iam::${local.account_id}:role/service-role/AmazonSecurityLakeSubscriberEventBridge" } }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    thresholds    = { vpc_flow_size = 500, s3_data_size = 200 }
    disabled      = ["s3_data_size"]
  }
}

output "subscribers" {
  description = "Give each subscriber its entry."
  value       = module.security_lake.subscribers
}

output "custom_sources" {
  description = "Role and folder for the tool that writes the files."
  value       = module.security_lake.custom_sources
}
