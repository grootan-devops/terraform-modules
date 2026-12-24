provider "aws" {}

variables {
  application = "sessettings-sbx"
  environment = "dev"
  name        = "email"
}

run "defaults" {
  variables {
    alarms = { create = true }
  }

  assert {
    condition     = can(regex("^[0-9]{12}$", aws_sesv2_account_suppression_attributes.this[0].id)) && aws_sesv2_account_vdm_attributes.this[0].vdm_enabled == "DISABLED"
    error_message = "AWS must take both settings."
  }

  assert {
    condition     = length(output.alarm_arns) == 2
    error_message = "AWS must create both alarms."
  }
}

run "suppression_off" {
  variables {
    suppressed_reasons = []
  }

  assert {
    condition     = length(aws_sesv2_account_suppression_attributes.this[0].suppressed_reasons) == 0
    error_message = "AWS must take an empty list of reasons."
  }
}

run "suppression_on_again" {
  assert {
    condition     = length(aws_sesv2_account_suppression_attributes.this[0].suppressed_reasons) == 2
    error_message = "AWS must take both reasons again."
  }
}
