variable "sandbox_principal_arn" {
  type = string
}

provider "aws" {}

variables {
  application = "catalog-sbx"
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

run "defaults" {
  variables {
    kms_key_arn = run.setup_kms.arn
  }

  assert {
    condition     = aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].catalog_encryption_mode == "SSE-KMS-WITH-SERVICE-ROLE" && can(regex("^[0-9]{12}$", output.id))
    error_message = "Glue must accept the key and the role."
  }
}

run "lake_formation_with_iam" {
  variables {
    kms_key_arn    = run.setup_kms.arn
    lake_formation = { admins = [var.sandbox_principal_arn], log_query_roles = true }
    catalog_access = { all = { principal_arns = [var.sandbox_principal_arn], databases = ["sbx_*"] } }

    zero_etl = {
      copy = {
        source_arns   = [replace(run.setup_kms.arn, "/:kms:([^:]+):([0-9]+):.*/", ":dynamodb:$1:$2:table/catalog-sbx-none")]
        databases     = ["sbx_copy"]
        table_buckets = ["catalog-sbx-none"]
      }
    }
  }

  assert {
    condition     = aws_lakeformation_data_lake_settings.this[0].create_table_default_permissions[0].principal == "IAM_ALLOWED_PRINCIPALS" && length(aws_glue_resource_policy.this) == 1
    error_message = "AWS must accept the settings and the policy of the catalog."
  }
}

run "lake_formation_decides" {
  variables {
    kms_key_arn    = run.setup_kms.arn
    lake_formation = { admins = [var.sandbox_principal_arn], default_access = "lake_formation" }
  }

  assert {
    condition     = length(aws_lakeformation_data_lake_settings.this[0].create_table_default_permissions) + length(aws_lakeformation_data_lake_settings.this[0].create_database_default_permissions) == 0
    error_message = "The IAM default must be gone after the change."
  }
}

run "aws_key" {
  variables {
    encryption = "aws_key"
  }

  assert {
    condition     = aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].catalog_encryption_mode == "SSE-KMS"
    error_message = "Glue must accept its own key."
  }
}
