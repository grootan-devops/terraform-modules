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

run "setup_catalog" {
  state_key = "catalog"

  module {
    source = "../glue"
  }

  variables {
    encryption = "aws_key"
    databases  = { events = {} }
    tables     = { clicks = { database = "events", format = "parquet", location = "s3://${run.setup_bucket.name}/clicks/", columns = [{ name = "id", type = "string" }, { name = "user_name", type = "string" }] } }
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

run "parquet" {
  state_key = "parquet"

  variables {
    name        = "parquet"
    kms_key_arn = run.setup_kms.arn
    bucket      = { arn = run.setup_bucket.arn }

    destination = {
      s3 = {
        path   = "clicks/"
        format = { database = run.setup_catalog.database_names["events"], table = "clicks", table_version = "0", case_sensitive = true, dots_to_underscores = true }
      }
    }
  }

  assert {
    condition     = startswith(output.arn, "arn:") && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].schema_configuration[0].version_id == "0"
    error_message = "AWS must take the first version of the table."
  }

  assert {
    condition     = !aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].input_format_configuration[0].deserializer[0].open_x_json_ser_de[0].case_insensitive && aws_kinesis_firehose_delivery_stream.this.extended_s3_configuration[0].data_format_conversion_configuration[0].input_format_configuration[0].deserializer[0].open_x_json_ser_de[0].convert_dots_in_json_keys_to_underscores
    error_message = "AWS must keep how the fields become columns."
  }
}

run "parquet_no_change" {
  command   = plan
  state_key = "parquet"

  variables {
    name        = "parquet"
    kms_key_arn = run.setup_kms.arn
    bucket      = { arn = run.setup_bucket.arn }

    destination = {
      s3 = {
        path   = "clicks/"
        format = { database = run.setup_catalog.database_names["events"], table = "clicks", table_version = "0", case_sensitive = true, dots_to_underscores = true }
      }
    }
  }

  assert {
    condition     = output.arn == run.parquet.arn
    error_message = "A second plan must keep the stream."
  }
}

run "s3_tables" {
  state_key = "s3_tables"

  variables {
    name        = "tables"
    kms_key_arn = run.setup_kms.arn
    bucket      = { arn = run.setup_bucket.arn }
    destination = { iceberg = { table_bucket_arn = run.setup_tables.arn, tables = { events = { database = "bronze", table = "events", error_path = "errors/events/" } } } }
  }

  assert {
    condition     = startswith(output.arn, "arn:")
    error_message = "AWS must accept the rights of the role on one namespace of the table bucket."
  }

  assert {
    condition     = aws_kinesis_firehose_delivery_stream.this.iceberg_configuration[0].destination_table_configuration[0].s3_error_output_prefix == "errors/events/"
    error_message = "AWS must keep the folder for the failed records of the table."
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
