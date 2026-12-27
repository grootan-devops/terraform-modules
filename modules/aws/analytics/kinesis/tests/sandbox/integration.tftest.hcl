variable "sandbox_principal_arn" {
  type = string
}

provider "aws" {}

variables {
  application = "kinesis-sbx"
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

run "stream" {
  variables {
    kms_key_arn = run.setup_kms.arn
  }

  assert {
    condition     = can(regex(":stream/kinesis-sbx-dev-test$", output.arn))
    error_message = "AWS must accept the stream with its key."
  }
}

run "stream_no_change" {
  command = plan

  variables {
    kms_key_arn = run.setup_kms.arn
  }

  assert {
    condition     = output.arn == run.stream.arn && aws_kinesis_stream.this.kms_key_id == run.setup_kms.arn
    error_message = "A second plan must keep the stream and its key."
  }
}

run "shared_with_consumers" {
  variables {
    kms_key_arn    = run.setup_kms.arn
    max_record_kib = 2048
    consumers      = { one = { principal_arns = [var.sandbox_principal_arn] }, two = {} }
    allow          = { app = { principal_arns = [var.sandbox_principal_arn], access = "read_write" } }
    alarms         = { create = true }
  }

  assert {
    condition     = output.arn == run.stream.arn && length(output.consumer_arns) == 2 && length(output.alarm_arns) == 8
    error_message = "AWS must accept both policies, the consumers and the alarms on the same stream."
  }
}

run "aws_key_and_provisioned" {
  variables {
    encryption = "aws_key"
    capacity   = { mode = "provisioned", shards = 4 }
  }

  assert {
    condition     = output.arn == run.stream.arn && length(output.consumer_arns) == 0
    error_message = "The key and the mode must change without a new stream."
  }
}
