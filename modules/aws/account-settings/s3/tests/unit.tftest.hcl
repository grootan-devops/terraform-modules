variables {
  application = "shop"
  environment = "dev"
  name        = "s3"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_resource "aws_s3control_storage_lens_configuration" {
    defaults = { arn = "arn:aws:s3:us-east-1:111122223333:storage-lens/mocked" }
  }

  mock_resource "aws_s3control_access_grants_instance" {
    defaults = { access_grants_instance_arn = "arn:aws:s3:us-east-1:111122223333:access-grants/default" }
  }

  mock_resource "aws_glue_catalog" {
    defaults = { arn = "arn:aws:glue:us-east-1:111122223333:catalog/s3tablescatalog" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_s3_account_public_access_block.this[0].block_public_acls && aws_s3_account_public_access_block.this[0].block_public_policy && aws_s3_account_public_access_block.this[0].ignore_public_acls && aws_s3_account_public_access_block.this[0].restrict_public_buckets
    error_message = "All four settings must be on by default."
  }

  assert {
    condition     = length(aws_s3control_access_grants_instance.this) + length(aws_s3control_access_grants_instance_resource_policy.this) + length(aws_s3control_storage_lens_configuration.this) + length(aws_glue_catalog.s3_tables) + length(aws_lakeformation_resource.s3_tables) + length(module.lake_formation_role) + length(aws_cloudwatch_event_rule.alert) + length(aws_cloudwatch_event_target.alert) + length(data.aws_kms_key.this) == 0
    error_message = "Only the public access block may be created by default."
  }

  assert {
    condition     = output.access_grants_instance_arn == null && output.access_grants_user_policy_json == null && length(output.storage_lens_arns) == 0 && output.s3_tables_catalog_arn == null && output.lake_formation_role_arn == null && length(output.alert_rule_arns) == 0
    error_message = "Every output must be empty by default."
  }
}

run "one_setting_off" {
  command = plan

  variables {
    block_public_access = { restrict_public_buckets = false }
  }

  assert {
    condition     = !aws_s3_account_public_access_block.this[0].restrict_public_buckets && aws_s3_account_public_access_block.this[0].block_public_acls && aws_s3_account_public_access_block.this[0].block_public_policy && aws_s3_account_public_access_block.this[0].ignore_public_acls
    error_message = "One setting must be off and the other three on."
  }
}

run "all_settings_off" {
  command = plan

  variables {
    block_public_access = {
      block_public_acls       = false
      block_public_policy     = false
      ignore_public_acls      = false
      restrict_public_buckets = false
    }
  }

  assert {
    condition     = !aws_s3_account_public_access_block.this[0].block_public_acls && !aws_s3_account_public_access_block.this[0].block_public_policy && !aws_s3_account_public_access_block.this[0].ignore_public_acls && !aws_s3_account_public_access_block.this[0].restrict_public_buckets
    error_message = "false must reach AWS for all four settings."
  }
}

run "settings_null_fields" {
  command = plan

  variables {
    block_public_access = { block_public_acls = null }
    s3_tables_catalog   = { create = null, external_engine_access = null, lake_formation = null }
    tags                = {}
  }

  assert {
    condition     = aws_s3_account_public_access_block.this[0].block_public_acls && length(aws_glue_catalog.s3_tables) == 0
    error_message = "A null field must behave as if it was not set."
  }
}

run "block_left_alone" {
  command = plan

  variables {
    block_public_access = null
  }

  assert {
    condition     = length(aws_s3_account_public_access_block.this) == 0
    error_message = "Null must leave the account setting alone."
  }
}

run "dashboard_free" {
  command = apply

  variables {
    tags         = { Team = "platform", Name = "ignored" }
    storage_lens = { all = {} }
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["all"].config_id == "shop-dev-s3-all" && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].enabled
    error_message = "The dashboard must be on and named after the call and the label."
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["all"].tags["Name"] == "shop-dev-s3-all" && aws_s3control_storage_lens_configuration.this["all"].tags["Team"] == "platform" && aws_s3control_storage_lens_configuration.this["all"].tags["ManagedBy"] == "Terraform"
    error_message = "The governance tags must win over the caller's tags."
  }

  assert {
    condition     = length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].activity_metrics) + length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].advanced_cost_optimization_metrics) + length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].advanced_data_protection_metrics) + length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].advanced_performance_metrics) + length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].detailed_status_code_metrics) + length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].bucket_level[0].activity_metrics) + length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].bucket_level[0].prefix_level) == 0
    error_message = "The free tier must send no advanced metrics."
  }

  assert {
    condition     = length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export) == 0 && length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].aws_org) == 0 && length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].include) == 0 && length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].exclude) == 0 && length(data.aws_kms_key.this) == 0
    error_message = "No export, organization or filter by default."
  }

  assert {
    condition     = output.storage_lens_arns["all"] == "arn:aws:s3:us-east-1:111122223333:storage-lens/mocked"
    error_message = "The ARN of each dashboard must be an output."
  }
}

run "dashboard_removed" {
  command = apply

  assert {
    condition     = length(aws_s3control_storage_lens_configuration.this) == 0 && length(aws_s3_account_public_access_block.this) == 1
    error_message = "Removing the dashboard must keep the public access block."
  }
}

run "dashboard_disabled" {
  command = plan

  variables {
    storage_lens = { all = { enabled = false, tier = null, advanced_metrics = null, export = null } }
  }

  assert {
    condition     = !aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].enabled && length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export) == 0
    error_message = "enabled = false must reach AWS, and null fields must use the defaults."
  }
}

run "dashboard_advanced" {
  command = plan

  variables {
    storage_lens = {
      all = {
        tier             = "advanced"
        advanced_metrics = ["activity", "cost_optimization", "data_protection", "performance", "status_code"]
        prefix_metrics   = {}
        export           = { cloudwatch = true }
      }
    }
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].activity_metrics[0].enabled && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].advanced_cost_optimization_metrics[0].enabled && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].advanced_data_protection_metrics[0].enabled && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].advanced_performance_metrics[0].enabled && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].detailed_status_code_metrics[0].enabled
    error_message = "Every chosen metric must be on for the account."
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].bucket_level[0].activity_metrics[0].enabled && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].bucket_level[0].advanced_cost_optimization_metrics[0].enabled && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].bucket_level[0].advanced_data_protection_metrics[0].enabled && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].bucket_level[0].advanced_performance_metrics[0].enabled && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].bucket_level[0].detailed_status_code_metrics[0].enabled
    error_message = "AWS needs the same metrics for buckets."
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].bucket_level[0].prefix_level[0].storage_metrics[0].selection_criteria[0].min_storage_bytes_percentage == 1 && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].bucket_level[0].prefix_level[0].storage_metrics[0].selection_criteria[0].max_depth == 5 && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].bucket_level[0].prefix_level[0].storage_metrics[0].selection_criteria[0].delimiter == "/"
    error_message = "Prefix metrics must use the defaults of AWS."
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].cloud_watch_metrics[0].enabled && length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].s3_bucket_destination) == 0 && length(data.aws_kms_key.this) == 0
    error_message = "CloudWatch alone needs no bucket and no key."
  }
}

run "prefix_metrics_limits_low" {
  command = plan

  variables {
    storage_lens = { all = { tier = "advanced", advanced_metrics = ["activity"], prefix_metrics = { min_storage_bytes_percentage = 1, max_depth = 1, delimiter = "-" } } }
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].bucket_level[0].prefix_level[0].storage_metrics[0].selection_criteria[0].max_depth == 1 && length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].advanced_performance_metrics) == 0
    error_message = "Only the chosen metrics may be on."
  }
}

run "prefix_metrics_limits_high" {
  command = plan

  variables {
    storage_lens = { all = { tier = "advanced", advanced_metrics = ["activity"], prefix_metrics = { min_storage_bytes_percentage = 100, max_depth = 10 } } }
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].bucket_level[0].prefix_level[0].storage_metrics[0].selection_criteria[0].max_depth == 10
    error_message = "The highest values must be accepted."
  }
}

run "back_to_free" {
  command = apply

  variables {
    storage_lens = { all = {} }
  }

  assert {
    condition     = length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].account_level[0].activity_metrics) == 0
    error_message = "Going back to free must remove the advanced metrics."
  }
}

run "filters_and_organization" {
  command = plan

  variables {
    storage_lens = {
      org = {
        organization = { arn = "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5" }
        include      = { regions = ["us-east-1", "eu-west-1"] }
      }
      own = {
        exclude = { bucket_arns = ["arn:aws:s3:::scratch-bucket"], regions = ["us-west-2"] }
      }
    }
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["org"].storage_lens_configuration[0].aws_org[0].arn == var.storage_lens.org.organization.arn && length(aws_s3control_storage_lens_configuration.this["org"].storage_lens_configuration[0].include[0].regions) == 2 && aws_s3control_storage_lens_configuration.this["org"].storage_lens_configuration[0].include[0].buckets == null
    error_message = "The organization and its Regions must reach AWS."
  }

  assert {
    condition     = contains(aws_s3control_storage_lens_configuration.this["own"].storage_lens_configuration[0].exclude[0].buckets, "arn:aws:s3:::scratch-bucket") && contains(aws_s3control_storage_lens_configuration.this["own"].storage_lens_configuration[0].exclude[0].regions, "us-west-2")
    error_message = "The excluded buckets and Regions must reach AWS."
  }
}

run "include_buckets" {
  command = plan

  variables {
    storage_lens = { own = { include = { bucket_arns = ["arn:aws:s3:::orders-bucket"] } } }
  }

  assert {
    condition     = contains(aws_s3control_storage_lens_configuration.this["own"].storage_lens_configuration[0].include[0].buckets, "arn:aws:s3:::orders-bucket") && aws_s3control_storage_lens_configuration.this["own"].storage_lens_configuration[0].include[0].regions == null
    error_message = "The included bucket must reach AWS."
  }
}

run "export_with_customer_key" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    storage_lens = { all = { export = { bucket = { arn = "arn:aws:s3:::lens-reports" } } } }
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].s3_bucket_destination[0].arn == "arn:aws:s3:::lens-reports" && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].s3_bucket_destination[0].account_id == "111122223333" && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].s3_bucket_destination[0].format == "Parquet" && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].s3_bucket_destination[0].output_schema_version == "V_1"
    error_message = "The export must go to the bucket, in this account, as Parquet."
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].s3_bucket_destination[0].encryption[0].sse_kms[0].key_id == var.kms_key_arn && length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].s3_bucket_destination[0].encryption[0].sse_s3) == 0 && length(data.aws_kms_key.this) == 1
    error_message = "The export must use the caller's key, and the key must be checked."
  }

  assert {
    condition     = length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].storage_lens_table_destination) == 0 && length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].cloud_watch_metrics) == 0
    error_message = "No table and no CloudWatch unless asked."
  }
}

run "export_to_bucket_and_table_with_aws_key" {
  command = plan

  variables {
    encryption   = "aws_key"
    storage_lens = { all = { export = { table = true, bucket = { arn = "arn:aws:s3:::lens-reports", account_id = "444455556666", prefix = "lens", format = "CSV" } } } }
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].s3_bucket_destination[0].account_id == "444455556666" && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].s3_bucket_destination[0].prefix == "lens" && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].s3_bucket_destination[0].format == "CSV"
    error_message = "Every field of the bucket export must reach AWS."
  }

  assert {
    condition     = length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].s3_bucket_destination[0].encryption[0].sse_s3) == 1 && length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].s3_bucket_destination[0].encryption[0].sse_kms) == 0 && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].storage_lens_table_destination[0].enabled && length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].storage_lens_table_destination[0].encryption[0].sse_s3) == 1 && length(data.aws_kms_key.this) == 0
    error_message = "aws_key must use SSE-S3 for both destinations."
  }
}

run "export_to_table_with_customer_key" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    storage_lens = { all = { export = { table = true } } }
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].storage_lens_table_destination[0].encryption[0].sse_kms[0].key_id == var.kms_key_arn && length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export[0].s3_bucket_destination) == 0
    error_message = "The table export must use the caller's key."
  }
}

run "catalog_with_iam_access" {
  command = apply

  variables {
    s3_tables_catalog = { create = true }
  }

  assert {
    condition     = aws_glue_catalog.s3_tables[0].name == "s3tablescatalog" && aws_glue_catalog.s3_tables[0].federated_catalog[0].identifier == "arn:aws:s3tables:us-east-1:111122223333:bucket/*" && aws_glue_catalog.s3_tables[0].federated_catalog[0].connection_name == "aws:s3tables" && aws_glue_catalog.s3_tables[0].allow_full_table_external_data_access == "False" && aws_glue_catalog.s3_tables[0].tags["Name"] == "shop-dev-s3"
    error_message = "The catalog must name the table buckets of this account and Region, without external engines."
  }

  assert {
    condition     = aws_glue_catalog.s3_tables[0].create_database_default_permissions[0].principal[0].data_lake_principal_identifier == "IAM_ALLOWED_PRINCIPALS" && aws_glue_catalog.s3_tables[0].create_table_default_permissions[0].principal[0].data_lake_principal_identifier == "IAM_ALLOWED_PRINCIPALS" && aws_glue_catalog.s3_tables[0].create_database_default_permissions[0].permissions == tolist(["ALL"]) && aws_glue_catalog.s3_tables[0].create_table_default_permissions[0].permissions == tolist(["ALL"])
    error_message = "IAM alone must control access."
  }

  assert {
    condition     = length(aws_lakeformation_resource.s3_tables) == 0 && length(module.lake_formation_role) == 0 && output.s3_tables_catalog_arn == "arn:aws:glue:us-east-1:111122223333:catalog/s3tablescatalog" && output.lake_formation_role_arn == null
    error_message = "No Lake Formation by default."
  }
}

run "catalog_removed" {
  command = apply

  assert {
    condition     = length(aws_glue_catalog.s3_tables) == 0 && length(aws_s3_account_public_access_block.this) == 1
    error_message = "Removing the catalog must keep the public access block."
  }
}

run "catalog_external_engines" {
  command = plan

  variables {
    s3_tables_catalog = { create = true, external_engine_access = true }
  }

  assert {
    condition     = aws_glue_catalog.s3_tables[0].allow_full_table_external_data_access == "True"
    error_message = "External engine access must reach AWS."
  }
}

run "lake_formation" {
  command = apply

  variables {
    s3_tables_catalog = { create = true, lake_formation = { create = true } }
  }

  assert {
    condition     = length(aws_glue_catalog.s3_tables[0].create_database_default_permissions) == 0 && length(aws_glue_catalog.s3_tables[0].create_table_default_permissions) == 0
    error_message = "With Lake Formation, IAM must not get default permissions."
  }

  assert {
    condition     = aws_lakeformation_resource.s3_tables[0].arn == "arn:aws:s3tables:us-east-1:111122223333:bucket/*" && aws_lakeformation_resource.s3_tables[0].with_federation && aws_lakeformation_resource.s3_tables[0].with_privileged_access && aws_lakeformation_resource.s3_tables[0].role_arn == "arn:aws:iam::111122223333:role/mocked" && output.lake_formation_role_arn == "arn:aws:iam::111122223333:role/mocked" && length(module.lake_formation_role) == 1
    error_message = "The table buckets must be registered with the role of the module."
  }

  assert {
    condition     = jsonencode(local.lake_formation_trust) == jsonencode({ "lakeformation.amazonaws.com" = { source_accounts = ["111122223333"] } })
    error_message = "Lake Formation may use the role only for this account."
  }

  assert {
    condition     = sort(keys(local.lake_formation_statements)) == tolist(["ListTableBuckets", "UseTableBuckets"]) && jsonencode(local.lake_formation_statements.ListTableBuckets) == jsonencode({ actions = ["s3tables:ListTableBuckets"], resources = ["*"] }) && jsonencode(local.lake_formation_statements.UseTableBuckets.resources) == jsonencode(["arn:aws:s3tables:us-east-1:111122223333:bucket/*"]) && length(local.lake_formation_statements.UseTableBuckets.actions) == 16 && alltrue([for action in local.lake_formation_statements.UseTableBuckets.actions : startswith(action, "s3tables:") && !strcontains(action, "*")])
    error_message = "The role must have only the S3 Tables actions that AWS lists."
  }
}

run "lake_formation_off_again" {
  command = apply

  variables {
    s3_tables_catalog = { create = true }
  }

  assert {
    condition     = length(aws_lakeformation_resource.s3_tables) == 0 && length(module.lake_formation_role) == 0 && length(aws_glue_catalog.s3_tables) == 1
    error_message = "Turning Lake Formation off must keep the catalog."
  }
}

run "lake_formation_extended_role" {
  command = plan

  variables {
    s3_tables_catalog = {
      create = true
      lake_formation = {
        create                   = true
        kms_key_arns             = { sales = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f" }
        managed_policy_arns      = ["arn:aws:iam::111122223333:policy/extra"]
        permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
      }
    }
  }

  assert {
    condition     = jsonencode(local.lake_formation_statements.UseTableBucketKeys) == jsonencode({ actions = ["kms:Decrypt", "kms:GenerateDataKey"], resources = ["arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"] })
    error_message = "The role must use only the named keys."
  }
}

run "lake_formation_own_role" {
  command = apply

  variables {
    s3_tables_catalog = { create = true, lake_formation = { create = true, role = { arn = "arn:aws:iam::111122223333:role/own" } } }
  }

  assert {
    condition     = length(module.lake_formation_role) == 0 && aws_lakeformation_resource.s3_tables[0].role_arn == "arn:aws:iam::111122223333:role/own" && output.lake_formation_role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "An own role must replace the role of the module."
  }
}

run "second_region" {
  command = plan

  variables {
    block_public_access = null
    s3_tables_catalog   = { create = true }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "eu-west-1" }
  }

  assert {
    condition     = length(aws_s3_account_public_access_block.this) == 0 && aws_glue_catalog.s3_tables[0].federated_catalog[0].identifier == "arn:aws:s3tables:eu-west-1:111122223333:bucket/*"
    error_message = "A second Region must add only its catalog."
  }
}

run "china_partition_with_lake_formation" {
  command = plan

  variables {
    s3_tables_catalog = { create = true, lake_formation = { create = true } }
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  assert {
    condition     = aws_glue_catalog.s3_tables[0].federated_catalog[0].identifier == "arn:aws-cn:s3tables:cn-north-1:111122223333:bucket/*" && aws_lakeformation_resource.s3_tables[0].arn == "arn:aws-cn:s3tables:cn-north-1:111122223333:bucket/*"
    error_message = "The ARNs must use the partition."
  }
}

run "alerts" {
  command = apply

  variables {
    alerts = {
      security = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:security" }
      removed  = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:security", events = ["removed"], enabled = false }
    }
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["security"].event_pattern) == jsondecode("{\"source\":[\"aws.s3\"],\"detail-type\":[\"AWS API Call via CloudTrail\"],\"detail\":{\"eventSource\":[\"s3.amazonaws.com\"],\"eventName\":[\"PutAccountPublicAccessBlock\",\"DeleteAccountPublicAccessBlock\"]}}")
    error_message = "Both changes of the account block must match by default."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["removed"].event_pattern).detail.eventName == ["DeleteAccountPublicAccessBlock"] && aws_cloudwatch_event_rule.alert["removed"].state == "DISABLED" && aws_cloudwatch_event_rule.alert["security"].state == "ENABLED"
    error_message = "events and enabled must reach the rule."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["security"].name == "shop-dev-s3-s3-account-settings-security" && aws_cloudwatch_event_rule.alert["security"].event_bus_name == "default" && aws_cloudwatch_event_target.alert["security"].arn == "arn:aws:sns:us-east-1:111122223333:security"
    error_message = "The rule must send to the topic from the default bus."
  }

  assert {
    condition     = output.alert_rule_arns["security"] == "arn:aws:events:us-east-1:111122223333:rule/mocked" && length(output.alert_rule_arns) == 2
    error_message = "The ARN of each rule must be an output."
  }
}

run "alerts_removed" {
  command = apply

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) == 0 && length(aws_cloudwatch_event_target.alert) == 0
    error_message = "Removing the alerts must remove the rules."
  }
}

run "wrong_application" {
  command = plan

  variables {
    application = "my shop"
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "too_many_tags" {
  command = plan

  variables {
    tags = { for index in range(47) : "tag${index}" => "value" }
  }

  expect_failures = [var.tags]
}

run "reserved_tag" {
  command = plan

  variables {
    tags = { "aws:owner" = "me" }
  }

  expect_failures = [var.tags]
}

run "dashboard_name_too_long" {
  command = plan

  variables {
    storage_lens = { "a123456789012345678901234567890123456789012345678901234" = {} }
  }

  expect_failures = [var.storage_lens]
}

run "dashboard_name_with_dot" {
  command = plan

  variables {
    application  = "shop.web"
    storage_lens = { all = {} }
  }

  expect_failures = [var.storage_lens]
}

run "dashboard_null" {
  command = plan

  variables {
    storage_lens = { all = null }
  }

  expect_failures = [var.storage_lens]
}

run "unknown_tier" {
  command = plan

  variables {
    storage_lens = { all = { tier = "paid" } }
  }

  expect_failures = [var.storage_lens]
}

run "unknown_metric" {
  command = plan

  variables {
    storage_lens = { all = { tier = "advanced", advanced_metrics = ["everything"] } }
  }

  expect_failures = [var.storage_lens]
}

run "advanced_metrics_on_free" {
  command = plan

  variables {
    storage_lens = { all = { advanced_metrics = ["activity"] } }
  }

  expect_failures = [var.storage_lens]
}

run "prefix_metrics_on_free" {
  command = plan

  variables {
    storage_lens = { all = { prefix_metrics = {} } }
  }

  expect_failures = [var.storage_lens]
}

run "cloudwatch_on_free" {
  command = plan

  variables {
    storage_lens = { all = { export = { cloudwatch = true } } }
  }

  expect_failures = [var.storage_lens]
}

run "advanced_without_metrics" {
  command = plan

  variables {
    storage_lens = { all = { tier = "advanced" } }
  }

  expect_failures = [var.storage_lens]
}

run "prefix_depth_too_high" {
  command = plan

  variables {
    storage_lens = { all = { tier = "advanced", advanced_metrics = ["activity"], prefix_metrics = { max_depth = 11 } } }
  }

  expect_failures = [var.storage_lens]
}

run "prefix_percentage_too_low" {
  command = plan

  variables {
    storage_lens = { all = { tier = "advanced", advanced_metrics = ["activity"], prefix_metrics = { min_storage_bytes_percentage = 0.5 } } }
  }

  expect_failures = [var.storage_lens]
}

run "organization_arn_wrong" {
  command = plan

  variables {
    storage_lens = { all = { organization = { arn = "o-a1b2c3d4e5" } } }
  }

  expect_failures = [var.storage_lens]
}

run "include_and_exclude" {
  command = plan

  variables {
    storage_lens = { all = { include = { regions = ["us-east-1"] }, exclude = { regions = ["us-west-2"] } } }
  }

  expect_failures = [var.storage_lens]
}

run "empty_filter" {
  command = plan

  variables {
    storage_lens = { all = { include = {} } }
  }

  expect_failures = [var.storage_lens]
}

run "filter_with_wrong_bucket" {
  command = plan

  variables {
    storage_lens = { all = { exclude = { bucket_arns = ["scratch-bucket"] } } }
  }

  expect_failures = [var.storage_lens]
}

run "filter_with_wrong_region" {
  command = plan

  variables {
    storage_lens = { all = { include = { regions = ["Europe"] } } }
  }

  expect_failures = [var.storage_lens]
}

run "organization_limited_by_bucket" {
  command = plan

  variables {
    storage_lens = {
      all = {
        organization = { arn = "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5" }
        include      = { bucket_arns = ["arn:aws:s3:::orders-bucket"] }
      }
    }
  }

  expect_failures = [var.storage_lens]
}

run "empty_export" {
  command = plan

  variables {
    storage_lens = { all = { export = {} } }
  }

  expect_failures = [var.storage_lens]
}

run "export_wrong_format" {
  command = plan

  variables {
    encryption   = "aws_key"
    storage_lens = { all = { export = { bucket = { arn = "arn:aws:s3:::lens-reports", format = "JSON" } } } }
  }

  expect_failures = [var.storage_lens]
}

run "export_wrong_account" {
  command = plan

  variables {
    encryption   = "aws_key"
    storage_lens = { all = { export = { bucket = { arn = "arn:aws:s3:::lens-reports", account_id = "1234" } } } }
  }

  expect_failures = [var.storage_lens]
}

run "export_wrong_prefix" {
  command = plan

  variables {
    encryption   = "aws_key"
    storage_lens = { all = { export = { bucket = { arn = "arn:aws:s3:::lens-reports", prefix = "/lens" } } } }
  }

  expect_failures = [var.storage_lens]
}

run "unknown_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "export_without_key" {
  command = plan

  variables {
    storage_lens = { all = { export = { table = true } } }
  }

  expect_failures = [var.kms_key_arn]
}

run "key_without_export" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    storage_lens = { all = {} }
  }

  expect_failures = [var.kms_key_arn]
}

run "key_alias" {
  command = plan

  variables {
    kms_key_arn  = "alias/lens"
    storage_lens = { all = { export = { table = true } } }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [var.kms_key_arn]
}

run "key_disabled" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    storage_lens = { all = { export = { table = true } } }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      aws_account_id = "111122223333"
      enabled        = false
      key_state      = "Disabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_aws" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    storage_lens = { all = { export = { table = true } } }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_for_signing" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    storage_lens = { all = { export = { table = true } } }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "SIGN_VERIFY"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_another_account" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    storage_lens = { all = { export = { table = true } } }
  }

  override_data {
    target = data.aws_caller_identity.current
    values = { account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_another_region" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    storage_lens = { all = { export = { table = true } } }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "eu-west-1" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "dashboard_in_a_region_without_storage_lens_home" {
  command = plan

  variables {
    storage_lens = { all = {} }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "af-south-1" }
  }

  expect_failures = [aws_s3control_storage_lens_configuration.this]
}

run "catalog_in_a_region_that_needs_lake_formation" {
  command = plan

  variables {
    s3_tables_catalog = { create = true }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "me-central-1" }
  }

  expect_failures = [aws_glue_catalog.s3_tables]
}

run "lake_formation_without_catalog" {
  command = plan

  variables {
    s3_tables_catalog = { lake_formation = { create = true } }
  }

  expect_failures = [var.s3_tables_catalog]
}

run "external_engines_without_catalog" {
  command = plan

  variables {
    s3_tables_catalog = { external_engine_access = true }
  }

  expect_failures = [var.s3_tables_catalog]
}

run "role_without_lake_formation" {
  command = plan

  variables {
    s3_tables_catalog = { create = true, lake_formation = { role = { arn = "arn:aws:iam::111122223333:role/own" } } }
  }

  expect_failures = [var.s3_tables_catalog]
}

run "own_role_and_extensions" {
  command = plan

  variables {
    s3_tables_catalog = { create = true, lake_formation = { create = true, role = { arn = "arn:aws:iam::111122223333:role/own" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra"] } }
  }

  expect_failures = [var.s3_tables_catalog]
}

run "own_role_wrong_arn" {
  command = plan

  variables {
    s3_tables_catalog = { create = true, lake_formation = { create = true, role = { arn = "own" } } }
  }

  expect_failures = [var.s3_tables_catalog]
}

run "table_key_alias" {
  command = plan

  variables {
    s3_tables_catalog = { create = true, lake_formation = { create = true, kms_key_arns = { sales = "alias/sales" } } }
  }

  expect_failures = [var.s3_tables_catalog]
}

run "alert_label_wrong" {
  command = plan

  variables {
    alerts = { "Security_Team" = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:security" } }
  }

  expect_failures = [var.alerts]
}

run "alert_name_too_long" {
  command = plan

  variables {
    alerts = { "a12345678901234567890123456789012345678901" = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:security" } }
  }

  expect_failures = [var.alerts]
}

run "alert_fifo_topic" {
  command = plan

  variables {
    alerts = { security = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:security.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "alert_unknown_event" {
  command = plan

  variables {
    alerts = { security = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:security", events = ["read"] } }
  }

  expect_failures = [var.alerts]
}

run "access_grants" {
  command   = apply
  state_key = "access_grants"

  variables {
    access_grants = { create = true, identity_center_arn = "arn:aws:sso:::instance/ssoins-1234567890abcdef", account_ids = ["444455556666", "777788889999"] }
  }

  assert {
    condition     = aws_s3control_access_grants_instance.this[0].identity_center_arn == "arn:aws:sso:::instance/ssoins-1234567890abcdef" && aws_s3control_access_grants_instance.this[0].tags["ManagedBy"] == "Terraform" && output.access_grants_instance_arn == "arn:aws:s3:us-east-1:111122223333:access-grants/default"
    error_message = "The instance must have its settings."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3control_access_grants_instance_resource_policy.this[0].policy).Statement) == jsonencode([{ Action = ["s3:GetAccessGrantsInstanceForPrefix", "s3:GetDataAccess", "s3:ListAccessGrants", "s3:ListAccessGrantsLocations", "s3:ListCallerAccessGrants"], Effect = "Allow", Principal = { AWS = ["arn:aws:iam::444455556666:root", "arn:aws:iam::777788889999:root"] }, Resource = "arn:aws:s3:us-east-1:111122223333:access-grants/default", Sid = "UseGrantsFromOtherAccounts" }])
    error_message = "Only the named accounts may ask."
  }

  assert {
    condition     = jsonencode(jsondecode(output.access_grants_user_policy_json).Statement) == jsonencode([{ Action = ["s3:GetAccessGrantsInstanceForPrefix", "s3:GetDataAccess", "s3:ListCallerAccessGrants"], Effect = "Allow", Resource = ["arn:aws:s3:us-east-1:111122223333:access-grants/default"], Sid = "AskForAccess" }])
    error_message = "A role may only ask for access."
  }
}

run "access_grants_only_this_account" {
  command   = apply
  state_key = "access_grants"

  variables {
    access_grants = { create = true, identity_center_arn = null, account_ids = null }
  }

  assert {
    condition     = length(aws_s3control_access_grants_instance.this) == 1 && length(aws_s3control_access_grants_instance_resource_policy.this) == 0
    error_message = "Without account_ids no other account has access."
  }
}

run "access_grants_off_again" {
  command   = apply
  state_key = "access_grants"

  assert {
    condition     = length(aws_s3control_access_grants_instance.this) == 0 && length(aws_s3_account_public_access_block.this) == 1
    error_message = "Only the instance must go."
  }
}

run "access_grants_not_created" {
  command = plan

  variables {
    access_grants = { account_ids = ["444455556666"] }
  }

  expect_failures = [var.access_grants]
}

run "access_grants_wrong_identity_center" {
  command = plan

  variables {
    access_grants = { create = true, identity_center_arn = "ssoins-1" }
  }

  expect_failures = [var.access_grants]
}

run "access_grants_wrong_account" {
  command = plan

  variables {
    access_grants = { create = true, account_ids = ["1"] }
  }

  expect_failures = [var.access_grants]
}

run "every_prefix_with_customer_key" {
  command = plan

  variables {
    kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    storage_lens = { all = { tier = "advanced", advanced_metrics = ["activity"], prefix_metrics = { delimiter = "|" }, all_prefixes_export = { bucket = { arn = "arn:aws:s3:::lens-reports", prefix = "all" } } } }
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].expanded_prefixes_data_export[0].s3_bucket_destination[0].arn == "arn:aws:s3:::lens-reports" && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].expanded_prefixes_data_export[0].s3_bucket_destination[0].account_id == "111122223333" && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].expanded_prefixes_data_export[0].s3_bucket_destination[0].prefix == "all" && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].expanded_prefixes_data_export[0].s3_bucket_destination[0].format == "Parquet" && length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].expanded_prefixes_data_export[0].storage_lens_table_destination) == 0 && length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].data_export) == 0
    error_message = "The report of every prefix must go to the bucket, and only there."
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].expanded_prefixes_data_export[0].s3_bucket_destination[0].encryption[0].sse_kms[0].key_id == var.kms_key_arn && length(data.aws_kms_key.this) == 1 && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].prefix_delimiter == "|"
    error_message = "It uses the checked key, and the delimiter of prefix_metrics."
  }
}

run "every_prefix_with_aws_key" {
  command = plan

  variables {
    encryption   = "aws_key"
    storage_lens = { all = { tier = "advanced", advanced_metrics = ["activity"], all_prefixes_export = { table = true, delimiter = "." } }, plain = {} }
  }

  assert {
    condition     = aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].expanded_prefixes_data_export[0].storage_lens_table_destination[0].enabled && length(aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].expanded_prefixes_data_export[0].storage_lens_table_destination[0].encryption[0].sse_s3) == 1 && aws_s3control_storage_lens_configuration.this["all"].storage_lens_configuration[0].prefix_delimiter == "."
    error_message = "The table is encrypted by S3, and the delimiter reaches AWS."
  }

  assert {
    condition     = length(aws_s3control_storage_lens_configuration.this["plain"].storage_lens_configuration[0].expanded_prefixes_data_export) == 0 && aws_s3control_storage_lens_configuration.this["plain"].storage_lens_configuration[0].prefix_delimiter == null
    error_message = "Without the input there is no such report."
  }
}

run "every_prefix_free_fails" {
  command = plan

  variables {
    encryption   = "aws_key"
    storage_lens = { all = { all_prefixes_export = { table = true } } }
  }

  expect_failures = [var.storage_lens]
}

run "every_prefix_nowhere_fails" {
  command = plan

  variables {
    encryption   = "aws_key"
    storage_lens = { all = { tier = "advanced", advanced_metrics = ["activity"], all_prefixes_export = {} } }
  }

  expect_failures = [var.storage_lens]
}

run "every_prefix_two_delimiters_fails" {
  command = plan

  variables {
    encryption   = "aws_key"
    storage_lens = { all = { tier = "advanced", advanced_metrics = ["activity"], prefix_metrics = {}, all_prefixes_export = { table = true, delimiter = "." } } }
  }

  expect_failures = [var.storage_lens]
}

run "every_prefix_bucket_fails" {
  command = plan

  variables {
    encryption   = "aws_key"
    storage_lens = { all = { tier = "advanced", advanced_metrics = ["activity"], all_prefixes_export = { bucket = { arn = "lens-reports" } } } }
  }

  expect_failures = [var.storage_lens]
}
