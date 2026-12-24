provider "aws" {
  region = "us-east-1"
}

variables {
  application = "nm-sbx"
  environment = "dev"
  name        = "main"
}

run "setup_account" {
  state_key = "account"

  module {
    source = "../parameter-store"
  }

  variables {
    parameters = { account = { value = "x" } }
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../kms"
  }

  variables {
    name                    = "nodes"
    deletion_window_in_days = 7

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.us-east-1.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:DescribeKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:${split(":", run.setup_account.arns["account"])[4]}:log-group:/aws/ssm/nm-sbx-dev-main/*"] }]
      }
    }
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../../integration/sns"
  }

  variables {
    name        = "alerts"
    kms_key_arn = run.setup_kms.arn
  }
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../../storage/s3/standard"
  }

  variables {
    name          = "files"
    encryption    = "aws_key"
    force_destroy = true

    policy_statements = {
      CheckBucket = {
        actions           = ["s3:GetBucketAcl"]
        resource_suffixes = [""]
        principals        = [{ type = "Service", identifiers = ["ssm.amazonaws.com"] }]
        conditions        = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [split(":", run.setup_account.arns["account"])[4]] }]
      }

      WriteInventory = {
        actions           = ["s3:PutObject"]
        resource_suffixes = ["/inventory/*"]
        principals        = [{ type = "Service", identifiers = ["ssm.amazonaws.com"] }]
        conditions        = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [split(":", run.setup_account.arns["account"])[4]] }]
      }
    }
  }
}

run "everything" {
  variables {
    kms_key_arn = run.setup_kms.arn

    documents = {
      hello = { content = "schemaVersion: '2.2'\ndescription: Say hello\nmainSteps:\n  - action: aws:runShellScript\n    name: hello\n    inputs:\n      runCommand:\n        - echo hello\n" }
      wait  = { type = "Automation", content = "schemaVersion: '0.3'\ndescription: Wait\nassumeRole: '{{AutomationAssumeRole}}'\nparameters:\n  AutomationAssumeRole:\n    type: String\n  InstanceId:\n    type: String\n    default: none\nmainSteps:\n  - name: wait\n    action: aws:sleep\n    inputs:\n      Duration: PT1S\n" }
      sale  = { type = "ChangeCalendar", content = "BEGIN:VCALENDAR\r\nPRODID:-//AWS//Change Calendar 1.0//EN\r\nVERSION:2.0\r\nX-CALENDAR-TYPE:DEFAULT_OPEN\r\nX-WR-CALDESC:Test\r\nBEGIN:VTODO\r\nDTSTAMP:20261201T000000Z\r\nUID:test@example.com\r\nSUMMARY:Test\r\nEND:VTODO\r\nEND:VCALENDAR\r\n" }
    }

    associations = {
      hello  = { document = "hello", targets = { tags = { nm-sbx = ["none"] } }, schedule = "rate(1 day)", severity = "LOW", calendars = ["sale"] }
      wait   = { runbook = "wait", schedule = "cron(0 3 ? * SUN *)", run_now = false }
      waited = { runbook = "wait", targets = { tags = { nm-sbx = ["none"] } }, target_parameter = "InstanceId", schedule = "cron(0 3 ? * SUN *)", run_now = false }
    }

    maintenance_windows = {
      night = {
        schedule    = "cron(0 22 ? * SAT#2 *)"
        timezone    = "Europe/Berlin"
        offset_days = 1
        targets     = { tags = { nm-sbx = ["none"] } }

        tasks = {
          hello = { document = "hello", output = { bucket_name = run.setup_bucket.id } }
          wait  = { runbook = "wait", parameters = { InstanceId = ["{{RESOURCE_ID}}"] }, priority = 2 }
          once  = { runbook = "wait", run_once = true, priority = 3 }
        }
      }
    }

    roles = {
      automation = { statements = { Look = { actions = ["ec2:DescribeInstances", "tag:GetResources"], resources = ["*"] } } }
    }

    task_logs  = { create = true, retention_in_days = 1 }
    data_syncs = { inventory = { bucket_name = run.setup_bucket.ready.name, prefix = "inventory" } }
    alerts     = { team = { sns_topic_arn = run.setup_topic.arn } }
  }

  assert {
    condition     = length(output.document_arns) == 3 && length(output.association_ids) == 3 && startswith(output.maintenance_window_ids["night"], "mw-")
    error_message = "AWS must accept documents, associations and the window."
  }

  assert {
    condition     = aws_ssm_document.this["wait"].status == "Active"
    error_message = "The documents must be ready."
  }

  assert {
    condition     = startswith(aws_cloudwatch_event_rule.alert["team"].arn, "arn:") && length(output.role_arns) == 2
    error_message = "AWS must accept the event pattern and the roles."
  }
}

run "features_off" {
  variables {
    associations = { agent = { document = "AWS-UpdateSSMAgent", targets = { tags = { nm-sbx = ["none"] } } } }
  }

  assert {
    condition     = keys(output.association_ids) == ["agent"] && length(output.document_arns) == 0 && length(output.maintenance_window_ids) == 0 && output.node_policy_json == null
    error_message = "Everything must go without a manual step."
  }
}
