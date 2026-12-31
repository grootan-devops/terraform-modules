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

provider "aws" {
  alias  = "management"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

provider "aws" {
  alias  = "partner"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::777788889999:role/terraform"
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "threats"
  service_principals = {
    guardduty = {
      service         = "guardduty.amazonaws.com"
      actions         = ["kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-threats" }
    }
  }
}

module "findings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "findings"
  kms_key_arn = module.kms.arn

  policy_statements = module.guardduty.bucket_policy_statements
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "threats"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "delegation" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/guardduty?ref=<version>"
  providers = { aws = aws.management }

  application                = "shop"
  environment                = "prod"
  name                       = "delegation"
  delegated_admin_account_id = "111122223333"
}

module "guardduty" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/guardduty?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  tags        = { Team = "security" }

  enabled                  = true
  update_minutes           = 15
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"

  features = {
    s3_events          = true
    ec2_malware        = true
    rds_logins         = true
    runtime_monitoring = true
    runtime_agents     = ["ec2", "ecs"]
  }

  findings_export = { bucket_name = module.findings.ready.name, kms_key_arn = module.kms.arn }

  filters = {
    office-scanner = {
      description = "Our own scanner looks for open ports every night"
      archive     = true
      criteria = {
        type                                                                 = { equals = ["Recon:EC2/Portscan"] }
        "service.action.networkConnectionAction.remoteIpDetails.ipAddressV4" = { equals = ["203.0.113.10"] }
      }
    }
  }

  threat_ip_lists = {
    partner = { location = "s3://shop-prod-lists/bad-addresses.txt" }
  }

  trusted_entity_lists = {
    offices = { location = "s3://shop-prod-lists/trusted-2026-12.txt", bucket_owner = "111122223333" }
  }

  threat_entity_lists = {
    phishing = { location = "s3://shop-prod-lists/phishing.csv", format = "OTX_CSV" }
    old-feed = { location = "s3://shop-prod-lists/old-feed.txt", enabled = false }
  }

  trusted_ip_lists = {
    offices = { location = "s3://shop-prod-lists/offices.txt" }
  }

  malware_scans = {
    uploads = { bucket_name = "shop-prod-uploads", prefixes = ["incoming/"], kms_key_arn = module.kms.arn }
  }

  organization = {
    auto_enable = "ALL"
    features    = { s3_events = true }
  }

  members = {
    partner = { account_id = "777788889999", email = "aws@example.com", invite = true, message = "Please let our security team watch this account" }
  }

  alerts = { security = { sns_topic_arn = module.alerts.arn } }
}

module "partner" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/guardduty?ref=<version>"
  providers = { aws = aws.partner }

  application            = "shop"
  environment            = "prod"
  name                   = "partner"
  accept_invitation_from = "111122223333"
}

module "app_scan" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/guardduty?ref=<version>"

  application          = "shop"
  environment          = "dev"
  name                 = "app"
  create_detector      = false
  existing_detector_id = "0123456789abcdef0123456789abcdef"

  filters = {
    test-servers = { criteria = { "resource.instanceDetails.tags.value" = { equals = ["test"] } } }
  }

  malware_scans = {
    uploads = { bucket_name = "shop-dev-uploads" }
  }
}
