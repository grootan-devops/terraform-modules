variable "sandbox_region" {
  type = string
}

variable "sandbox_account_id" {
  type = string
}

provider "aws" {}

variables {
  application = "osis-sbx"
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

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.${var.sandbox_region}.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:DescribeKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${var.sandbox_region}:${var.sandbox_account_id}:*"] }]
      }
    }
  }
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../../storage/s3/standard"
  }

  variables {
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true
  }
}

run "http_to_files" {
  variables {
    kms_key_arn       = run.setup_kms.arn
    source_data       = { http = {} }
    sink              = { s3 = { bucket_arn = run.setup_bucket.arn, path = "records/", kms_key_arn = run.setup_kms.arn } }
    network           = { public = true }
    units             = { min = 2, max = 2 }
    persistent_buffer = true
    logs              = { create = true }
    alarms            = { create = true }
  }

  assert {
    condition     = length(output.ingest_urls) > 0 && endswith(output.ingest_urls[0], "/ingest") && length(output.alarm_arns) == 2
    error_message = "AWS must accept the definition, the role, the buffer with your key, the logs and the alarms."
  }
}

run "fewer_units" {
  variables {
    kms_key_arn = run.setup_kms.arn
    source_data = { http = {} }
    sink        = { s3 = { bucket_arn = run.setup_bucket.arn, path = "records/", kms_key_arn = run.setup_kms.arn } }
    network     = { public = true }
    units       = { min = 1, max = 1 }
  }

  assert {
    condition     = output.arn == run.http_to_files.arn
    error_message = "Buffer, units and logs must change in place."
  }
}
