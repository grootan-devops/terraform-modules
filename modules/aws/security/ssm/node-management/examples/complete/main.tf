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
  account_id        = "111122223333"
  reporting_account = "444455556666"
  region            = "us-east-1"
  topic_arn         = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-server-alerts"
  log_groups        = "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/ssm/shop-prod-servers/*"
}


module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "servers"

  key_policy_statements = {
    cloudwatch-logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = [local.log_groups] }]
    }
  }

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

module "inventory" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "server-inventory"
  encryption  = "aws_key"
  retention   = { delete_after_days = 90 }

  policy_statements = {
    CheckBucket = {
      actions           = ["s3:GetBucketAcl"]
      resource_suffixes = [""]
      principals        = [{ type = "Service", identifiers = ["ssm.amazonaws.com"] }]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }

    WriteInventory = {
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/inventory/*/accountid=${local.account_id}/*"]
      principals        = [{ type = "Service", identifiers = ["ssm.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:ssm:*:${local.account_id}:resource-data-sync/*"] },
      ]
    }
  }
}

module "servers" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/node-management?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "servers"
  tags        = { Team = "orders" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  documents = {
    drain = {
      content = yamlencode({
        schemaVersion = "2.2"
        description   = "Take the server out of the load balancer."
        mainSteps     = [{ action = "aws:runShellScript", name = "drain", inputs = { runCommand = ["/opt/shop/drain.sh"] } }]
      })
    }

    restart = {
      type        = "Automation"
      target_type = "/AWS::EC2::Instance"

      content = yamlencode({
        schemaVersion = "0.3"
        description   = "Restart one server."
        assumeRole    = "{{ AutomationAssumeRole }}"

        parameters = {
          AutomationAssumeRole = { type = "AWS::IAM::Role::Arn" }
          InstanceId           = { type = "AWS::EC2::Instance::Id" }
        }

        mainSteps = [{
          name   = "restart"
          action = "aws:executeAwsApi"
          inputs = { Service = "ec2", Api = "RebootInstances", InstanceIds = ["{{ InstanceId }}"] }
        }]
      })
    }

    report = {
      type = "Automation"

      content = yamlencode({
        schemaVersion = "0.3"
        description   = "List the servers."
        assumeRole    = "{{ AutomationAssumeRole }}"
        parameters    = { AutomationAssumeRole = { type = "AWS::IAM::Role::Arn" } }

        mainSteps = [{
          name   = "list"
          action = "aws:executeAwsApi"
          inputs = { Service = "ec2", Api = "DescribeInstances" }
        }]
      })
    }

    no-work = {
      type    = "ChangeCalendar"
      content = "BEGIN:VCALENDAR\r\nPRODID:-//AWS//Change Calendar 1.0//EN\r\nVERSION:2.0\r\nX-CALENDAR-TYPE:DEFAULT_OPEN\r\nX-WR-CALDESC:No work during the sale\r\nBEGIN:VEVENT\r\nDTSTAMP:20261201T000000Z\r\nUID:sale-2027@example.com\r\nDTSTART:20271126T000000Z\r\nDTEND:20271130T000000Z\r\nSUMMARY:Sale\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
    }
  }

  associations = {
    agent = {
      document = "AWS-UpdateSSMAgent"
      targets  = { all_nodes = true }
      schedule = "rate(14 days)"
    }

    inventory = {
      document   = "AWS-GatherSoftwareInventory"
      targets    = { all_nodes = true }
      schedule   = "rate(30 minutes)"
      parameters = { applications = "Enabled", networkConfig = "Enabled" }
    }

    monday-restart = {
      runbook          = "restart"
      targets          = { tags = { Role = ["batch"] } }
      target_parameter = "InstanceId"
      schedule         = "cron(0 5 ? * MON *)"
      run_now          = false
      max_concurrency  = "1"
      max_errors       = "0"
      severity         = "HIGH"
      calendars        = ["no-work"]
    }
  }

  maintenance_windows = {
    database = {
      description    = "Work on the database servers."
      schedule       = "cron(0 22 ? * SAT#2 *)"
      timezone       = "Europe/Berlin"
      duration_hours = 4
      cutoff_hours   = 1
      offset_days    = 1
      targets        = { tags = { Role = ["database"] } }

      tasks = {
        clean-up = {
          document         = "AWS-RunShellScript"
          parameters       = { commands = ["/opt/shop/clean-up.sh"] }
          priority         = 1
          timeout_seconds  = 1800
          cancel_at_cutoff = true
          max_concurrency  = "1"
          max_errors       = "0"
          output           = { bucket_name = module.output.id, prefix = "tasks/", kms_key_arn = module.kms.arn }
        }

        restart = {
          runbook    = "restart"
          parameters = { InstanceId = ["{{RESOURCE_ID}}"] }
          priority   = 2
        }

        report = {
          runbook  = "report"
          run_once = true
          priority = 3
        }
      }
    }
  }

  roles = {
    automation = {
      statements = {
        RestartServers = {
          actions    = ["ec2:RebootInstances"]
          resources  = ["arn:aws:ec2:${local.region}:${local.account_id}:instance/*"]
          conditions = [{ test = "StringEquals", variable = "aws:ResourceTag/Application", values = ["shop"] }]
        }

        FindServers = {
          actions   = ["ec2:DescribeInstances", "tag:GetResources"]
          resources = ["*"]
        }
      }
    }
  }

  task_logs = { create = true, retention_in_days = 3 }

  data_syncs = {
    inventory = { bucket_name = module.inventory.ready.name, prefix = "inventory" }
  }

  alerts = {
    team = {
      sns_topic_arn = module.alerts.arn
      events        = ["association_failed", "window_failed"]
      enabled       = true
    }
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
  inline_policies         = { node-management = { json = module.servers.node_policy_json } }
}

module "share" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "documents"

  shares = {
    drain = {
      resource_arns = [module.servers.document_arns["drain"]]
      share_with    = [local.reporting_account]
    }
  }
}
