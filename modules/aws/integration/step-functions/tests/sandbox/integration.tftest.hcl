provider "aws" {
  region = "us-east-1"
}

variables {
  application = "sfn-sbx"
  environment = "dev"
  name        = "flow"

  definition = jsonencode({
    StartAt = "Wait"
    States = {
      Wait = { Type = "Wait", Seconds = 1, Next = "Done" }
      Done = { Type = "Succeed" }
    }
  })
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    key_policy_statements = {
      log-groups = {
        principals = { Service = ["logs.us-east-1.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:*:log-group:/aws/vendedlogs/step-functions/sfn-sbx-*"] }]
      }

      log-delivery = {
        principals = { Service = ["delivery.logs.amazonaws.com"] }
        actions    = ["kms:Decrypt"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:aws:logs:us-east-1:*:*"] }]
      }
    }
  }
}

run "defaults" {
  variables {
    kms_key_arn = run.setup_kms.arn
  }

  assert {
    condition     = endswith(output.arn, ":stateMachine:sfn-sbx-dev-flow") && output.version_arn == null
    error_message = "AWS must create the state machine with your key."
  }
}

run "everything" {
  variables {
    kms_key_arn     = run.setup_kms.arn
    activities      = ["check"]
    aliases         = { live = {} }
    execution_logs  = { create = true, include_data = true }
    tracing_enabled = true
    alarms          = { create = true, thresholds = { slow = 60 } }

    access = {
      state_machines  = [run.defaults.arn]
      distributed_map = true
    }

    definition = jsonencode({
      StartAt = "Wait"
      States = {
        Wait  = { Type = "Wait", Seconds = 2, Next = "Again" }
        Again = { Type = "Pass", Next = "Done" }
        Done  = { Type = "Succeed" }
      }
    })
  }

  assert {
    condition     = output.arn == run.defaults.arn && endswith(output.version_arn, ":1") && endswith(output.alias_arns["live"], ":live")
    error_message = "The same state machine must have a first version and the alias."
  }

  assert {
    condition     = endswith(output.activity_arns["check"], ":activity:sfn-sbx-dev-flow-check") && output.log_group_arn != null && length(output.alarm_arns) == 4
    error_message = "AWS must create the activity, the log group and the alarms, and accept the rights of the role for logs."
  }
}

run "gradual_change" {
  variables {
    kms_key_arn    = run.setup_kms.arn
    activities     = ["check"]
    aliases        = { live = { percent = 10, other_version = 1 } }
    execution_logs = { create = true }

    definition = jsonencode({
      StartAt = "Wait"
      States = {
        Wait = { Type = "Wait", Seconds = 3, Next = "Done" }
        Done = { Type = "Succeed" }
      }
    })
  }

  assert {
    condition     = endswith(output.version_arn, ":2") && output.alias_arns == run.everything.alias_arns
    error_message = "A change must publish version 2 in the same apply and share the starts."
  }
}

run "aws_key" {
  variables {
    encryption = "aws_key"
    activities = ["check"]
    aliases    = { live = { version = 1 } }
  }

  assert {
    condition     = output.arn == run.defaults.arn && output.log_group_arn == null && endswith(output.activity_arns["check"], ":activity:sfn-sbx-dev-flow-check")
    error_message = "Another key must keep the state machine and make the activity again with the same name."
  }
}

run "express" {
  state_key = "express"

  variables {
    name        = "fast"
    type        = "EXPRESS"
    kms_key_arn = run.setup_kms.arn

    execution_logs = { create = true, level = "ERROR" }
  }

  assert {
    condition     = endswith(output.arn, ":stateMachine:sfn-sbx-dev-fast") && strcontains(output.start_policy_json, "states:StartSyncExecution")
    error_message = "AWS must create the Express state machine with logs."
  }
}
