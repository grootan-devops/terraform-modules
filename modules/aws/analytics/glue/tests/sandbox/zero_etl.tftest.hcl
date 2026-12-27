provider "aws" {}

variables {
  application = "glue-sbx"
  environment = "dev"
  name        = "copy"
  encryption  = "aws_key"
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../storage/s3/standard"
  }

  variables {
    force_destroy = true
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../integration/sns"
  }
}

run "setup_table" {
  state_key = "table"

  module {
    source = "../../database/dynamodb"
  }

  variables {
    partition_key       = { name = "id" }
    deletion_protection = false

    policy_statements = {
      GlueZeroEtl = {
        actions    = ["dynamodb:DescribeExport", "dynamodb:DescribeTable", "dynamodb:ExportTableToPointInTime"]
        principals = [{ type = "Service", identifiers = ["glue.amazonaws.com"] }]
        conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [split(":", run.setup_topic.arn)[4]] }]
      }
    }
  }
}

run "setup_catalog" {
  state_key = "catalog"

  module {
    source = "../../account-settings/data-catalog"
  }

  variables {
    zero_etl = { copy = { source_arns = [run.setup_table.arn], databases = ["glue_sbx_dev_copy_raw"] } }
  }
}

run "copy" {
  variables {
    databases = { raw = { location = "s3://${run.setup_bucket.name}/raw/" } }
    zero_etl  = { raw = { database = "raw", sources = { items = { dynamodb_table = { arn = run.setup_table.arn }, every_minutes = 1440 } } } }
    alarms    = { create = true }
  }

  assert {
    condition     = startswith(aws_cloudcontrolapi_resource.zero_etl["raw/items"].id, "arn:") && contains(["CREATING", "ACTIVE"], jsondecode(aws_cloudcontrolapi_resource.zero_etl["raw/items"].properties).Status) && length(output.alarm_arns) == 1
    error_message = "AWS must accept the integration, its role and interval, and the query of the alarm."
  }
}

run "copy_no_change" {
  command = plan

  variables {
    databases = { raw = { location = "s3://${run.setup_bucket.name}/raw/" } }
    zero_etl  = { raw = { database = "raw", sources = { items = { dynamodb_table = { arn = run.setup_table.arn }, every_minutes = 1440 } } } }
    alarms    = { create = true }
  }

  assert {
    condition     = output.zero_etl_role_arns == run.copy.zero_etl_role_arns
    error_message = "A second plan must keep the integration."
  }
}
