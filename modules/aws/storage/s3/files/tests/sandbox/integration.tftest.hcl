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
  application = "s3files-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../standard"
  }

  variables {
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true
  }
}

run "files" {
  variables {
    kms_key_arn        = run.setup_kms.arn
    bucket_arn         = run.setup_bucket.arn
    prefix             = "data/"
    subnets            = { (var.sandbox_zone) = var.sandbox_subnet_id }
    security_group_ids = [var.sandbox_security_group_id]
    access_points      = { app = {} }
    cache              = { folders = { "hot/" = { max_bytes = 1048576 } } }
    alarms             = { create = true }
  }

  assert {
    condition     = startswith(output.id, "fs-") && length(output.access_point_arns) == 1 && length(output.alarm_arns) == 6
    error_message = "AWS must accept the file system, its role, the rules of a folder, an entrance, an access point and the alarms."
  }

  assert {
    condition     = upper(aws_s3files_file_system.this.status) == "AVAILABLE"
    error_message = "MISCONFIGURED means that the rights of the role, limited to the prefix, are not enough."
  }
}

run "clients_and_endpoints" {
  variables {
    kms_key_arn        = run.setup_kms.arn
    bucket_arn         = run.setup_bucket.arn
    prefix             = "data/"
    subnets            = { (var.sandbox_zone) = var.sandbox_subnet_id }
    security_group_ids = [var.sandbox_security_group_id]
    access_points      = { app = {} }
    allow_outside_vpc  = true
    clients            = { app = { role_arns = [var.sandbox_principal_arn], access_points = ["app"] } }
  }

  assert {
    condition     = output.id == run.files.id
    error_message = "A new policy must keep the file system."
  }
}
