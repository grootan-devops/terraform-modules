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

provider "aws" {
  alias  = "workload"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "licenses"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:platform-prod-licenses-alerts" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "licenses-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "licenses" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/license-manager?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "licenses"
  tags        = { Team = "platform" }

  licenses = {
    windows-server = {
      counting_type = "Core"
      count         = 64
      description   = "Windows Server Datacenter, on Dedicated Hosts"

      rules = {
        allowedTenancy        = "EC2-DedicatedHost"
        licenseAffinityToHost = "90"
        minimumCores          = "8"
      }

      resource_arns = { golden-image = "arn:aws:ec2:us-east-1::image/ami-0123456789abcdef0" }
    }

    sql-server = {
      counting_type = "vCPU"
      count         = 64
      hard_limit    = true
      description   = "SQL Server Enterprise"

      rules = {
        honorVcpuOptimization    = "True"
        includedStoppedInstances = "True"
        minimumVcpus             = "4"
      }

      resource_arns = {
        golden-image = "arn:aws:ec2:us-east-1::image/ami-0fedcba9876543210"
        old-server   = "arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0"
      }
    }
  }

  grants = {
    workload = {
      license_arn        = "arn:aws:license-manager::999988887777:license:l-5805db4afcda4f788aa92f1a05601e29"
      share_with         = "444455556666"
      allowed_operations = ["CheckoutLicense", "CheckInLicense", "ExtendConsumptionLicense", "ListPurchasedLicenses"]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["windows-server_usage"]
    thresholds    = { sql-server_usage = 80 }
  }

  alerts = {
    team = {
      sns_topic_arn = module.alerts.arn
      events        = ["expired", "token", "grant"]
      enabled       = true
    }
  }
}

module "licenses_workload" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/license-manager?ref=<version>"
  providers = { aws = aws.workload }

  application = "orders"
  environment = "prod"
  name        = "licenses"

  accept_grants = { marketplace = module.licenses.grant_arns["workload"] }
}

module "share_licenses" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "licenses"

  shares = {
    own-licenses = {
      resource_arns = values(module.licenses.license_arns)
      share_with    = ["444455556666"]
    }
  }
}

output "license_arns" {
  description = "Licenses, for launch templates."
  value       = module.licenses.license_arns
}

output "alarm_arns" {
  description = "ARN of each alarm."
  value       = module.licenses.alarm_arns
}
