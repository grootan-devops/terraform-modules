variable "sandbox_account_id" {
  type = string
}

provider "aws" {}

variables {
  application = "trail-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../kms"
  }

  variables {
    deletion_window_in_days = 7

    service_principals = {
      trail = { service = "cloudtrail.amazonaws.com", actions = ["kms:GenerateDataKey", "kms:Decrypt", "kms:DescribeKey"], source_accounts = [var.sandbox_account_id] }
    }
  }
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../storage/s3/standard"
  }

  variables {
    kms_key_arn   = run.setup_kms.arn
    log_delivery  = ["cloudtrail"]
    force_destroy = true
  }
}

run "trail" {
  variables {
    bucket_name       = run.setup_bucket.ready.name
    kms_key_arn       = run.setup_kms.arn
    all_regions       = false
    management_events = { record = "write" }

    data_events = {
      files = {
        type               = "AWS::S3::Object"
        arns               = ["${run.setup_bucket.arn}/none/"]
        except_arns        = ["${run.setup_bucket.arn}/none/skip/"]
        arn_endings        = [".trail-sbx-csv", ".trail-sbx-json"]
        except_arn_endings = [".trail-sbx-tmp"]
        only               = "write"
      }
    }
  }

  assert {
    condition     = can(regex("trail/trail-sbx-dev-test$", output.arn))
    error_message = "AWS must accept the bucket, the key and the events."
  }

  assert {
    condition     = anytrue(flatten([for selector in aws_cloudtrail.this.advanced_event_selector : [for field in selector.field_selector : try(contains(field.ends_with, ".trail-sbx-csv") && contains(field.not_ends_with, ".trail-sbx-tmp"), false)]]))
    error_message = "AWS must keep the endings next to the starts of the ARNs."
  }
}
