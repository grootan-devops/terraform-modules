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

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-server-alerts"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "servers"

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "server-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "output" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "server-output"
  kms_key_arn = module.kms.arn
  retention   = { delete_after_days = 90 }
}

module "steps" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/node-management?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "steps"

  documents = {
    drain = {
      content = yamlencode({
        schemaVersion = "2.2"
        description   = "Take the server out of the load balancer."
        mainSteps     = [{ action = "aws:runShellScript", name = "drain", inputs = { runCommand = ["/opt/shop/drain.sh"] } }]
      })
    }

    no-work = {
      type    = "ChangeCalendar"
      content = "BEGIN:VCALENDAR\r\nPRODID:-//AWS//Change Calendar 1.0//EN\r\nVERSION:2.0\r\nX-CALENDAR-TYPE:DEFAULT_OPEN\r\nX-WR-CALDESC:No work during the sale\r\nBEGIN:VEVENT\r\nDTSTAMP:20261201T000000Z\r\nUID:sale-2027@example.com\r\nDTSTART:20271126T000000Z\r\nDTEND:20271130T000000Z\r\nSUMMARY:Sale\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
    }
  }
}

module "patching" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/patching?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "servers"
  tags        = { Team = "orders" }

  patching = {
    targets          = { tags = { Application = ["shop"] } }
    scan_schedule    = "cron(0 1 ? * * *)"
    install_schedule = "cron(0 2 ? * SUN *)"
    reboot           = true
    max_concurrency  = "25%"
    max_errors       = "1"
    severity         = "HIGH"
    calendars        = [module.steps.document_arns["no-work"]]
    hooks            = { before_install = module.steps.document_names["drain"] }
    output           = { bucket_name = module.output.id, prefix = "patching/", kms_key_arn = module.kms.arn }
  }

  patch_baselines = {
    linux = {
      operating_system = "AMAZON_LINUX_2023"
      description      = "Security patches after 3 days."

      rules = [{
        filters            = { CLASSIFICATION = ["Security"], SEVERITY = ["Critical", "Important"] }
        approve_after_days = 3
        severity           = "CRITICAL"
      }]

      rejected_patches            = ["mysql*"]
      block_rejected_dependencies = true
    }

    windows = {
      operating_system = "WINDOWS"
      rules            = [{ filters = { CLASSIFICATION = ["SecurityUpdates"], MSRC_SEVERITY = ["Critical", "Important"] } }]
    }
  }

  alerts = {
    team = { sns_topic_arn = module.alerts.arn, enabled = true }
  }
}

module "ssm_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ssm?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "account"

  default_patch_baselines = { AMAZON_LINUX_2023 = module.patching.patch_baseline_ids["linux"] }
}

resource "aws_s3_object" "rules" {
  bucket       = module.output.id
  key          = "rules.json"
  content      = module.patching.patch_baselines_json
  content_type = "application/json"
}

module "old_servers_patching" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/patching?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "old-servers"

  patching = {
    targets           = { node_ids = ["i-0123456789abcdef0", "mi-0123456789abcdef0"] }
    install_schedule  = "cron(0 3 ? * SUN#1 *)"
    baseline_override = { file = "s3://${aws_s3_object.rules.bucket}/${aws_s3_object.rules.key}", kms_key_arn = module.kms.arn }
  }
}

module "server_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application             = "shop"
  environment             = "prod"
  name                    = "server"
  trusted_services        = ["ec2.amazonaws.com"]
  create_instance_profile = true
  managed_policy_arns     = ["arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"]
  inline_policies = {
    patching    = { json = module.patching.node_policy_json }
    old-servers = { json = module.old_servers_patching.node_policy_json }
  }
}
