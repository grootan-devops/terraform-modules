variable "sandbox_account_id" {
  type = string
}

provider "aws" {}

variables {
  application = "config-sbx"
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
      config = { service = "config.amazonaws.com", actions = ["kms:Decrypt", "kms:GenerateDataKey"], source_accounts = [var.sandbox_account_id] }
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
    log_delivery  = ["config"]
    force_destroy = true
  }
}

run "recorder_and_rules" {
  variables {
    bucket_name = run.setup_bucket.ready.name
    kms_key_arn = run.setup_kms.arn
    recording   = { record = "only", resource_types = ["AWS::SQS::Queue"], every = "day" }
    resources   = { sqs = {}, sns = {}, kms = {} }
  }

  assert {
    condition     = output.id != null && length(output.rule_arns) > 5
    error_message = "AWS must accept the recorder, the bucket and the rules."
  }
}

run "rules_go" {
  variables {
    bucket_name = run.setup_bucket.ready.name
    kms_key_arn = run.setup_kms.arn
    recording   = { record = "only", resource_types = ["AWS::SQS::Queue"], every = "day" }
  }

  assert {
    condition     = length(output.rule_arns) == 0 && output.id != null
    error_message = "The rules must go and the recorder stay."
  }
}
