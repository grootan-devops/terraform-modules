mock_provider "aws" {
  mock_resource "aws_s3tables_table" {
    defaults = {
      arn                = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-dev-lake/table/0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7"
      warehouse_location = "s3://0f1e2d3c-4b5a-6978-abcdefghij--table-s3"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:shop-dev-shop-dev-lake-sales-orders-putrows_commit_blocked"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
}

variables {
  application      = "shop"
  environment      = "dev"
  name             = "orders"
  namespace        = "sales"
  table_bucket_arn = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-dev-lake"
  kms_key_arn      = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
}

# ---------------------------------------------------------------------------
# B1 defaults
# ---------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition = alltrue([
      aws_s3tables_table.this.name == "orders",
      aws_s3tables_table.this.namespace == "sales",
      aws_s3tables_table.this.table_bucket_arn == "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-dev-lake",
      aws_s3tables_table.this.format == "ICEBERG",
    ])
    error_message = "The table must use the name and namespace as given, in the given bucket, in ICEBERG format."
  }

  assert {
    condition = aws_s3tables_table.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "orders"
      ManagedBy   = "Terraform"
    })
    error_message = "The table must carry the four governance tags, with Name set to the table name as given."
  }

  assert {
    condition     = local.encryption_configuration == null
    error_message = "By default the module must not set encryption_configuration, so the table inherits the bucket key."
  }

  assert {
    condition = aws_s3tables_table.this.maintenance_configuration == {
      iceberg_compaction = {
        status = "enabled"
        settings = {
          target_file_size_mb = 512
        }
      }
      iceberg_snapshot_management = {
        status = "enabled"
        settings = {
          min_snapshots_to_keep  = 1
          max_snapshot_age_hours = 120
        }
      }
    }
    error_message = "Maintenance must default to compaction 512 MB and snapshot management 1 snapshot, 120 hours."
  }

  assert {
    condition     = length(aws_s3tables_table.this.metadata) == 0 && length(aws_s3tables_table_policy.this) == 0
    error_message = "No schema and no table policy by default."
  }

  assert {
    condition = alltrue([
      output.id == "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-dev-lake/table/0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7",
      output.arn == output.id,
      output.name == "orders",
      output.namespace == "sales",
      output.table_bucket_arn == var.table_bucket_arn,
      output.kms_key_arn == var.kms_key_arn,
      output.alarm_arns == {},
    ])
    error_message = "Baseline outputs must be set; kms_key_arn must be the inherited bucket key; alarms off."
  }
}

# ---------------------------------------------------------------------------
# B2, B3 tags
# ---------------------------------------------------------------------------

run "caller_tags" {
  command = plan

  variables {
    tags = {
      Team = "data"
    }
  }

  assert {
    condition     = aws_s3tables_table.this.tags["Team"] == "data" && length(aws_s3tables_table.this.tags) == 5
    error_message = "Caller tags must be kept next to the governance tags."
  }
}

run "tag_precedence" {
  command = plan

  variables {
    tags = {
      Name        = "caller"
      ManagedBy   = "caller"
      Application = "caller"
      Environment = "caller"
    }
  }

  assert {
    condition = aws_s3tables_table.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "orders"
      ManagedBy   = "Terraform"
    })
    error_message = "Governance tags must win over caller tags."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "key${i}" => "value" }
  }

  expect_failures = [var.tags]
}

# ---------------------------------------------------------------------------
# B4 environment label
# ---------------------------------------------------------------------------

run "environment_qa" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "environment_prod" {
  command = apply

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_s3tables_table.this.name == "orders" && aws_s3tables_table.this.tags["Environment"] == "prod"
    error_message = "prod must change only the labels."
  }

  assert {
    condition = alltrue([
      local.encryption_configuration == null,
      aws_s3tables_table.this.maintenance_configuration == {
        iceberg_compaction = {
          status = "enabled"
          settings = {
            target_file_size_mb = 512
          }
        }
        iceberg_snapshot_management = {
          status = "enabled"
          settings = {
            min_snapshots_to_keep  = 1
            max_snapshot_age_hours = 120
          }
        }
      },
      output.kms_key_arn == run.defaults.kms_key_arn,
      output.alarm_arns == run.defaults.alarm_arns,
    ])
    error_message = "prod must use the same settings as dev."
  }
}

# ---------------------------------------------------------------------------
# Names as given (B5: validated, never truncated)
# ---------------------------------------------------------------------------

run "name_hyphen" {
  command = plan

  variables {
    name = "daily-orders"
  }

  expect_failures = [var.name]
}

run "name_uppercase" {
  command = plan

  variables {
    name = "Orders"
  }

  expect_failures = [var.name]
}

run "name_too_long" {
  command = plan

  variables {
    name = join("", [for i in range(256) : "t"])
  }

  expect_failures = [var.name]
}

run "name_boundary" {
  command = plan

  variables {
    name = join("", [for i in range(255) : "t"])
  }

  assert {
    condition     = length(aws_s3tables_table.this.name) == 255 && aws_s3tables_table.this.tags["Name"] == var.name
    error_message = "A 255-character table name must pass and be the Name tag."
  }
}

run "namespace_hyphen" {
  command = plan

  variables {
    namespace = "web-events"
  }

  expect_failures = [var.namespace]
}

run "namespace_aws_prefix" {
  command = plan

  variables {
    namespace = "aws_logs"
  }

  expect_failures = [var.namespace]
}

run "application_invalid" {
  command = plan

  variables {
    application = "shop_app"
  }

  expect_failures = [var.application]
}

# ---------------------------------------------------------------------------
# Table bucket contract (B7)
# ---------------------------------------------------------------------------

run "table_bucket_arn_general_bucket" {
  command = plan

  variables {
    table_bucket_arn = "arn:aws:s3:::shop-dev-lake"
  }

  expect_failures = [var.table_bucket_arn]
}

run "table_bucket_arn_other_region" {
  command = plan

  variables {
    table_bucket_arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake"
  }

  expect_failures = [data.aws_region.current]
}

run "table_bucket_arn_other_account" {
  command = plan

  variables {
    table_bucket_arn = "arn:aws:s3tables:us-east-1:000000000000:bucket/shop-dev-lake"
  }

  expect_failures = [data.aws_region.current]
}

# ---------------------------------------------------------------------------
# B6 KMS key: inherited bucket key by default, or a per-table key
# ---------------------------------------------------------------------------

run "kms_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-dev-lake"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_id_rejected" {
  command = plan

  variables {
    kms_key_arn = "1234abcd-12ab-34cd-86ef-1234567890ab"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_disabled_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_aws_managed_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_wrong_spec" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_wrong_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_account" {
  command = plan

  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "000000000000"
    }
  }

  variables {
    table_bucket_arn = "arn:aws:s3tables:us-east-1:000000000000:bucket/shop-dev-lake"
  }

  expect_failures = [data.aws_kms_key.this]
}

run "table_key" {
  command = apply

  variables {
    encryption = {
      kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/9999abcd-12ab-34cd-86ef-1234567890ab"
    }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/9999abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  assert {
    condition = aws_s3tables_table.this.encryption_configuration == {
      sse_algorithm = "aws:kms"
      kms_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/9999abcd-12ab-34cd-86ef-1234567890ab"
    }
    error_message = "A per-table key must be set on the table with SSE-KMS."
  }

  assert {
    condition     = data.aws_kms_key.this.key_id == "arn:aws:kms:us-east-1:111122223333:key/9999abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "The inline key check must read the per-table key, not the bucket key."
  }

  assert {
    condition = alltrue([
      output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/9999abcd-12ab-34cd-86ef-1234567890ab",
      jsondecode(output.writer_policy_json).Statement[1].Resource == "arn:aws:kms:us-east-1:111122223333:key/9999abcd-12ab-34cd-86ef-1234567890ab",
    ])
    error_message = "kms_key_arn and the role policies must name the per-table key."
  }
}

run "table_key_alias_rejected" {
  command = plan

  variables {
    encryption = {
      kms_key_arn = "alias/shop-dev-orders"
    }
  }

  expect_failures = [var.encryption]
}

run "table_key_other_region" {
  command = plan

  variables {
    encryption = {
      kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/9999abcd-12ab-34cd-86ef-1234567890ab"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "table_key_disabled" {
  command = plan

  variables {
    encryption = {
      kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/9999abcd-12ab-34cd-86ef-1234567890ab"
    }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/9999abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "PendingDeletion"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# ---------------------------------------------------------------------------
# Maintenance
# ---------------------------------------------------------------------------

run "maintenance_custom" {
  command = plan

  variables {
    maintenance = {
      compaction = {
        target_file_size_mb = 256
      }
      snapshot_management = {
        status                 = "disabled"
        min_snapshots_to_keep  = 10
        max_snapshot_age_hours = 2500
      }
    }
  }

  assert {
    condition = aws_s3tables_table.this.maintenance_configuration == {
      iceberg_compaction = {
        status = "enabled"
        settings = {
          target_file_size_mb = 256
        }
      }
      iceberg_snapshot_management = {
        status = "disabled"
        settings = {
          min_snapshots_to_keep  = 10
          max_snapshot_age_hours = 2500
        }
      }
    }
    error_message = "Maintenance settings must pass through."
  }
}

run "maintenance_target_too_small" {
  command = plan

  variables {
    maintenance = {
      compaction = {
        target_file_size_mb = 63
      }
    }
  }

  expect_failures = [var.maintenance]
}

run "maintenance_target_too_large" {
  command = plan

  variables {
    maintenance = {
      compaction = {
        target_file_size_mb = 513
      }
    }
  }

  expect_failures = [var.maintenance]
}

run "maintenance_min_snapshots_zero" {
  command = plan

  variables {
    maintenance = {
      snapshot_management = {
        min_snapshots_to_keep = 0
      }
    }
  }

  expect_failures = [var.maintenance]
}

run "maintenance_max_age_fraction" {
  command = plan

  variables {
    maintenance = {
      snapshot_management = {
        max_snapshot_age_hours = 0.5
      }
    }
  }

  expect_failures = [var.maintenance]
}

run "maintenance_status_invalid" {
  command = plan

  variables {
    maintenance = {
      compaction = {
        status = "on"
      }
    }
  }

  expect_failures = [var.maintenance]
}

# ---------------------------------------------------------------------------
# Iceberg schema
# ---------------------------------------------------------------------------

run "iceberg_schema" {
  command = plan

  variables {
    iceberg = {
      fields = [
        {
          name     = "order_id"
          type     = "string"
          required = true
        },
        {
          name = "total_amount"
          type = "decimal(10,2)"
        },
      ]
      properties = {
        "write.distribution-mode" = "hash"
      }
    }
  }

  assert {
    condition = alltrue([
      length(aws_s3tables_table.this.metadata) == 1,
      aws_s3tables_table.this.metadata[0].iceberg[0].properties["write.distribution-mode"] == "hash",
      aws_s3tables_table.this.metadata[0].iceberg[0].schema[0].field[0].name == "order_id",
      aws_s3tables_table.this.metadata[0].iceberg[0].schema[0].field[0].required == true,
      aws_s3tables_table.this.metadata[0].iceberg[0].schema[0].field[1].type == "decimal(10,2)",
      aws_s3tables_table.this.metadata[0].iceberg[0].schema[0].field[1].required == false,
    ])
    error_message = "The Iceberg schema and properties must render in order."
  }
}

run "iceberg_properties_without_fields" {
  command = plan

  variables {
    iceberg = {
      properties = {
        "write.distribution-mode" = "hash"
      }
    }
  }

  expect_failures = [var.iceberg]
}

run "iceberg_duplicate_field" {
  command = plan

  variables {
    iceberg = {
      fields = [
        {
          name = "order_id"
          type = "string"
        },
        {
          name = "order_id"
          type = "long"
        },
      ]
    }
  }

  expect_failures = [var.iceberg]
}

run "iceberg_empty_type" {
  command = plan

  variables {
    iceberg = {
      fields = [
        {
          name = "order_id"
          type = " "
        },
      ]
    }
  }

  expect_failures = [var.iceberg]
}

run "iceberg_all_primitive_types" {
  command = plan

  variables {
    iceberg = {
      fields = [
        for index, type in split("|", "boolean|int|long|float|double|decimal(38,0)|decimal(10, 2)|date|time|timestamp|timestamptz|string|uuid|fixed[16]|binary") : {
          name = "c${index}"
          type = type
        }
      ]
    }
  }

  assert {
    condition     = length(aws_s3tables_table.this.metadata[0].iceberg[0].schema[0].field) == 15
    error_message = "Every Iceberg primitive type must be accepted."
  }
}

run "iceberg_unknown_type" {
  command = plan

  variables {
    iceberg = {
      fields = [
        {
          name = "order_id"
          type = "varchar"
        },
      ]
    }
  }

  expect_failures = [var.iceberg]
}

run "iceberg_fixed_parentheses" {
  command = plan

  variables {
    iceberg = {
      fields = [
        {
          name = "hash"
          type = "fixed(16)"
        },
      ]
    }
  }

  expect_failures = [var.iceberg]
}

run "iceberg_uppercase_type" {
  command = plan

  variables {
    iceberg = {
      fields = [
        {
          name = "order_id"
          type = "STRING"
        },
      ]
    }
  }

  expect_failures = [var.iceberg]
}

# ---------------------------------------------------------------------------
# Table policy and B7 integration contracts
# ---------------------------------------------------------------------------

run "table_policy" {
  command = apply

  variables {
    table_policy = {
      create = true
      readers = {
        analyst = "arn:aws:iam::111122223333:role/shop-dev-analyst"
      }
      writers = {
        etl = "arn:aws:iam::111122223333:role/shop-dev-etl"
      }
      statements = {
        Steward = {
          actions = ["s3tables:DeleteTable", "s3tables:GetTableMetadataLocation"]
          principals = [
            {
              type        = "AWS"
              identifiers = ["arn:aws:iam::111122223333:role/shop-dev-steward"]
            },
          ]
        }
      }
    }
  }

  assert {
    condition = alltrue([
      aws_s3tables_table_policy.this["this"].name == "orders",
      aws_s3tables_table_policy.this["this"].namespace == "sales",
      aws_s3tables_table_policy.this["this"].table_bucket_arn == var.table_bucket_arn,
    ])
    error_message = "The table policy must attach to this table."
  }

  assert {
    condition     = local.table_policy_plan_size == length(aws_s3tables_table_policy.this["this"].resource_policy)
    error_message = "The plan-time policy size must equal the length of the policy rendered with the real table ARN."
  }

  assert {
    condition = jsondecode(aws_s3tables_table_policy.this["this"].resource_policy) == {
      Version = "2012-10-17"
      Statement = [
        {
          Sid    = "Readers"
          Effect = "Allow"
          Principal = {
            AWS = ["arn:aws:iam::111122223333:role/shop-dev-analyst"]
          }
          Action   = ["s3tables:GetTableData", "s3tables:GetTableMetadataLocation"]
          Resource = output.arn
        },
        {
          Sid    = "Writers"
          Effect = "Allow"
          Principal = {
            AWS = ["arn:aws:iam::111122223333:role/shop-dev-etl"]
          }
          Action   = ["s3tables:GetTableData", "s3tables:GetTableMetadataLocation", "s3tables:PutTableData", "s3tables:UpdateTableMetadataLocation"]
          Resource = output.arn
        },
        {
          Sid    = "Steward"
          Effect = "Allow"
          Principal = {
            AWS = ["arn:aws:iam::111122223333:role/shop-dev-steward"]
          }
          Action   = ["s3tables:DeleteTable", "s3tables:GetTableMetadataLocation"]
          Resource = output.arn
        },
      ]
    }
    error_message = "The table policy must hold exactly the Readers, Writers and caller statements on the table ARN."
  }

  assert {
    condition = alltrue(flatten([
      for document in [aws_s3tables_table_policy.this["this"].resource_policy, output.reader_policy_json, output.writer_policy_json] : [
        for statement in jsondecode(document).Statement : [
          !contains(flatten([statement.Action]), "*"),
          !contains(flatten([statement.Action]), "s3tables:*"),
          !contains(flatten([statement.Resource]), "*"),
          !contains(flatten([for principal in values(try(statement.Principal, {})) : principal]), "*"),
        ]
      ]
    ]))
    error_message = "Generated policies must hold no * action, resource or principal."
  }

  assert {
    condition = jsondecode(output.reader_policy_json).Statement == [
      {
        Sid      = "ReadTable"
        Effect   = "Allow"
        Action   = ["s3tables:GetTableData", "s3tables:GetTableMetadataLocation"]
        Resource = output.arn
      },
      {
        Sid      = "UseTableKey"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource = var.kms_key_arn
      },
    ]
    error_message = "reader_policy_json must grant the read actions on the table and the key actions only."
  }
}

run "table_policy_switch_off_with_writers" {
  command = plan

  variables {
    table_policy = {
      writers = {
        etl = "arn:aws:iam::111122223333:role/shop-dev-etl"
      }
    }
  }

  expect_failures = [var.table_policy]
}

run "table_policy_switch_on_empty" {
  command = plan

  variables {
    table_policy = {
      create = true
    }
  }

  expect_failures = [var.table_policy]
}

run "table_policy_reader_not_role" {
  command = plan

  variables {
    table_policy = {
      create = true
      readers = {
        topic = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
      }
    }
  }

  expect_failures = [var.table_policy]
}

run "table_policy_star_principal" {
  command = plan

  variables {
    table_policy = {
      create = true
      statements = {
        Public = {
          actions = ["s3tables:GetTableData"]
          principals = [
            {
              type        = "AWS"
              identifiers = ["*"]
            },
          ]
        }
      }
    }
  }

  expect_failures = [var.table_policy]
}

run "table_policy_star_action" {
  command = plan

  variables {
    table_policy = {
      create = true
      statements = {
        All = {
          actions = ["*"]
          principals = [
            {
              type        = "AWS"
              identifiers = ["arn:aws:iam::111122223333:role/shop-dev-admin"]
            },
          ]
        }
      }
    }
  }

  expect_failures = [var.table_policy]
}

run "table_policy_reserved_key" {
  command = plan

  variables {
    table_policy = {
      create = true
      statements = {
        Writers = {
          actions = ["s3tables:PutTableData"]
          principals = [
            {
              type        = "AWS"
              identifiers = ["arn:aws:iam::111122223333:role/shop-dev-admin"]
            },
          ]
        }
      }
    }
  }

  expect_failures = [var.table_policy]
}

run "table_policy_bad_principal_type" {
  command = plan

  variables {
    table_policy = {
      create = true
      statements = {
        Fed = {
          actions = ["s3tables:GetTableData"]
          principals = [
            {
              type        = "Federated"
              identifiers = ["cognito-identity.amazonaws.com"]
            },
          ]
        }
      }
    }
  }

  expect_failures = [var.table_policy]
}

run "table_policy_too_large" {
  command = plan

  variables {
    table_policy = {
      create = true
      writers = {
        for i in range(300) : "w${i}" => "arn:aws:iam::111122223333:role/shop-dev-writer-with-a-long-name-${i}"
      }
    }
  }

  # command = plan: the size check fails during plan, before the table exists.
  expect_failures = [aws_s3tables_table_policy.this]
}

# ---------------------------------------------------------------------------
# B8 alarms
# ---------------------------------------------------------------------------

run "alarms_on" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
    }
  }

  assert {
    condition     = keys(output.alarm_arns) == ["putrows_commit_blocked"]
    error_message = "create = true must yield exactly putrows_commit_blocked."
  }

  assert {
    condition = alltrue([
      local.alarms.putrows_commit_blocked.metric_queries.blocked.expression == "SELECT MAX(\"PutRowsCommitBlocked\") FROM \"AWS/S3/Tables\" WHERE \"TableBucketName\" = 'shop-dev-lake' AND \"Namespace\" = 'sales' AND \"TableName\" = 'orders'",
      local.alarms.putrows_commit_blocked.metric_queries.blocked.period == 300,
      local.alarms.putrows_commit_blocked.threshold == 1,
      local.alarms.putrows_commit_blocked.comparison_operator == "GreaterThanOrEqualToThreshold",
      local.alarms.putrows_commit_blocked.treat_missing_data == "notBreaching",
    ])
    error_message = "putrows_commit_blocked must query PutRowsCommitBlocked for this table with the documented settings."
  }

  assert {
    condition     = module.alarms.alarm_names["putrows_commit_blocked"] == "shop-dev-shop-dev-lake-sales-orders-putrows_commit_blocked"
    error_message = "The alarm name must include the table bucket, namespace and table so it is unique across buckets."
  }
}

run "alarms_disabled_key" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
      disabled      = ["putrows_commit_blocked"]
    }
  }

  assert {
    condition     = local.alarms == {}
    error_message = "disabled must skip the key."
  }
}

run "alarms_unknown_threshold_key" {
  command = plan

  variables {
    alarms = {
      create = true
      thresholds = {
        table_size = 1
      }
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled_key" {
  command = plan

  variables {
    alarms = {
      create   = true
      disabled = ["table_size"]
    }
  }

  expect_failures = [var.alarms]
}

run "alarm_warning" {
  command = plan

  variables {
    alarms = {
      create = true
    }
  }

  expect_failures = [check.alarm_notifications]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "aws:cloudformation:stack-name" = "shop" }
  }

  expect_failures = [var.tags]
}

run "table_policy_bad_effect" {
  command = plan

  variables {
    table_policy = {
      create = true
      statements = {
        Deny = {
          effect  = "Maybe"
          actions = ["s3tables:GetTableData"]
          principals = [
            {
              type        = "AWS"
              identifiers = ["arn:aws:iam::111122223333:role/shop-dev-analyst"]
            },
          ]
        }
      }
    }
  }

  expect_failures = [var.table_policy]
}

run "table_policy_repeated_condition_pair" {
  command = plan

  variables {
    table_policy = {
      create = true
      statements = {
        Scoped = {
          actions = ["s3tables:GetTableData"]
          principals = [
            {
              type        = "AWS"
              identifiers = ["arn:aws:iam::111122223333:role/shop-dev-analyst"]
            },
          ]
          conditions = [
            { test = "StringEquals", variable = "aws:PrincipalTag/team", values = ["sales"] },
            { test = "StringEquals", variable = "aws:PrincipalTag/team", values = ["ops"] },
          ]
        }
      }
    }
  }

  expect_failures = [var.table_policy]
}

run "alarms_bad_sns_topic_arn" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "shop-dev-alerts"
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_non_positive_threshold" {
  command = plan

  variables {
    alarms = {
      create     = true
      thresholds = { putrows_commit_blocked = 0 }
    }
  }

  expect_failures = [var.alarms]
}
