variables {
  application = "shop"
  environment = "dev"
  name        = "lake"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_resource "aws_s3tables_table_bucket" {
    defaults = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake" }
  }

  mock_resource "aws_s3tables_table" {
    defaults = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake/table/0f0f0f0f-0000-0000-0000-000000000000" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/shop-dev-lake-s3tables-replication-eu-west-1" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }
}

mock_provider "aws" {
  alias = "fresh"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_resource "aws_s3tables_table_bucket" {
    defaults = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/shop-dev-lake-s3tables-replication-eu-west-1" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_s3tables_table_bucket.this[0].name == "shop-dev-lake" && aws_s3tables_table_bucket.this[0].force_destroy == false
    error_message = "The bucket has the name of the call and force_destroy is off."
  }

  assert {
    condition     = aws_s3tables_table_bucket.this[0].encryption_configuration.sse_algorithm == "aws:kms" && aws_s3tables_table_bucket.this[0].encryption_configuration.kms_key_arn == var.kms_key_arn && join(",", keys(data.aws_kms_key.this)) == "bucket"
    error_message = "The bucket uses the key of the caller, and the key is checked."
  }

  assert {
    condition     = aws_s3tables_table_bucket.this[0].maintenance_configuration.iceberg_unreferenced_file_removal.status == "enabled" && aws_s3tables_table_bucket.this[0].maintenance_configuration.iceberg_unreferenced_file_removal.settings.unreferenced_days == 3 && aws_s3tables_table_bucket.this[0].maintenance_configuration.iceberg_unreferenced_file_removal.settings.non_current_days == 10
    error_message = "Unreferenced file removal has the AWS defaults."
  }

  assert {
    condition     = aws_s3tables_table_bucket.this[0].tags["Name"] == "shop-dev-lake" && aws_s3tables_table_bucket.this[0].tags["ManagedBy"] == "Terraform"
    error_message = "The bucket has the governance tags."
  }

  assert {
    condition     = length(aws_s3tables_namespace.this) + length(aws_s3tables_table.this) + length(aws_s3tables_table_policy.this) + length(aws_s3tables_table_bucket_policy.this) + length(module.replication_role) + length(aws_s3tables_table_bucket_replication.this) + length(aws_s3tables_table_replication.this) + length(aws_cloudwatch_event_rule.alert) + length(aws_cloudwatch_event_target.alert) == 0
    error_message = "Nothing else is created by default."
  }

  assert {
    condition     = output.arn == "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake" && output.name == "shop-dev-lake" && length(output.namespaces) + length(output.table_arns) + length(output.alarm_arns) + length(output.alert_rule_arns) == 0 && output.replication_role_arn == null
    error_message = "Only the bucket outputs have values."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json).Statement[0].Resource == ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake"] && jsondecode(output.reader_policy_json).Statement[0].Action == ["s3tables:GetNamespace", "s3tables:GetTableBucket", "s3tables:ListNamespaces", "s3tables:ListTables"]
    error_message = "Readers list the bucket and its namespaces and tables."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json).Statement[1].Resource == ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake/table/*"] && jsondecode(output.reader_policy_json).Statement[1].Action == ["s3tables:GetTable", "s3tables:GetTableData", "s3tables:GetTableMetadataLocation"]
    error_message = "Readers read tables and write nothing."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json).Statement[2].Action == ["kms:Decrypt", "kms:GenerateDataKey"] && jsondecode(output.reader_policy_json).Statement[2].Resource == [var.kms_key_arn]
    error_message = "Readers may use the key."
  }

  assert {
    condition     = jsondecode(output.writer_policy_json).Statement[0].Action == ["s3tables:CreateNamespace", "s3tables:CreateTable", "s3tables:GetNamespace", "s3tables:GetTableBucket", "s3tables:ListNamespaces", "s3tables:ListTables"]
    error_message = "Writers create namespaces and tables."
  }

  assert {
    condition     = jsondecode(output.writer_policy_json).Statement[1].Action == ["s3tables:GetChannel", "s3tables:GetTable", "s3tables:GetTableData", "s3tables:GetTableMetadataLocation", "s3tables:PutTableData", "s3tables:UpdateTableMetadataLocation"]
    error_message = "Writers write and commit table data."
  }

  assert {
    condition     = !strcontains(output.writer_policy_json, "Delete") && !strcontains(output.writer_policy_json, "Rename")
    error_message = "Writers cannot delete or rename."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = aws_s3tables_table_bucket.this[0].encryption_configuration.sse_algorithm == "AES256" && aws_s3tables_table_bucket.this[0].encryption_configuration.kms_key_arn == null && length(data.aws_kms_key.this) == 0
    error_message = "aws_key is SSE-S3 without a key."
  }

  assert {
    condition     = length(jsondecode(output.reader_policy_json).Statement) == 2 && length(jsondecode(output.writer_policy_json).Statement) == 2
    error_message = "No KMS statement without a key."
  }
}

run "namespaces_and_tables" {
  command = apply

  variables {
    tags = { Team = "data", Name = "ignored" }

    force_destroy             = true
    unreferenced_file_removal = { enabled = false, unreferenced_days = 7, noncurrent_days = 1 }

    namespaces = {
      sales = {}
      web   = { name = "web_events" }
    }

    tables = {
      orders = {
        namespace = "sales"
        schema = [
          { name = "order_id", type = "long", required = true },
          { name = "total", type = "decimal(12,2)" },
          { name = "code", type = "fixed(4)" },
        ]
        properties = { "write.parquet.compression-codec" = "zstd" }
      }
      clicks-raw = {
        namespace           = "web"
        name                = "clicks"
        encryption          = "customer_key"
        kms_key_arn         = "arn:aws:kms:eu-west-1:111122223333:key/66666666-7777-4888-9999-000000000000"
        compaction          = { enabled = false, target_file_size_mb = 64 }
        snapshot_management = { enabled = false, min_snapshots_to_keep = 3, max_snapshot_age_hours = 240 }
        tags                = { Data = "web", ManagedBy = "ignored" }
        policy_statements = {
          Partner = {
            principals = ["arn:aws:iam::444455556666:role/partner"]
            actions    = ["s3tables:GetTable", "s3tables:GetTableData"]
            conditions = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }]
          }
        }
      }
      plain = {
        namespace  = "sales"
        encryption = "aws_key"
      }
    }
  }

  assert {
    condition     = aws_s3tables_table_bucket.this[0].force_destroy && aws_s3tables_table_bucket.this[0].maintenance_configuration.iceberg_unreferenced_file_removal.status == "disabled" && aws_s3tables_table_bucket.this[0].maintenance_configuration.iceberg_unreferenced_file_removal.settings.unreferenced_days == 7 && aws_s3tables_table_bucket.this[0].maintenance_configuration.iceberg_unreferenced_file_removal.settings.non_current_days == 1
    error_message = "The bucket settings reach the bucket."
  }

  assert {
    condition     = aws_s3tables_namespace.this["sales"].namespace == "sales" && aws_s3tables_namespace.this["web"].namespace == "web_events" && aws_s3tables_namespace.this["web"].table_bucket_arn == "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake"
    error_message = "The name of a namespace is name, or the key."
  }

  assert {
    condition     = aws_s3tables_table.this["orders"].name == "orders" && aws_s3tables_table.this["orders"].namespace == "sales" && aws_s3tables_table.this["orders"].format == "ICEBERG" && aws_s3tables_table.this["clicks-raw"].name == "clicks" && aws_s3tables_table.this["clicks-raw"].namespace == "web_events"
    error_message = "A table takes its name and the name of its namespace."
  }

  assert {
    condition     = [for field in aws_s3tables_table.this["orders"].metadata[0].iceberg[0].schema[0].field : "${field.name} ${field.type} ${field.required}"] == ["order_id long true", "total decimal(12,2) false", "code fixed(4) false"]
    error_message = "The schema keeps the order of the fields."
  }

  assert {
    condition     = aws_s3tables_table.this["orders"].metadata[0].iceberg[0].properties["write.parquet.compression-codec"] == "zstd" && length(aws_s3tables_table.this["plain"].metadata) == 0
    error_message = "properties go with the schema, and a table without a schema has no metadata."
  }

  assert {
    condition     = aws_s3tables_table.this["orders"].maintenance_configuration.iceberg_compaction.status == "enabled" && aws_s3tables_table.this["orders"].maintenance_configuration.iceberg_compaction.settings.target_file_size_mb == 512 && aws_s3tables_table.this["orders"].maintenance_configuration.iceberg_snapshot_management.status == "enabled" && aws_s3tables_table.this["orders"].maintenance_configuration.iceberg_snapshot_management.settings.min_snapshots_to_keep == 1 && aws_s3tables_table.this["orders"].maintenance_configuration.iceberg_snapshot_management.settings.max_snapshot_age_hours == 120
    error_message = "Table maintenance has the AWS defaults."
  }

  assert {
    condition     = aws_s3tables_table.this["clicks-raw"].maintenance_configuration.iceberg_compaction.status == "disabled" && aws_s3tables_table.this["clicks-raw"].maintenance_configuration.iceberg_compaction.settings.target_file_size_mb == 64 && aws_s3tables_table.this["clicks-raw"].maintenance_configuration.iceberg_snapshot_management.status == "disabled" && aws_s3tables_table.this["clicks-raw"].maintenance_configuration.iceberg_snapshot_management.settings.min_snapshots_to_keep == 3 && aws_s3tables_table.this["clicks-raw"].maintenance_configuration.iceberg_snapshot_management.settings.max_snapshot_age_hours == 240
    error_message = "Table maintenance can be changed and turned off."
  }

  assert {
    condition     = aws_s3tables_table.this["clicks-raw"].encryption_configuration.sse_algorithm == "aws:kms" && aws_s3tables_table.this["clicks-raw"].encryption_configuration.kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/66666666-7777-4888-9999-000000000000" && aws_s3tables_table.this["plain"].encryption_configuration.sse_algorithm == "AES256" && aws_s3tables_table.this["plain"].encryption_configuration.kms_key_arn == null
    error_message = "A table can have its own encryption, with the key exactly as the caller wrote it."
  }

  assert {
    condition     = join(",", keys(data.aws_kms_key.this)) == "bucket,table/clicks-raw" && join(",", jsondecode(output.reader_policy_json).Statement[2].Resource) == join(",", sort([var.kms_key_arn, "arn:aws:kms:eu-west-1:111122223333:key/66666666-7777-4888-9999-000000000000"]))
    error_message = "Every key is checked and is in the policies."
  }

  assert {
    condition     = aws_s3tables_table.this["clicks-raw"].tags["Team"] == "data" && aws_s3tables_table.this["clicks-raw"].tags["Data"] == "web" && aws_s3tables_table.this["clicks-raw"].tags["ManagedBy"] == "Terraform" && aws_s3tables_table.this["clicks-raw"].tags["Name"] == "shop-dev-lake-clicks-raw"
    error_message = "Table tags merge, and the governance tags win."
  }

  assert {
    condition     = join(",", keys(aws_s3tables_table_policy.this)) == "clicks-raw" && aws_s3tables_table_policy.this["clicks-raw"].name == "clicks" && aws_s3tables_table_policy.this["clicks-raw"].namespace == "web_events"
    error_message = "Only a table with statements gets a policy."
  }

  assert {
    condition     = jsondecode(aws_s3tables_table_policy.this["clicks-raw"].resource_policy).Statement[0].Sid == "Partner" && jsondecode(aws_s3tables_table_policy.this["clicks-raw"].resource_policy).Statement[0].Principal.AWS == ["arn:aws:iam::444455556666:role/partner"] && jsondecode(aws_s3tables_table_policy.this["clicks-raw"].resource_policy).Statement[0].Resource == aws_s3tables_table.this["clicks-raw"].arn && jsondecode(aws_s3tables_table_policy.this["clicks-raw"].resource_policy).Statement[0].Condition.StringEquals["aws:PrincipalOrgID"] == ["o-a1b2c3d4e5"]
    error_message = "The table policy names the principals, the table and the conditions."
  }

  assert {
    condition     = output.namespaces == tomap({ sales = "sales", web = "web_events" }) && join(",", keys(output.table_arns)) == "clicks-raw,orders,plain"
    error_message = "Namespaces and table ARNs are outputs by the keys of the caller."
  }
}

run "created_once" {
  command   = apply
  providers = { aws = aws.fresh }
  state_key = "ignore"

  variables {
    namespaces = { sales = {} }

    tables = {
      orders = { namespace = "sales", schema = [{ name = "id", type = "long" }] }
    }
  }

  assert {
    condition     = length(aws_s3tables_table.this["orders"].metadata[0].iceberg[0].schema[0].field) == 1
    error_message = "The table is created with the schema."
  }
}

run "schema_and_bucket_key_change_keep_the_table" {
  command   = apply
  providers = { aws = aws.fresh }
  state_key = "ignore"

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/66666666-7777-4888-9999-000000000000"
    namespaces  = { sales = {} }

    tables = {
      orders = {
        namespace  = "sales"
        schema     = [{ name = "id", type = "string" }, { name = "added", type = "int" }]
        properties = { "write.parquet.compression-codec" = "zstd" }
      }
    }
  }

  assert {
    condition     = output.table_arns["orders"] == run.created_once.table_arns["orders"]
    error_message = "A new schema or bucket key never replaces a table."
  }

  assert {
    condition     = [for field in aws_s3tables_table.this["orders"].metadata[0].iceberg[0].schema[0].field : field.type] == ["long"]
    error_message = "Schema changes in Terraform are ignored."
  }

  assert {
    condition     = aws_s3tables_table_bucket.this[0].encryption_configuration.kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/66666666-7777-4888-9999-000000000000"
    error_message = "The bucket takes the new key."
  }
}

run "rename_keeps_the_table" {
  command   = apply
  providers = { aws = aws.fresh }
  state_key = "ignore"

  variables {
    namespaces = { sales = {} }

    tables = {
      orders = { namespace = "sales", name = "orders_v2", schema = [{ name = "id", type = "long" }] }
    }
  }

  assert {
    condition     = aws_s3tables_table.this["orders"].name == "orders_v2" && output.table_arns["orders"] == run.created_once.table_arns["orders"]
    error_message = "A new name renames the table in place."
  }
}

run "existing_table_bucket" {
  command = apply

  variables {
    existing_table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake" }
    namespaces            = { web = {} }

    tables = {
      returns = { namespace = "sales", schema = [{ name = "id", type = "long" }] }
      visits  = { namespace = "web" }
    }
  }

  assert {
    condition     = length(aws_s3tables_table_bucket.this) + length(aws_s3tables_table_bucket_policy.this) + length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "No bucket, bucket policy or alert for an existing bucket."
  }

  assert {
    condition     = aws_s3tables_table.this["returns"].table_bucket_arn == "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake" && aws_s3tables_table.this["returns"].namespace == "sales" && aws_s3tables_table.this["visits"].namespace == "web" && aws_s3tables_namespace.this["web"].table_bucket_arn == "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake"
    error_message = "Tables go into the existing bucket, in its namespaces or in new ones."
  }

  assert {
    condition     = output.arn == "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake" && output.name == "shop-dev-lake" && output.namespaces == tomap({ web = "web" })
    error_message = "The outputs describe the existing bucket."
  }

  assert {
    condition     = jsondecode(output.writer_policy_json).Statement[0].Resource == ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake"]
    error_message = "The policies cover the existing bucket."
  }
}

run "policy_for_other_accounts" {
  command = apply

  variables {
    replication_sources = { main = { role_arn = "arn:aws:iam::444455556666:role/source" } }

    policy_statements = {
      Partner = {
        principals = ["arn:aws:iam::444455556666:root"]
        actions    = ["s3tables:GetTableBucket", "s3tables:GetTableData"]
      }
    }
  }

  assert {
    condition     = [for statement in jsondecode(aws_s3tables_table_bucket_policy.this[0].resource_policy).Statement : statement.Sid] == ["ReplicationmainBucket", "ReplicationmainTables", "Partner"]
    error_message = "The bucket policy has the replication statements and those of the caller."
  }

  assert {
    condition     = jsondecode(aws_s3tables_table_bucket_policy.this[0].resource_policy).Statement[0].Principal.AWS == "arn:aws:iam::444455556666:root" && jsondecode(aws_s3tables_table_bucket_policy.this[0].resource_policy).Statement[0].Condition.ArnEquals["aws:PrincipalArn"] == ["arn:aws:iam::444455556666:role/source"] && jsondecode(aws_s3tables_table_bucket_policy.this[0].resource_policy).Statement[0].Action == ["s3tables:CreateNamespace", "s3tables:CreateTable"] && jsondecode(aws_s3tables_table_bucket_policy.this[0].resource_policy).Statement[0].Resource == ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake"]
    error_message = "Only the role of the source can create in the bucket."
  }

  assert {
    condition     = jsondecode(aws_s3tables_table_bucket_policy.this[0].resource_policy).Statement[1].Action == ["s3tables:GetTableData", "s3tables:PutTableData", "s3tables:PutTableMaintenanceConfiguration", "s3tables:UpdateTableMetadataLocation"] && jsondecode(aws_s3tables_table_bucket_policy.this[0].resource_policy).Statement[1].Resource == ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake/table/*"]
    error_message = "The role of the source writes the replicas."
  }

  assert {
    condition     = jsondecode(aws_s3tables_table_bucket_policy.this[0].resource_policy).Statement[2].Resource == ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake", "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake/table/*"] && !can(jsondecode(aws_s3tables_table_bucket_policy.this[0].resource_policy).Statement[2].Condition)
    error_message = "A statement of the caller covers the bucket and its tables."
  }
}

run "replication" {
  command = apply

  variables {
    namespaces = { sales = {} }

    tables = {
      orders = { namespace = "sales" }
      ledger = { namespace = "sales", encryption = "customer_key", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/66666666-7777-4888-9999-000000000000", replicate_to = ["analytics"] }
    }

    replication = {
      destinations = {
        dr        = { table_bucket_arn = "arn:aws:s3tables:us-west-2:444455556666:bucket/shop-dev-lake-dr", kms_key_arn = "arn:aws:kms:us-west-2:444455556666:key/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee", all_tables = true }
        analytics = { table_bucket_arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-analytics" }
      }
    }
  }

  assert {
    condition     = length(module.replication_role) == 1 && module.replication_role[0].name == "shop-dev-lake-s3tables-replication-eu-west-1" && output.replication_role_arn == "arn:aws:iam::111122223333:role/shop-dev-lake-s3tables-replication-eu-west-1"
    error_message = "The module creates the role, with service and Region in its name."
  }

  assert {
    condition     = aws_s3tables_table_bucket_replication.this[0].table_bucket_arn == "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake" && aws_s3tables_table_bucket_replication.this[0].role == "arn:aws:iam::111122223333:role/shop-dev-lake-s3tables-replication-eu-west-1" && [for destination in aws_s3tables_table_bucket_replication.this[0].rule[0].destination : destination.destination_table_bucket_arn] == ["arn:aws:s3tables:us-west-2:444455556666:bucket/shop-dev-lake-dr"]
    error_message = "The bucket replicates to the destinations with all_tables."
  }

  assert {
    condition     = join(",", keys(aws_s3tables_table_replication.this)) == "ledger" && [for destination in aws_s3tables_table_replication.this["ledger"].rule[0].destination : destination.destination_table_bucket_arn] == ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-analytics"] && aws_s3tables_table_replication.this["ledger"].role == "arn:aws:iam::111122223333:role/shop-dev-lake-s3tables-replication-eu-west-1"
    error_message = "A table with replicate_to has its own replication."
  }

  assert {
    condition     = local.replication_role_statements.ReadSourceTables.resources == ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake/table/*"] && local.replication_role_statements.ListSourceTables.resources == ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake"]
    error_message = "The role reads the source only."
  }

  assert {
    condition     = sort(local.replication_role_statements.CreateInDestinations.resources) == sort(["arn:aws:s3tables:us-west-2:444455556666:bucket/shop-dev-lake-dr", "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-analytics"]) && sort(local.replication_role_statements.WriteReplicas.resources) == sort(["arn:aws:s3tables:us-west-2:444455556666:bucket/shop-dev-lake-dr/table/*", "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-analytics/table/*"])
    error_message = "The role writes into the destinations only."
  }

  assert {
    condition     = sort(local.replication_role_statements.DecryptSource.resources) == sort([var.kms_key_arn, "arn:aws:kms:eu-west-1:111122223333:key/66666666-7777-4888-9999-000000000000"]) && local.replication_role_statements.DecryptSource.conditions[0].values == ["s3.eu-west-1.amazonaws.com"] && local.replication_role_statements.DecryptSource.conditions[1].values == ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake/table/*"]
    error_message = "The role decrypts with the source keys, only for the source tables."
  }

  assert {
    condition     = join(",", local.replication_role_statements.EncryptReplicas.resources) == "arn:aws:kms:us-west-2:444455556666:key/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee" && join(",", sort(local.replication_role_statements.EncryptReplicas.conditions[0].values)) == "s3.eu-west-1.amazonaws.com,s3.us-west-2.amazonaws.com"
    error_message = "The role encrypts with the keys of the destinations."
  }

  assert {
    condition     = length(aws_s3tables_table_bucket_policy.this) == 0
    error_message = "The source needs no bucket policy."
  }
}

run "replication_turned_off" {
  command = apply

  variables {
    namespaces = { sales = {} }

    tables = {
      orders = { namespace = "sales" }
    }
  }

  assert {
    condition     = length(module.replication_role) + length(aws_s3tables_table_bucket_replication.this) + length(aws_s3tables_table_replication.this) == 0 && output.replication_role_arn == null && length(aws_s3tables_table_bucket.this) == 1
    error_message = "Removing replication removes the role and the configurations only."
  }
}

run "replication_own_role_on_existing_bucket" {
  command   = apply
  state_key = "attach"

  variables {
    existing_table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake" }
    encryption            = "aws_key"
    kms_key_arn           = null

    tables = {
      returns = { namespace = "sales", replicate_to = ["dr"] }
    }

    replication = {
      destinations = { dr = { table_bucket_arn = "arn:aws:s3tables:us-west-2:444455556666:bucket/shop-dev-lake-dr" } }
      role         = { arn = "arn:aws:iam::111122223333:role/own" }
    }
  }

  assert {
    condition     = length(module.replication_role) == 0 && output.replication_role_arn == "arn:aws:iam::111122223333:role/own" && aws_s3tables_table_replication.this["returns"].role == "arn:aws:iam::111122223333:role/own" && length(aws_s3tables_table_bucket_replication.this) == 0
    error_message = "role brings an own role, and an existing bucket gets table replication only."
  }

  assert {
    condition     = !contains(keys(local.replication_role_statements), "DecryptSource") && !contains(keys(local.replication_role_statements), "EncryptReplicas")
    error_message = "No KMS statement without keys."
  }
}

run "replication_role_extended" {
  command   = apply
  state_key = "extended"

  variables {
    replication = {
      destinations             = { dr = { table_bucket_arn = "arn:aws:s3tables:us-west-2:444455556666:bucket/shop-dev-lake-dr", all_tables = true } }
      managed_policy_arns      = ["arn:aws:iam::111122223333:policy/more"]
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    }
  }

  assert {
    condition     = length(module.replication_role) == 1 && var.replication.permissions_boundary_arn == "arn:aws:iam::111122223333:policy/boundary"
    error_message = "The role takes more policies and a boundary."
  }
}

run "alarms_off" {
  command = apply

  variables {
    namespaces = { sales = {} }

    tables = {
      events = { namespace = "sales", putrows = true, schema = [{ name = "id", type = "long" }] }
      clicks = { namespace = "sales", putrows = true, schema = [{ name = "id", type = "long" }] }
      orders = { namespace = "sales" }
    }
  }

  assert {
    condition     = length(output.alarm_arns) == 0 && length(local.alarms) == 0
    error_message = "Alarms are off by default."
  }
}

run "alarms_on" {
  command = apply

  variables {
    namespaces = { sales = {} }

    tables = {
      events = { namespace = "sales", putrows = true, schema = [{ name = "id", type = "long" }] }
      clicks = { namespace = "sales", putrows = true, schema = [{ name = "id", type = "long" }] }
      orders = { namespace = "sales" }
    }

    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts"
      thresholds    = { events_commit_blocked = 2 }
    }
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "clicks_commit_blocked,events_commit_blocked"
    error_message = "One alarm for each table that PutRows writes to."
  }

  assert {
    condition     = local.alarms["events_commit_blocked"].threshold == 2 && local.alarms["clicks_commit_blocked"].threshold == 1 && local.alarms["clicks_commit_blocked"].comparison_operator == "GreaterThanOrEqualToThreshold" && local.alarms["clicks_commit_blocked"].treat_missing_data == "notBreaching"
    error_message = "The threshold is 1 unless the caller sets it, and no data is fine."
  }

  assert {
    condition     = local.alarms["events_commit_blocked"].metric_queries.blocked.expression == "SELECT SUM(PutRowsCommitBlocked) FROM \"AWS/S3/Tables\" WHERE TableBucketName = 'shop-dev-lake' AND Namespace = 'sales' AND TableName = 'events'" && local.alarms["events_commit_blocked"].metric_queries.blocked.period == 300
    error_message = "The alarm asks for the metric of its table."
  }
}

run "alarm_disabled" {
  command = apply

  variables {
    namespaces = { sales = {} }

    tables = {
      events = { namespace = "sales", putrows = true, schema = [{ name = "id", type = "long" }] }
      clicks = { namespace = "sales", putrows = true, schema = [{ name = "id", type = "long" }] }
      orders = { namespace = "sales" }
    }

    alarms = {
      create   = true
      disabled = ["clicks_commit_blocked"]
    }
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "events_commit_blocked"
    error_message = "disabled skips one alarm."
  }
}

run "alerts" {
  command = apply

  variables {
    alerts = {
      changes = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }
      commits = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["UpdateTableMetadataLocation"], enabled = false }
    }
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["changes"].name == "shop-dev-lake-s3tables-changes" && aws_cloudwatch_event_rule.alert["changes"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["commits"].state == "DISABLED"
    error_message = "Each alert has its rule, and enabled = false pauses it."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["changes"].event_pattern).detail.resources.ARN == ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake"] && jsondecode(aws_cloudwatch_event_rule.alert["changes"].event_pattern).source == ["aws.s3tables"] && jsondecode(aws_cloudwatch_event_rule.alert["changes"].event_pattern)["detail-type"] == ["AWS API Call via CloudTrail"]
    error_message = "An alert covers this bucket only."
  }

  assert {
    condition     = contains(jsondecode(aws_cloudwatch_event_rule.alert["changes"].event_pattern).detail.eventName, "DeleteTable") && !contains(jsondecode(aws_cloudwatch_event_rule.alert["changes"].event_pattern).detail.eventName, "UpdateTableMetadataLocation") && jsondecode(aws_cloudwatch_event_rule.alert["commits"].event_pattern).detail.eventName == ["UpdateTableMetadataLocation"]
    error_message = "The default events are changes, not commits."
  }

  assert {
    condition     = aws_cloudwatch_event_target.alert["changes"].arn == "arn:aws:sns:eu-west-1:111122223333:alerts" && join(",", keys(output.alert_rule_arns)) == "changes,commits"
    error_message = "The rule sends to the topic."
  }
}

run "null_inputs" {
  command   = apply
  state_key = "nulls"

  variables {
    tags                      = null
    existing_table_bucket     = null
    encryption                = null
    force_destroy             = null
    unreferenced_file_removal = null
    namespaces                = { sales = { name = null } }
    policy_statements         = null
    replication_sources       = null
    replication               = null
    alarms                    = null
    alerts                    = null

    tables = {
      orders = {
        namespace           = "sales"
        name                = null
        schema              = null
        properties          = null
        encryption          = null
        kms_key_arn         = null
        compaction          = null
        snapshot_management = null
        putrows             = null
        replicate_to        = null
        policy_statements   = null
        tags                = null
      }
    }
  }

  assert {
    condition     = aws_s3tables_table.this["orders"].name == "orders" && aws_s3tables_table.this["orders"].maintenance_configuration.iceberg_compaction.settings.target_file_size_mb == 512 && aws_s3tables_table_bucket.this[0].encryption_configuration.sse_algorithm == "aws:kms" && !aws_s3tables_table_bucket.this[0].force_destroy && length(aws_s3tables_table_policy.this) == 0
    error_message = "null is the same as left out."
  }
}

run "limits" {
  command   = apply
  state_key = "limits"

  variables {
    application = "a2345678901234567890123456789"
    name        = "n2345678901234567890123456789"
    namespaces  = { n = { name = "a" } }

    tables = {
      t = {
        namespace           = "n"
        name                = "1"
        compaction          = { target_file_size_mb = 64 }
        snapshot_management = { min_snapshots_to_keep = 1, max_snapshot_age_hours = 1 }
      }
    }
    unreferenced_file_removal = { unreferenced_days = 1, noncurrent_days = 1 }
  }

  assert {
    condition     = length(aws_s3tables_table_bucket.this[0].name) == 63
    error_message = "A name of 63 characters and the lowest values pass."
  }
}

run "china_partition" {
  command   = plan
  state_key = "china"

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-2222-4333-8444-555555555555"

    replication = { destinations = { dr = { table_bucket_arn = "arn:aws-cn:s3tables:cn-northwest-1:111122223333:bucket/lake-dr", all_tables = true } } }
  }

  assert {
    condition     = local.replication_role_statements.DecryptSource.conditions[0].values == ["s3.cn-north-1.amazonaws.com.cn"]
    error_message = "The China partition has its own DNS suffix."
  }
}

run "bad_application" {
  command   = plan
  state_key = "bad"

  variables {
    application = "Shop_1"
  }

  expect_failures = [var.application]
}

run "bad_environment" {
  command   = plan
  state_key = "bad"

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "bad_name_characters" {
  command   = plan
  state_key = "bad"

  variables {
    name = "Lake_"
  }

  expect_failures = [var.name]
}

run "bad_name_too_long" {
  command   = plan
  state_key = "bad"

  variables {
    name = "n234567890123456789012345678901234567890123456789012345"
  }

  expect_failures = [var.name]
}

run "bad_name_reserved_prefix" {
  command   = plan
  state_key = "bad"

  variables {
    application = "aws-shop"
  }

  expect_failures = [var.name]
}

run "bad_name_reserved_suffix" {
  command   = plan
  state_key = "bad"

  variables {
    name = "lake--table-s3"
  }

  expect_failures = [var.name]
}

run "bad_tags_count" {
  command   = plan
  state_key = "bad"

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "bad_tags_characters" {
  command   = plan
  state_key = "bad"

  variables {
    tags = { "a*" = "v" }
  }

  expect_failures = [var.tags]
}

run "bad_tags_aws_prefix" {
  command   = plan
  state_key = "bad"

  variables {
    tags = { "aws:team" = "v" }
  }

  expect_failures = [var.tags]
}

run "bad_existing_arn" {
  command   = plan
  state_key = "bad"

  variables {
    existing_table_bucket = { arn = "arn:aws:s3:::lake" }
  }

  expect_failures = [var.existing_table_bucket]
}

run "bad_encryption" {
  command   = plan
  state_key = "bad"

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "bad_kms_key_id" {
  command   = plan
  state_key = "bad"

  variables {
    kms_key_arn = "11111111-2222-4333-8444-555555555555"
  }

  expect_failures = [var.kms_key_arn]
}

run "bad_kms_missing" {
  command   = plan
  state_key = "bad"

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "bad_force_destroy_existing" {
  command   = plan
  state_key = "bad"

  variables {
    existing_table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake" }
    force_destroy         = true
  }

  expect_failures = [var.force_destroy]
}

run "bad_removal_existing" {
  command   = plan
  state_key = "bad"

  variables {
    existing_table_bucket     = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake" }
    unreferenced_file_removal = {}
  }

  expect_failures = [var.unreferenced_file_removal]
}

run "bad_removal_days" {
  command   = plan
  state_key = "bad"

  variables {
    unreferenced_file_removal = { noncurrent_days = 0 }
  }

  expect_failures = [var.unreferenced_file_removal]
}

run "bad_namespace_key" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { "Sales" = { name = "sales" } }
  }

  expect_failures = [var.namespaces]
}

run "bad_namespace_null" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = null }
  }

  expect_failures = [var.namespaces]
}

run "bad_namespace_name" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales-eu = {} }
  }

  expect_failures = [var.namespaces]
}

run "bad_namespace_reserved" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { aws_sales = {} }
  }

  expect_failures = [var.namespaces]
}

run "bad_namespace_twice" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {}, other = { name = "sales" } }
  }

  expect_failures = [var.namespaces]
}

run "bad_table_key" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { "Orders" = { namespace = "sales", name = "orders" } }
  }

  expect_failures = [var.tables]
}

run "bad_table_null" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = null }
  }

  expect_failures = [var.tables]
}

run "bad_table_name" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders-eu = { namespace = "sales" } }
  }

  expect_failures = [var.tables]
}

run "bad_table_namespace" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "other" } }
  }

  expect_failures = [var.tables]
}

run "bad_table_namespace_existing" {
  command   = plan
  state_key = "bad"

  variables {
    existing_table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake" }
    tables                = { orders = { namespace = "Sales" } }
  }

  expect_failures = [var.tables]
}

run "bad_table_twice" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales" }, other = { namespace = "sales", name = "orders" } }
  }

  expect_failures = [var.tables]
}

run "bad_schema_empty" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", schema = [] } }
  }

  expect_failures = [var.tables]
}

run "bad_schema_capitals" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", schema = [{ name = "Id", type = "long" }] } }
  }

  expect_failures = [var.tables]
}

run "bad_schema_twice" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", schema = [{ name = "id", type = "long" }, { name = "id", type = "int" }] } }
  }

  expect_failures = [var.tables]
}

run "bad_schema_type" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", schema = [{ name = "id", type = "varchar" }] } }
  }

  expect_failures = [var.tables]
}

run "bad_properties_without_schema" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", properties = { a = "b" } } }
  }

  expect_failures = [var.tables]
}

run "bad_properties_snapshot" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", schema = [{ name = "id", type = "long" }], properties = { "history.expire.max-snapshot-age-ms" = "1" } } }
  }

  expect_failures = [var.tables]
}

run "bad_properties_codec" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", schema = [{ name = "id", type = "long" }], properties = { "write.parquet.compression-codec" = "LZ4" } } }
  }

  expect_failures = [var.tables]
}

run "codec_without_compaction" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", schema = [{ name = "id", type = "long" }], properties = { "write.parquet.compression-codec" = "lz4" }, compaction = { enabled = false } } }
  }

  assert {
    condition     = aws_s3tables_table.this["orders"].metadata[0].iceberg[0].properties["write.parquet.compression-codec"] == "lz4"
    error_message = "Without compaction every codec is fine."
  }
}

run "bad_properties_gc" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", schema = [{ name = "id", type = "long" }], properties = { "gc.enabled" = "false" } } }
  }

  expect_failures = [var.tables]
}

run "bad_table_encryption" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", encryption = "off" } }
  }

  expect_failures = [var.tables]
}

run "bad_table_key_id" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", encryption = "customer_key", kms_key_arn = "alias/orders" } }
  }

  expect_failures = [var.tables]
}

run "bad_table_key_missing" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", encryption = "customer_key" } }
  }

  expect_failures = [var.tables]
}

run "bad_table_key_without_encryption" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/66666666-7777-4888-9999-000000000000" } }
  }

  expect_failures = [var.tables]
}

run "bad_compaction_size" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", compaction = { target_file_size_mb = 63 } } }
  }

  expect_failures = [var.tables]
}

run "bad_snapshot_numbers" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", snapshot_management = { max_snapshot_age_hours = 0 } } }
  }

  expect_failures = [var.tables]
}

run "bad_putrows_without_schema" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", putrows = true } }
  }

  expect_failures = [var.tables]
}

run "bad_table_statement_sid" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", policy_statements = { "a-b" = { principals = ["arn:aws:iam::444455556666:root"], actions = ["s3tables:GetTable"] } } } }
  }

  expect_failures = [var.tables]
}

run "bad_table_statement_principal" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", policy_statements = { A = { principals = ["*"], actions = ["s3tables:GetTable"] } } } }
  }

  expect_failures = [var.tables]
}

run "bad_table_statement_action" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", policy_statements = { A = { principals = ["arn:aws:iam::444455556666:root"], actions = ["s3tables:*"] } } } }
  }

  expect_failures = [var.tables]
}

run "bad_table_statement_condition" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", policy_statements = { A = { principals = ["arn:aws:iam::444455556666:root"], actions = ["s3tables:GetTable"], conditions = [{ test = "StringEquals", variable = "a", values = [] }] } } } }
  }

  expect_failures = [var.tables]
}

run "bad_table_tags" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", tags = { "aws:x" = "y" } } }
  }

  expect_failures = [var.tables]
}

run "bad_statement_existing" {
  command   = plan
  state_key = "bad"

  variables {
    existing_table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake" }
    policy_statements     = { A = { principals = ["arn:aws:iam::444455556666:root"], actions = ["s3tables:GetTable"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_sid" {
  command   = plan
  state_key = "bad"

  variables {
    policy_statements = { ReplicationX = { principals = ["arn:aws:iam::444455556666:root"], actions = ["s3tables:GetTable"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_principal" {
  command   = plan
  state_key = "bad"

  variables {
    policy_statements = { A = { principals = [], actions = ["s3tables:GetTable"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_action" {
  command   = plan
  state_key = "bad"

  variables {
    policy_statements = { A = { principals = ["arn:aws:iam::444455556666:root"], actions = ["s3:GetObject"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_condition" {
  command   = plan
  state_key = "bad"

  variables {
    policy_statements = { A = { principals = ["arn:aws:iam::444455556666:root"], actions = ["s3tables:GetTable"], conditions = [{ test = "", variable = "a", values = ["b"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_null" {
  command   = plan
  state_key = "bad"

  variables {
    policy_statements = { A = null }
  }

  expect_failures = [var.policy_statements]
}

run "bad_source_existing" {
  command   = plan
  state_key = "bad"

  variables {
    existing_table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake" }
    replication_sources   = { main = { role_arn = "arn:aws:iam::444455556666:role/source" } }
  }

  expect_failures = [var.replication_sources]
}

run "bad_source_label" {
  command   = plan
  state_key = "bad"

  variables {
    replication_sources = { "a-b" = { role_arn = "arn:aws:iam::444455556666:role/source" } }
  }

  expect_failures = [var.replication_sources]
}

run "bad_source_role" {
  command   = plan
  state_key = "bad"

  variables {
    replication_sources = { main = { role_arn = "arn:aws:iam::444455556666:root" } }
  }

  expect_failures = [var.replication_sources]
}

run "bad_source_null" {
  command   = plan
  state_key = "bad"

  variables {
    replication_sources = { main = null }
  }

  expect_failures = [var.replication_sources]
}

run "bad_replication_empty" {
  command   = plan
  state_key = "bad"

  variables {
    replication = { destinations = {} }
  }

  expect_failures = [var.replication]
}

run "bad_replication_label" {
  command   = plan
  state_key = "bad"

  variables {
    replication = { destinations = { "DR" = { table_bucket_arn = "arn:aws:s3tables:us-west-2:444455556666:bucket/shop-dev-lake-dr", all_tables = true } } }
  }

  expect_failures = [var.replication]
}

run "bad_replication_arn" {
  command   = plan
  state_key = "bad"

  variables {
    replication = { destinations = { dr = { table_bucket_arn = "arn:aws:s3:::dr", all_tables = true } } }
  }

  expect_failures = [var.replication]
}

run "bad_replication_key" {
  command   = plan
  state_key = "bad"

  variables {
    replication = { destinations = { dr = { table_bucket_arn = "arn:aws:s3tables:us-west-2:444455556666:bucket/shop-dev-lake-dr", kms_key_arn = "alias/dr", all_tables = true } } }
  }

  expect_failures = [var.replication]
}

run "bad_replication_all_tables_existing" {
  command   = plan
  state_key = "bad"

  variables {
    existing_table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake" }
    replication           = { destinations = { dr = { table_bucket_arn = "arn:aws:s3tables:us-west-2:444455556666:bucket/shop-dev-lake-dr", all_tables = true } } }
  }

  expect_failures = [var.replication]
}

run "bad_replication_too_many" {
  command   = plan
  state_key = "bad"

  variables {
    replication = { destinations = { for i in range(6) : "d${i}" => { table_bucket_arn = "arn:aws:s3tables:us-west-2:111122223333:bucket/d${i}", all_tables = true } } }
  }

  expect_failures = [var.replication]
}

run "bad_replicate_to_unknown" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces  = { sales = {} }
    tables      = { orders = { namespace = "sales", replicate_to = ["other"] } }
    replication = { destinations = { dr = { table_bucket_arn = "arn:aws:s3tables:us-west-2:444455556666:bucket/shop-dev-lake-dr", all_tables = true } } }
  }

  expect_failures = [var.replication]
}

run "bad_replicate_to_without_replication" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { orders = { namespace = "sales", replicate_to = ["dr"] } }
  }

  expect_failures = [var.replication]
}

run "bad_replication_unused_destination" {
  command   = plan
  state_key = "bad"

  variables {
    replication = { destinations = { dr = { table_bucket_arn = "arn:aws:s3tables:us-west-2:444455556666:bucket/shop-dev-lake-dr" } } }
  }

  expect_failures = [var.replication]
}

run "bad_replication_role" {
  command   = plan
  state_key = "bad"

  variables {
    replication = { destinations = { dr = { table_bucket_arn = "arn:aws:s3tables:us-west-2:444455556666:bucket/shop-dev-lake-dr", all_tables = true } }, role = { arn = "own" } }
  }

  expect_failures = [var.replication]
}

run "bad_replication_role_and_policies" {
  command   = plan
  state_key = "bad"

  variables {
    replication = { destinations = { dr = { table_bucket_arn = "arn:aws:s3tables:us-west-2:444455556666:bucket/shop-dev-lake-dr", all_tables = true } }, role = { arn = "arn:aws:iam::111122223333:role/own" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"] }
  }

  expect_failures = [var.replication]
}

run "bad_alarm_topic" {
  command   = plan
  state_key = "bad"

  variables {
    alarms = { create = true, sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

run "bad_alarm_disabled" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { events = { namespace = "sales", putrows = true, schema = [{ name = "id", type = "long" }] } }
    alarms     = { create = true, disabled = ["other_commit_blocked"] }
  }

  expect_failures = [var.alarms]
}

run "bad_alarm_threshold_key" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { events = { namespace = "sales", putrows = true, schema = [{ name = "id", type = "long" }] } }
    alarms     = { create = true, thresholds = { other = 1 } }
  }

  expect_failures = [var.alarms]
}

run "bad_alarm_threshold_value" {
  command   = plan
  state_key = "bad"

  variables {
    namespaces = { sales = {} }
    tables     = { events = { namespace = "sales", putrows = true, schema = [{ name = "id", type = "long" }] } }
    alarms     = { create = true, thresholds = { events_commit_blocked = 0 } }
  }

  expect_failures = [var.alarms]
}

run "bad_alert_existing" {
  command   = plan
  state_key = "bad"

  variables {
    existing_table_bucket = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake" }
    alerts                = { changes = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "bad_alert_label" {
  command   = plan
  state_key = "bad"

  variables {
    alerts = { "Changes" = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "bad_alert_topic" {
  command   = plan
  state_key = "bad"

  variables {
    alerts = { changes = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "bad_alert_events" {
  command   = plan
  state_key = "bad"

  variables {
    alerts = { changes = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = [] } }
  }

  expect_failures = [var.alerts]
}

run "bad_alert_null" {
  command   = plan
  state_key = "bad"

  variables {
    alerts = { changes = null }
  }

  expect_failures = [var.alerts]
}

run "bad_key_disabled" {
  command   = plan
  state_key = "bad"

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Disabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "bad_key_aws_managed" {
  command   = plan
  state_key = "bad"

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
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

run "bad_key_spec" {
  command   = plan
  state_key = "bad"

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "bad_key_usage" {
  command   = plan
  state_key = "bad"

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "bad_key_account" {
  command   = plan
  state_key = "bad"

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "444455556666"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "bad_key_region" {
  command   = plan
  state_key = "bad"

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "bad_existing_account_namespace" {
  command   = plan
  state_key = "bad"

  variables {
    existing_table_bucket = { arn = "arn:aws:s3tables:eu-west-1:444455556666:bucket/other" }
    namespaces            = { web = {} }
  }

  expect_failures = [aws_s3tables_namespace.this]
}

run "bad_existing_account_table" {
  command   = plan
  state_key = "bad"

  variables {
    existing_table_bucket = { arn = "arn:aws:s3tables:eu-west-1:444455556666:bucket/other" }
    tables                = { visits = { namespace = "sales" } }
  }

  expect_failures = [aws_s3tables_table.this]
}

run "bad_existing_region_namespace" {
  command   = plan
  state_key = "bad"

  variables {
    existing_table_bucket = { arn = "arn:aws:s3tables:us-east-1:111122223333:bucket/other" }
    namespaces            = { web = {} }
  }

  expect_failures = [aws_s3tables_namespace.this]
}

run "bad_existing_region_table" {
  command   = plan
  state_key = "bad"

  variables {
    existing_table_bucket = { arn = "arn:aws:s3tables:us-east-1:111122223333:bucket/other" }
    tables                = { visits = { namespace = "sales" } }
  }

  expect_failures = [aws_s3tables_table.this]
}
