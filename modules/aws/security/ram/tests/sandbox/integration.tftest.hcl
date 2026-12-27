variable "sandbox_other_account_id" {
  type = string
}

provider "aws" {}

variables {
  application = "ram-sbx"
  environment = "dev"
  name        = "shares"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../integration/sns"
  }

  variables {
    kms_key_arn = run.setup_kms.arn
  }
}

run "share" {
  variables {
    permissions = {
      decrypt = {
        resource_type = "kms:Key"
        actions       = ["kms:Decrypt", "kms:DescribeKey"]
      }
    }

    shares = {
      own-permission = {
        resource_arns = [run.setup_kms.arn]
        share_with    = [var.sandbox_other_account_id]
        permissions   = ["decrypt"]
      }

      aws-permission = {
        resource_arns = [run.setup_kms.arn]
        share_with    = [var.sandbox_other_account_id]
      }
    }

    alerts = { failed = { sns_topic_arn = run.setup_topic.arn } }
  }

  assert {
    condition     = can(regex(":rule/ram-sbx-dev-shares-ram-failed$", output.alert_rule_arns["failed"]))
    error_message = "EventBridge must accept the rule and its target."
  }

  assert {
    condition     = alltrue([for key in ["own-permission", "aws-permission"] : can(regex(":ram:.*:resource-share/", output.share_arns[key]))])
    error_message = "RAM must accept both shares."
  }
}
