provider "aws" {}

variables {
  application        = "sesin-sbx"
  environment        = "dev"
  name               = "inbox"
  allowed_recipients = ["@sesin-sbx.example.com"]
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    key_policy_statements = {
      archive = {
        principals = { Service = ["ses.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
        conditions = [{ test = "Bool", variable = "aws:PrincipalIsAWSService", values = ["true"] }]
      }
    }
  }
}

run "aws_key" {
  state_key = "inbox"

  variables {
    encryption = "aws_key"
    archive    = {}
    mail_logs  = { create = true }
    alarms     = { create = true }

    rules = [
      {
        name       = "keep"
        conditions = [{ property = "SPF", values = ["PASS"] }]
        actions    = [{ archive = {} }]
      },
      {
        name    = "refuse"
        actions = [{ bounce = { sender = "postmaster@sesin-sbx.example.com", reason = "Closed" } }, { drop = true }]
      },
    ]
  }

  assert {
    condition     = startswith(output.id, "inp-") && endswith(output.hostname, ".amazonaws.com")
    error_message = "AWS must create the endpoint with a host name."
  }

  assert {
    condition     = length(aws_cloudwatch_log_delivery.this) == 3 && length(output.alarm_arns) == 1
    error_message = "AWS must take the logs and the alarm."
  }
}

run "extras_off_again" {
  state_key = "inbox"

  variables {
    encryption = "aws_key"
    rules      = [{ name = "refuse", actions = [{ drop = true }] }]
  }

  assert {
    condition     = output.archive_arn == null && output.role_arn == null
    error_message = "Archive and role must go, and the endpoint stay."
  }
}

run "customer_key_archive" {
  state_key = "archive"

  variables {
    name        = "keyed"
    kms_key_arn = run.setup_kms.arn
    archive     = {}
    rules       = [{ name = "keep", actions = [{ archive = {} }] }]
  }

  assert {
    condition     = can(regex(":mailmanager-archive/a-", output.archive_arn))
    error_message = "AWS must create the archive with your key."
  }
}

run "other_key_archive" {
  state_key = "archive"

  variables {
    name       = "keyed"
    encryption = "aws_key"
    archive    = {}
    rules      = [{ name = "keep", actions = [{ archive = {} }] }]
  }

  assert {
    condition     = output.archive_arn != run.customer_key_archive.archive_arn
    error_message = "Another key must make a new archive and move the rules to it."
  }
}
