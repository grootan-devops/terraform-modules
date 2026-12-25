provider "aws" {}

variables {
  application = "firehose-sbx"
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

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../storage/s3/standard"
  }

  variables {
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true
  }
}

run "setup_tables" {
  state_key = "tables"

  module {
    source = "../../storage/s3/table"
  }

  variables {
    encryption    = "aws_key"
    force_destroy = true
    namespaces    = { bronze = {} }
    tables        = { events = { namespace = "bronze", schema = [{ name = "id", type = "string" }] } }
  }
}

run "files" {
  state_key = "files"

  variables {
    kms_key_arn   = run.setup_kms.arn
    bucket        = { arn = run.setup_bucket.arn }
    destination   = { s3 = { path = "kind=!{partitionKeyFromQuery:kind}/", partition_by = { kind = ".kind" } } }
    processing    = { split_json = true, add_newline = true }
    keep_original = {}
    alarms        = { create = true }
  }

  assert {
    condition     = startswith(output.arn, "arn:") && length(output.alarm_arns) == 5
    error_message = "AWS must accept the stream with its key, folders by a field, the copy of the original and the alarms."
  }
}

run "s3_tables" {
  state_key = "s3_tables"

  variables {
    name        = "tables"
    kms_key_arn = run.setup_kms.arn
    bucket      = { arn = run.setup_bucket.arn }
    destination = { iceberg = { table_bucket_arn = run.setup_tables.arn, tables = { events = { database = "bronze", table = "events" } } } }
  }

  assert {
    condition     = startswith(output.arn, "arn:")
    error_message = "AWS must accept the rights of the role on one namespace of the table bucket."
  }
}

run "https" {
  state_key = "https"

  variables {
    name        = "https"
    encryption  = "aws_key"
    bucket      = { arn = run.setup_bucket.arn, kms_key_arn = run.setup_kms.arn }
    destination = { https = { url = "https://example.com/events" } }
  }

  assert {
    condition     = startswith(output.arn, "arn:")
    error_message = "AWS must accept an HTTPS address without a secret."
  }
}
