provider "aws" {
  region = "us-east-1"
}

variables {
  application = "sms-sbx"
  environment = "dev"
  name        = "sms"
}

run "defaults" {
  assert {
    condition     = aws_sns_sms_preferences.this.monthly_spend_limit == 1 && aws_sns_sms_preferences.this.default_sms_type == "Promotional"
    error_message = "AWS must take the limit and the type."
  }
}

run "logs_and_alarm" {
  variables {
    encryption        = "aws_key"
    default_sms_type  = "Transactional"
    default_sender_id = "Sandbox"
    delivery_logs     = { create = true, success_sample_rate = 100 }
    alarms            = { create = true, thresholds = { success_rate = 0.9 } }
  }

  assert {
    condition     = startswith(aws_sns_sms_preferences.this.delivery_status_iam_role_arn, "arn:") && aws_sns_sms_preferences.this.default_sender_id == "Sandbox" && length(output.alarm_arns) == 2
    error_message = "AWS must take the role, the sender and both alarms."
  }
}

run "off_again" {
  assert {
    condition     = length(module.delivery_log_role) == 0 && length(output.alarm_arns) == 0 && aws_sns_sms_preferences.this.monthly_spend_limit == 1 && try(length(aws_sns_sms_preferences.this.default_sender_id), 0) == 0 && try(length(aws_sns_sms_preferences.this.delivery_status_iam_role_arn), 0) == 0
    error_message = "AWS must forget the sender and the role, and keep the limit."
  }
}

run "limit_changed_in_place" {
  variables {
    default_sms_type = "Transactional"
  }

  assert {
    condition     = aws_sns_sms_preferences.this.default_sms_type == "Transactional" && try(length(aws_sns_sms_preferences.this.default_sender_id), 0) == 0
    error_message = "A change in place must not bring old values back."
  }
}
