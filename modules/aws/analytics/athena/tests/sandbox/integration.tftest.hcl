variable "sandbox_account_id" {
  type = string
}

provider "aws" {}

variables {
  application = "athena-sbx"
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

    service_principals = {
      athena = {
        service         = "encryption.athena.amazonaws.com"
        actions         = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
        source_accounts = [var.sandbox_account_id]
      }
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
    force_destroy = true
  }
}

run "managed_results" {
  variables {
    kms_key_arn         = run.setup_kms.arn
    force_destroy       = true
    saved_queries       = { "one row" = { database = "default", query = "SELECT 1" } }
    prepared_statements = { one_value = { query = "SELECT ?" } }
    data_catalogs       = { athena_sbx_other = { glue_catalog_id = var.sandbox_account_id } }
    alarms              = { create = true, thresholds = { scanned_gb = 1 } }
  }

  assert {
    condition     = output.name == "athena-sbx-dev-test" && length(output.saved_query_ids) == 1 && length(output.alarm_arns) == 3
    error_message = "AWS must accept the workgroup with managed results and a key, the queries, the catalog and the alarms."
  }
}

run "own_bucket" {
  variables {
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true
    results       = { bucket_arn = run.setup_bucket.arn }
  }

  assert {
    condition     = output.arn == run.managed_results.arn && !aws_athena_workgroup.this.configuration[0].managed_query_results_configuration[0].enabled
    error_message = "The place of the results must change without a new workgroup."
  }
}

run "back_to_managed" {
  variables {
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true
    max_scan_gb   = null
  }

  assert {
    condition     = output.arn == run.managed_results.arn && aws_athena_workgroup.this.configuration[0].managed_query_results_configuration[0].enabled
    error_message = "The way back must work, also without a limit."
  }
}
