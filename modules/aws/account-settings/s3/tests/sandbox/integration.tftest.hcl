provider "aws" {}

variables {
  application = "s3acct-sbx"
  environment = "dev"
  name        = "s3"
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

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../integration/sns"
  }

  variables {
    kms_key_arn = run.setup_kms.arn
  }
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../storage/s3/standard"
  }

  variables {
    name          = "lens"
    encryption    = "aws_key"
    force_destroy = true

    policy_statements = {
      StorageLens = {
        actions           = ["s3:PutObject"]
        resource_suffixes = ["/prefixes/*"]
        principals        = [{ type = "Service", identifiers = ["storage-lens.s3.amazonaws.com"] }]

        conditions = [
          { test = "StringEquals", variable = "aws:SourceAccount", values = [split(":", run.setup_kms.arn)[4]] },
          { test = "StringEquals", variable = "s3:x-amz-acl", values = ["bucket-owner-full-control"] },
        ]
      }
    }
  }
}

run "defaults" {
  assert {
    condition     = can(regex("^[0-9]{12}$", aws_s3_account_public_access_block.this[0].id))
    error_message = "AWS must take the public access block of the account."
  }
}

run "dashboard_catalog_and_alerts" {
  variables {
    storage_lens      = { free = {} }
    s3_tables_catalog = { create = true }
    alerts            = { security = { sns_topic_arn = run.setup_topic.arn } }
  }

  assert {
    condition     = endswith(output.storage_lens_arns["free"], ":storage-lens/s3acct-sbx-dev-s3-free")
    error_message = "AWS must return the dashboard."
  }

  assert {
    condition     = endswith(output.s3_tables_catalog_arn, "s3tablescatalog")
    error_message = "AWS must return the catalog."
  }

  assert {
    condition     = can(regex(":rule/", output.alert_rule_arns["security"]))
    error_message = "AWS must take the alert."
  }
}

run "advanced_dashboard_and_lake_formation" {
  variables {
    encryption = "aws_key"

    storage_lens = {
      free = {
        tier             = "advanced"
        advanced_metrics = ["activity"]
        include          = { bucket_arns = [run.setup_bucket.ready.arn] }
        export           = { table = true, cloudwatch = true }

        all_prefixes_export = {
          bucket    = { arn = run.setup_bucket.ready.arn, prefix = "prefixes", format = "CSV" }
          table     = true
          delimiter = "|"
        }
      }
    }

    s3_tables_catalog = { create = true, lake_formation = { create = true } }
    access_grants     = { create = true }
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["free"].storage_lens_configuration[0].prefix_delimiter == "|" && aws_s3control_storage_lens_configuration.this["free"].storage_lens_configuration[0].expanded_prefixes_data_export[0].s3_bucket_destination[0].arn == run.setup_bucket.arn && aws_s3control_storage_lens_configuration.this["free"].storage_lens_configuration[0].expanded_prefixes_data_export[0].storage_lens_table_destination[0].enabled
    error_message = "AWS must keep the report of every folder, to the bucket and to the table."
  }

  assert {
    condition     = can(regex(":role/", output.lake_formation_role_arn))
    error_message = "Lake Formation must accept the role of the module."
  }

  assert {
    condition     = endswith(output.access_grants_instance_arn, ":access-grants/default")
    error_message = "AWS must make the instance of S3 Access Grants."
  }
}
