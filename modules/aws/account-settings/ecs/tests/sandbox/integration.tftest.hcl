provider "aws" {}

variables {
  application = "ecssettings-sbx"
  environment = "dev"
  name        = "ecs"
}

run "settings" {
  variables {
    container_insights       = "basic"
    fargate_update_wait_days = 14
    ipv6_addresses           = true
    more_tasks_per_server    = true
    default_log_mode         = "blocking"
  }

  assert {
    condition     = alltrue([for setting in aws_ecs_account_setting_default.this : startswith(setting.principal_arn, "arn:")])
    error_message = "AWS must return the account of each setting."
  }

  assert {
    condition     = aws_ecs_account_setting_default.this["fargateTaskRetirementWaitPeriod"].value == "14" && aws_ecs_account_setting_default.this["dualStackIPv6"].value == "enabled"
    error_message = "AWS must take the wait time and IPv6."
  }
}

run "settings_again" {
  command = plan

  variables {
    container_insights       = "basic"
    fargate_update_wait_days = 14
    ipv6_addresses           = true
    more_tasks_per_server    = true
    default_log_mode         = "blocking"
  }

  assert {
    condition     = aws_ecs_account_setting_default.this["containerInsights"].value == "enabled"
    error_message = "A second plan must not change the settings."
  }
}
