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
        export           = { table = true, cloudwatch = true }
      }
    }

    s3_tables_catalog = { create = true, lake_formation = { create = true } }
    access_grants     = { create = true }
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
