variable "sandbox_zone" {
  type = string
}

variable "sandbox_subnet_id" {
  type = string
}

variable "sandbox_security_group_id" {
  type = string
}

variable "sandbox_principal_arn" {
  type = string
}

provider "aws" {}

variables {
  application = "efs-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "files" {
  variables {
    kms_key_arn        = run.setup_kms.arn
    subnets            = { (var.sandbox_zone) = var.sandbox_subnet_id }
    security_group_ids = [var.sandbox_security_group_id]
    automatic_backup   = false
    access_points      = { app = {} }
    alarms             = { create = true }
  }

  assert {
    condition     = startswith(output.id, "fs-") && length(output.access_point_arns) == 1 && length(output.alarm_arns) == 2
    error_message = "AWS must accept the file system, its policy, an entrance, an access point and the alarms."
  }
}

run "only_one_role" {
  variables {
    kms_key_arn        = run.setup_kms.arn
    subnets            = { (var.sandbox_zone) = var.sandbox_subnet_id }
    security_group_ids = [var.sandbox_security_group_id]
    automatic_backup   = false
    access_points      = { app = {} }
    clients            = { app = { role_arns = [var.sandbox_principal_arn], access_point = "app" } }
  }

  assert {
    condition     = output.id == run.files.id
    error_message = "A new policy must keep the files."
  }
}
