provider "aws" {
  region = "us-east-1"
}

variables {
  application = "ps-sbx"
  environment = "dev"
  name        = "main"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../kms"
  }

  variables {
    name                    = "parameters"
    deletion_window_in_days = 7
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

run "everything" {
  variables {
    kms_key_arn = run.setup_kms.arn

    parameters = {
      level     = { value = "info", description = "Test", allowed_pattern = "^(info|warn)$" }
      list      = { values = ["a", "b"] }
      port      = { value = "443", data_type = "integer" }
      addresses = { values = ["192.0.2.1", "192.0.2.2"], data_type = "ipv4-address" }
      rules     = { value = "{\"a\":1}", data_type = "json", tier = "Advanced" }
      large     = { value = format("%05000d", 0), tier = "Intelligent-Tiering" }

      campaign = {
        value    = "beach"
        tier     = "Advanced"
        policies = { expires_at = "2035-01-31T00:00:00Z", notify_before_expiry = ["15 days", "12 hours"], notify_when_unchanged_for = ["1 days"] }
      }
    }

    secrets = {
      token   = { description = "Test" }
      licence = { tier = "Advanced" }
      chat    = { data_type = "aws:ssm:integration" }
    }

    alerts = {
      all = {
        sns_topic_arn = run.setup_topic.arn
        events        = ["created", "changed", "deleted", "labelled", "expires_soon", "expired", "unchanged"]
      }
    }
  }

  assert {
    condition     = length(output.arns) == 10 && alltrue([for arn in values(output.arns) : startswith(arn, "arn:")]) && aws_ssm_parameter.this["level"].version == 1
    error_message = "AWS must create every kind of parameter."
  }

  assert {
    condition     = strcontains(aws_cloudcontrolapi_resource.this["campaign"].properties, "beach") && aws_ssm_parameter.secret["token"].has_value_wo && aws_ssm_parameter.secret["token"].value == null
    error_message = "AWS must accept the policies, and the value of a secret must not be in the state."
  }

  assert {
    condition     = startswith(aws_cloudwatch_event_rule.alert["all"].arn, "arn:")
    error_message = "AWS must accept the event pattern."
  }
}

run "no_change" {
  command = plan

  variables {
    kms_key_arn = run.setup_kms.arn
    parameters  = { level = { value = "info", description = "Test", allowed_pattern = "^(info|warn)$" } }
    secrets     = { token = { description = "Test" } }
  }

  assert {
    condition     = aws_ssm_parameter.secret["token"].arn == run.everything.arns["token"] && aws_ssm_parameter.this["level"].version == 1
    error_message = "A second plan must keep the parameter and the secret."
  }
}

run "aws_key" {
  state_key = "aws-key"

  variables {
    name       = "plain"
    encryption = "aws_key"
    secrets    = { token = {} }
  }

  assert {
    condition     = aws_ssm_parameter.secret["token"].key_id == "alias/aws/ssm"
    error_message = "AWS must report its own key by the alias, or each plan shows a change."
  }
}
