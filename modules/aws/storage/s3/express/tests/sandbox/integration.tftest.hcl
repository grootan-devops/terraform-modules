variable "sandbox_express_zone_id" {
  type = string
}

variable "sandbox_principal_arn" {
  type = string
}

provider "aws" {}

variables {
  application = "express-sbx"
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

run "defaults" {
  variables {
    zone_id       = var.sandbox_express_zone_id
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true
  }

  assert {
    condition     = endswith(output.id, "--${var.sandbox_express_zone_id}--x-s3") && strcontains(output.arn, ":s3express:")
    error_message = "AWS must accept the bucket, its key, its policy and the clean-up of uploads."
  }
}

run "every_feature" {
  variables {
    zone_id         = var.sandbox_express_zone_id
    kms_key_arn     = run.setup_kms.arn
    force_destroy   = true
    min_tls_version = "1.3"
    allow           = { app = { principal_arns = [var.sandbox_principal_arn] } }
    access_points   = { app = { prefixes = ["app/*"], permissions = ["GetObject", "ListBucket"], allow = { app = { principal_arns = [var.sandbox_principal_arn] } } } }
    lifecycle_rules = { tmp = { prefix = "tmp/", smaller_than_bytes = 1000, delete_after_days = 1 } }
    alarms          = { create = true, thresholds = { bucket_size = 1, first_byte_latency = 100 } }
  }

  assert {
    condition     = output.id == run.defaults.id && length(output.access_point_arns) == 1 && length(output.alarm_arns) == 4
    error_message = "AWS must accept the policies, the limits of the access point, a second rule and the request metrics, on the same bucket."
  }
}
