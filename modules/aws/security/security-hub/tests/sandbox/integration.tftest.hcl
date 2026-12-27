provider "aws" {}

variables {
  application = "securityhub-sbx"
  environment = "dev"
  name        = "hub"
}

run "security_hub" {
  assert {
    condition     = can(regex(":securityhub:", output.arn))
    error_message = "Security Hub must return its ARN."
  }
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

run "aggregation_and_rule" {
  variables {
    aggregation = { mode = "ALL_REGIONS" }
    alerts      = { critical = { sns_topic_arn = run.setup_topic.arn } }

    automation_rules = {
      hide = {
        description   = "Sandbox test."
        order         = 1
        enabled       = false
        update        = { status_id = 3, comment = "Sandbox test." }
        criteria_json = "{\"CompositeFilters\":[{\"StringFilters\":[{\"FieldName\":\"metadata.product.name\",\"Filter\":{\"Comparison\":\"EQUALS\",\"Value\":\"GuardDuty\"}}]}]}"
      }
    }
  }

  assert {
    condition     = output.arn == run.security_hub.arn
    error_message = "Security Hub must stay the same when more is added."
  }

  assert {
    condition     = startswith(aws_securityhub_automation_rule_v2.this["hide"].arn, "arn:") && aws_securityhub_automation_rule_v2.this["hide"].action[0].type == "FINDING_FIELDS_UPDATE"
    error_message = "Security Hub must accept the rule that changes findings."
  }

  assert {
    condition     = can(regex(":rule/securityhub-sbx-dev-hub-critical$", output.alert_rule_arns["critical"]))
    error_message = "EventBridge must accept the rule and its target."
  }
}
