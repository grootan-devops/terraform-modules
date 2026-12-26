mock_provider "aws" {
  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

variables {
  application = "platform"
  environment = "prod"
  name        = "email"
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_sesv2_account_suppression_attributes.this[0].suppressed_reasons == toset(["BOUNCE", "COMPLAINT"])
    error_message = "Bounces and complaints must go on the suppression list."
  }

  assert {
    condition     = aws_sesv2_account_vdm_attributes.this[0].vdm_enabled == "DISABLED"
    error_message = "The paid Virtual Deliverability Manager must be sent to AWS as off."
  }

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "No alarm by default."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                           = null
    suppressed_reasons             = null
    virtual_deliverability_manager = null
    alarms                         = null
  }

  assert {
    condition     = length(aws_sesv2_account_suppression_attributes.this) == 0 && length(aws_sesv2_account_vdm_attributes.this) == 0 && length(output.alarm_arns) == 0
    error_message = "null must leave both settings alone."
  }
}

run "null_fields" {
  command = apply

  variables {
    virtual_deliverability_manager = { enabled = null, engagement_metrics = null, optimized_shared_delivery = null }
    alarms                         = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = aws_sesv2_account_vdm_attributes.this[0].vdm_enabled == "DISABLED" && length(output.alarm_arns) == 0
    error_message = "null fields must be the same as not set."
  }
}

run "suppression_off" {
  command = apply

  variables {
    suppressed_reasons = []
  }

  assert {
    condition     = length(aws_sesv2_account_suppression_attributes.this[0].suppressed_reasons) == 0
    error_message = "An empty set must turn the list off."
  }
}

run "paid_on" {
  command   = apply
  state_key = "paid"

  variables {
    suppressed_reasons             = ["COMPLAINT"]
    tags                           = { Team = "platform", Environment = "wrong" }
    virtual_deliverability_manager = { enabled = true, engagement_metrics = true, optimized_shared_delivery = true }
    alarms                         = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
  }

  assert {
    condition     = aws_sesv2_account_suppression_attributes.this[0].suppressed_reasons == toset(["COMPLAINT"])
    error_message = "Only complaints must go on the list."
  }

  assert {
    condition     = aws_sesv2_account_vdm_attributes.this[0].vdm_enabled == "ENABLED" && aws_sesv2_account_vdm_attributes.this[0].dashboard_attributes[0].engagement_metrics == "ENABLED" && aws_sesv2_account_vdm_attributes.this[0].guardian_attributes[0].optimized_shared_delivery == "ENABLED"
    error_message = "Each field must reach AWS."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["bounce_rate", "complaint_rate"]) && local.alarms["bounce_rate"].threshold == 0.02 && local.alarms["complaint_rate"].threshold == 0.001 && local.alarms["bounce_rate"].metric_name == "Reputation.BounceRate" && local.alarms["complaint_rate"].metric_name == "Reputation.ComplaintRate"
    error_message = "Both alarms must exist with the rates that AWS recommends."
  }
}

run "paid_off_again" {
  command   = apply
  state_key = "paid"

  assert {
    condition     = aws_sesv2_account_vdm_attributes.this[0].vdm_enabled == "DISABLED" && length(output.alarm_arns) == 0 && length(aws_sesv2_account_suppression_attributes.this) == 1
    error_message = "Without the inputs the paid feature and the alarms must go."
  }
}

run "only_vdm" {
  command = apply

  variables {
    virtual_deliverability_manager = { enabled = true }
  }

  assert {
    condition     = aws_sesv2_account_vdm_attributes.this[0].dashboard_attributes[0].engagement_metrics == "DISABLED" && aws_sesv2_account_vdm_attributes.this[0].guardian_attributes[0].optimized_shared_delivery == "DISABLED"
    error_message = "Both extras must stay off until they are set."
  }
}

run "one_alarm" {
  command = apply

  variables {
    alarms = { create = true, disabled = ["complaint_rate"], thresholds = { bounce_rate = 1, complaint_rate = 0.5 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["bounce_rate"]) && local.alarms["bounce_rate"].threshold == 1
    error_message = "disabled must win over thresholds."
  }
}

run "wrong_application" {
  command = plan

  variables {
    application = "Platform"
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name" {
  command = plan

  variables {
    name = "email-"
  }

  expect_failures = [var.name]
}

run "long_name" {
  command = plan

  variables {
    name = join("", [for number in range(77) : "a"])
  }

  expect_failures = [var.name]
}

run "too_many_tags" {
  command = plan

  variables {
    tags = { for number in range(47) : "tag${number}" => "x" }
  }

  expect_failures = [var.tags]
}

run "reserved_tag" {
  command = plan

  variables {
    tags = { "AWS:x" = "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_reason" {
  command = plan

  variables {
    suppressed_reasons = ["SPAM"]
  }

  expect_failures = [var.suppressed_reasons]
}

run "extras_without_vdm" {
  command = plan

  variables {
    virtual_deliverability_manager = { engagement_metrics = true }
  }

  expect_failures = [var.virtual_deliverability_manager]
}

run "delivery_without_vdm" {
  command = plan

  variables {
    virtual_deliverability_manager = { optimized_shared_delivery = true }
  }

  expect_failures = [var.virtual_deliverability_manager]
}

run "wrong_alarm_key" {
  command = plan

  variables {
    alarms = { disabled = ["rejects"] }
  }

  expect_failures = [var.alarms]
}

run "wrong_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { bounce_rate = 2 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" }
  }

  expect_failures = [var.alarms]
}
