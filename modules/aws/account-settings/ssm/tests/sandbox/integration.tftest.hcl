provider "aws" {
  region = "us-east-2"
}

variables {
  application = "sa-sbx"
  environment = "dev"
  name        = "main"
}

run "defaults" {
  assert {
    condition     = aws_ssm_service_setting.this["/ssm/documents/console/public-sharing-permission"].setting_value == "Disable" && aws_ssm_service_setting.this["/ssm/documents/console/public-sharing-permission"].status == "Customized"
    error_message = "AWS must block public documents."
  }
}

run "everything" {
  variables {
    encryption                        = "aws_key"
    parameter_store_default_tier      = "Intelligent-Tiering"
    parameter_store_higher_throughput = false
    automation_adaptive_concurrency   = true
    default_host_management           = {}
    session_manager                   = { idle_minutes = 10, run_as_user = "ops" }
    session_access                    = { all = { sa-sbx = "none" } }
    session_logs                      = { create = true, retention_in_days = 1 }
    automation_logs                   = { create = true, retention_in_days = 1 }
  }

  assert {
    condition     = length(aws_ssm_service_setting.this) == 4 && aws_ssm_service_setting.default_host_management[0].status == "Customized" && aws_ssm_service_setting.automation_log_destination[0].status == "Customized"
    error_message = "AWS must accept every setting."
  }

  assert {
    condition     = aws_ssm_document.session_manager[0].status == "Active" && startswith(output.default_host_management_role_arn, "arn:")
    error_message = "AWS must accept the settings of Session Manager and the role."
  }
}

run "no_change" {
  command = plan

  variables {
    encryption                        = "aws_key"
    parameter_store_default_tier      = "Intelligent-Tiering"
    parameter_store_higher_throughput = false
    automation_adaptive_concurrency   = true
    default_host_management           = {}
    session_manager                   = { idle_minutes = 10, run_as_user = "ops" }
    session_access                    = { all = { sa-sbx = "none" } }
    session_logs                      = { create = true, retention_in_days = 1 }
    automation_logs                   = { create = true, retention_in_days = 1 }
  }

  assert {
    condition     = aws_ssm_service_setting.this["/ssm/automation/enable-adaptive-concurrency"].setting_value == "True" && aws_ssm_service_setting.this["/ssm/parameter-store/high-throughput-enabled"].setting_value == "false"
    error_message = "AWS must keep the values as the module writes them, or each plan shows a change."
  }
}
