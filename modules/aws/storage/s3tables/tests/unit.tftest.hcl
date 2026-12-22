mock_provider "aws" {
  mock_resource "aws_s3tables_table_bucket" {
    defaults = {
      arn              = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-dev-lake"
      owner_account_id = "111122223333"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:shop-dev-lake-putrows_commit_blocked"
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
  application = "shop"
  environment = "dev"
  name        = "lake"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
}

# ---------------------------------------------------------------------------
# B1 defaults
# ---------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_s3tables_table_bucket.this.name == "shop-dev-lake"
    error_message = "The table bucket name must be <application>-<environment>-<name>."
  }

  assert {
    condition = aws_s3tables_table_bucket.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-lake"
      ManagedBy   = "Terraform"
    })
    error_message = "The table bucket must carry exactly the four governance tags."
  }

  assert {
    condition = aws_s3tables_table_bucket.this.encryption_configuration == {
      sse_algorithm = "aws:kms"
      kms_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    }
    error_message = "The table bucket must use SSE-KMS with the caller's key."
  }

  assert {
    condition = aws_s3tables_table_bucket.this.maintenance_configuration == {
      iceberg_unreferenced_file_removal = {
        status = "enabled"
        settings = {
          unreferenced_days = 3
          non_current_days  = 10
        }
      }
    }
    error_message = "Unreferenced file removal must default to enabled, 3 and 10 days."
  }

  assert {
    condition     = aws_s3tables_table_bucket.this.force_destroy == false
    error_message = "force_destroy must default to false."
  }

  assert {
    condition     = length(aws_s3tables_table_bucket_policy.this) == 0 && length(aws_s3tables_namespace.this) == 0
    error_message = "No bucket policy and no namespace by default."
  }

  assert {
    condition     = output.alarm_arns == {}
    error_message = "Alarms must be off by default."
  }

  assert {
    condition = alltrue([
      output.id == "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-dev-lake",
      output.arn == output.id,
      output.name == "shop-dev-lake",
      output.kms_key_arn == var.kms_key_arn,
      output.namespaces == {},
      output.owner_account_id == "111122223333",
    ])
    error_message = "Baseline outputs must be set; kms_key_arn must equal the input."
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
    condition     = aws_s3tables_table_bucket.this.tags["Team"] == "data" && length(aws_s3tables_table_bucket.this.tags) == 5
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
    condition = aws_s3tables_table_bucket.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-lake"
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

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = {
      "AWS:team" = "data"
    }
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
    condition     = aws_s3tables_table_bucket.this.name == "shop-prod-lake" && aws_s3tables_table_bucket.this.tags["Environment"] == "prod"
    error_message = "prod must change only the labels."
  }

  assert {
    condition = alltrue([
      aws_s3tables_table_bucket.this.force_destroy == false,
      aws_s3tables_table_bucket.this.encryption_configuration == {
        sse_algorithm = "aws:kms"
        kms_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      },
      aws_s3tables_table_bucket.this.maintenance_configuration == {
        iceberg_unreferenced_file_removal = {
          status = "enabled"
          settings = {
            unreferenced_days = 3
            non_current_days  = 10
          }
        }
      },
      length(aws_s3tables_table_bucket_policy.this) == 0,
      output.alarm_arns == run.defaults.alarm_arns,
      output.kms_key_arn == run.defaults.kms_key_arn,
    ])
    error_message = "prod must use the same settings as dev."
  }
}

# ---------------------------------------------------------------------------
# Identity inputs, B5 long names and V1 reserved names (validated, not truncated)
# ---------------------------------------------------------------------------

run "application_uppercase" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "name_underscore" {
  command = plan

  variables {
    name = "data_lake"
  }

  expect_failures = [var.name]
}

run "long_name_fails" {
  command = plan

  variables {
    name = join("", [for i in range(55) : "a"])
  }

  expect_failures = [var.name]
}

run "long_name_boundary" {
  command = plan

  variables {
    name = join("", [for i in range(54) : "a"])
  }

  assert {
    condition     = length(aws_s3tables_table_bucket.this.name) == 63
    error_message = "A 63-character rendered name must pass."
  }
}

run "reserved_prefix_aws" {
  command = plan

  variables {
    application = "awsdata"
  }

  expect_failures = [var.name]
}

run "reserved_prefix_xn" {
  command = plan

  variables {
    application = "xn--shop"
  }

  expect_failures = [var.name]
}

run "reserved_prefix_sthree" {
  command = plan

  variables {
    application = "sthree-shop"
  }

  expect_failures = [var.name]
}

run "reserved_prefix_demo" {
  command = plan

  variables {
    application = "amzn-s3-demo-shop"
  }

  expect_failures = [var.name]
}

run "reserved_suffix_table" {
  command = plan

  variables {
    name = "lake--table-s3"
  }

  expect_failures = [var.name]
}

run "reserved_suffix_alias" {
  command = plan

  variables {
    name = "lake-s3alias"
  }

  expect_failures = [var.name]
}

run "reserved_suffix_x" {
  command = plan

  variables {
    name = "lake--x-s3"
  }

  expect_failures = [var.name]
}

# ---------------------------------------------------------------------------
# B6 KMS key (standard 03 section 3.3). A null kms_key_arn is rejected by
# nullable = false before validation runs, so expect_failures cannot catch it.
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

run "kms_aws_managed_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/aws/s3"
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
      key_usage      = "GENERATE_VERIFY_MAC"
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

  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  }

  expect_failures = [data.aws_kms_key.this]
}

# ---------------------------------------------------------------------------
# V4 table bucket maintenance and force_destroy
# ---------------------------------------------------------------------------

run "maintenance_custom" {
  command = plan

  variables {
    table_bucket = {
      force_destroy = true
      maintenance = {
        unreferenced_file_removal = {
          status            = "disabled"
          unreferenced_days = 7
          non_current_days  = 30
        }
      }
    }
  }

  assert {
    condition = aws_s3tables_table_bucket.this.maintenance_configuration == {
      iceberg_unreferenced_file_removal = {
        status = "disabled"
        settings = {
          unreferenced_days = 7
          non_current_days  = 30
        }
      }
    } && aws_s3tables_table_bucket.this.force_destroy == true
    error_message = "Maintenance and force_destroy must pass through."
  }
}

run "maintenance_status_invalid" {
  command = plan

  variables {
    table_bucket = {
      maintenance = {
        unreferenced_file_removal = {
          status = "Enabled"
        }
      }
    }
  }

  expect_failures = [var.table_bucket]
}

run "maintenance_unreferenced_days_zero" {
  command = plan

  variables {
    table_bucket = {
      maintenance = {
        unreferenced_file_removal = {
          unreferenced_days = 0
        }
      }
    }
  }

  expect_failures = [var.table_bucket]
}

run "maintenance_non_current_days_fraction" {
  command = plan

  variables {
    table_bucket = {
      maintenance = {
        unreferenced_file_removal = {
          non_current_days = 1.5
        }
      }
    }
  }

  expect_failures = [var.table_bucket]
}

# ---------------------------------------------------------------------------
# V2 namespaces (used as given)
# ---------------------------------------------------------------------------

run "namespaces_created" {
  command = apply

  variables {
    namespaces = ["sales", "web_events"]
  }

  assert {
    condition     = toset(keys(aws_s3tables_namespace.this)) == toset(["sales", "web_events"]) && aws_s3tables_namespace.this["web_events"].namespace == "web_events"
    error_message = "Each namespace must be created with its name as given."
  }

  assert {
    condition     = aws_s3tables_namespace.this["sales"].table_bucket_arn == aws_s3tables_table_bucket.this.arn
    error_message = "Namespaces must be created in this table bucket."
  }

  assert {
    condition = output.namespaces == {
      sales      = "sales"
      web_events = "web_events"
    }
    error_message = "The namespaces output must map each name to the created namespace."
  }
}

run "namespace_hyphen" {
  command = plan

  variables {
    namespaces = ["web-events"]
  }

  expect_failures = [var.namespaces]
}

run "namespace_uppercase" {
  command = plan

  variables {
    namespaces = ["Sales"]
  }

  expect_failures = [var.namespaces]
}

run "namespace_trailing_underscore" {
  command = plan

  variables {
    namespaces = ["sales_"]
  }

  expect_failures = [var.namespaces]
}

run "namespace_aws_prefix" {
  command = plan

  variables {
    namespaces = ["aws_logs"]
  }

  expect_failures = [var.namespaces]
}

run "namespace_too_long" {
  command = plan

  variables {
    namespaces = [join("", [for i in range(256) : "n"])]
  }

  expect_failures = [var.namespaces]
}

run "namespace_boundary" {
  command = plan

  variables {
    namespaces = [join("", [for i in range(255) : "n"])]
  }

  assert {
    condition     = length(aws_s3tables_namespace.this) == 1
    error_message = "A 255-character namespace must pass."
  }
}

# ---------------------------------------------------------------------------
# Bucket policy (V5 to V8) and B7 integration contracts
# ---------------------------------------------------------------------------

run "bucket_policy" {
  command = apply

  variables {
    bucket_policy = {
      create = true
      readers = {
        analyst = "arn:aws:iam::111122223333:role/shop-dev-analyst"
      }
      writers = {
        etl = "arn:aws:iam::111122223333:role/shop-dev-etl"
      }
      statements = {
        Steward = {
          actions = ["s3tables:PutTableBucketMaintenanceConfiguration"]
          principals = [
            {
              type        = "AWS"
              identifiers = ["arn:aws:iam::111122223333:role/shop-dev-steward"]
            },
          ]
          resources = ["bucket"]
        }
        HrRead = {
          actions = ["s3tables:GetTableData", "s3tables:GetTableMetadataLocation"]
          principals = [
            {
              type        = "AWS"
              identifiers = ["arn:aws:iam::111122223333:role/shop-dev-hr"]
            },
          ]
          conditions = [
            {
              test     = "StringLike"
              variable = "s3tables:namespace"
              values   = ["hr"]
            },
          ]
        }
      }
    }
  }

  assert {
    condition     = aws_s3tables_table_bucket_policy.this["this"].table_bucket_arn == aws_s3tables_table_bucket.this.arn
    error_message = "The policy must attach to this table bucket."
  }

  assert {
    condition     = jsondecode(aws_s3tables_table_bucket_policy.this["this"].resource_policy).Version == "2012-10-17"
    error_message = "The policy must set Version 2012-10-17."
  }

  assert {
    condition = jsondecode(aws_s3tables_table_bucket_policy.this["this"].resource_policy).Statement[0] == {
      Sid    = "Readers"
      Effect = "Allow"
      Principal = {
        AWS = ["arn:aws:iam::111122223333:role/shop-dev-analyst"]
      }
      Action   = ["s3tables:GetTableData", "s3tables:GetTableMetadataLocation"]
      Resource = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-dev-lake/table/*"
    }
    error_message = "The Readers statement must grant the two read actions on every table."
  }

  assert {
    condition = jsondecode(aws_s3tables_table_bucket_policy.this["this"].resource_policy).Statement[1] == {
      Sid    = "Writers"
      Effect = "Allow"
      Principal = {
        AWS = ["arn:aws:iam::111122223333:role/shop-dev-etl"]
      }
      Action   = ["s3tables:GetTableData", "s3tables:GetTableMetadataLocation", "s3tables:PutTableData", "s3tables:UpdateTableMetadataLocation"]
      Resource = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-dev-lake/table/*"
    }
    error_message = "The Writers statement must grant the four write actions on every table."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_s3tables_table_bucket_policy.this["this"].resource_policy).Statement :
      statement.Resource == ["arn:aws:s3tables:us-east-1:111122223333:bucket/shop-dev-lake"] if statement.Sid == "Steward"
    ])
    error_message = "resources = [bucket] must render the bucket ARN."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_s3tables_table_bucket_policy.this["this"].resource_policy).Statement :
      statement.Condition == { StringLike = { "s3tables:namespace" = ["hr"] } } && statement.Resource == ["arn:aws:s3tables:us-east-1:111122223333:bucket/shop-dev-lake/table/*"] if statement.Sid == "HrRead"
    ])
    error_message = "Conditions and the default tables resource must render."
  }

  assert {
    condition = alltrue(flatten([
      for document in [aws_s3tables_table_bucket_policy.this["this"].resource_policy, output.reader_policy_json, output.writer_policy_json] : [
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
        Sid      = "ReadTables"
        Effect   = "Allow"
        Action   = ["s3tables:GetTableData", "s3tables:GetTableMetadataLocation"]
        Resource = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-dev-lake/table/*"
      },
      {
        Sid      = "UseTableKey"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      },
    ]
    error_message = "reader_policy_json must grant the read actions and the key actions only."
  }
}

run "bucket_policy_switch_off_with_readers" {
  command = plan

  variables {
    bucket_policy = {
      readers = {
        analyst = "arn:aws:iam::111122223333:role/shop-dev-analyst"
      }
    }
  }

  expect_failures = [var.bucket_policy]
}

run "bucket_policy_switch_on_empty" {
  command = plan

  variables {
    bucket_policy = {
      create = true
    }
  }

  expect_failures = [var.bucket_policy]
}

run "bucket_policy_reader_not_role" {
  command = plan

  variables {
    bucket_policy = {
      create = true
      readers = {
        jane = "arn:aws:iam::111122223333:user/jane"
      }
    }
  }

  expect_failures = [var.bucket_policy]
}

run "bucket_policy_writer_wrong_service" {
  command = plan

  variables {
    bucket_policy = {
      create = true
      writers = {
        fn = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-etl"
      }
    }
  }

  expect_failures = [var.bucket_policy]
}

run "bucket_policy_star_principal" {
  command = plan

  variables {
    bucket_policy = {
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

  expect_failures = [var.bucket_policy]
}

run "bucket_policy_star_action" {
  command = plan

  variables {
    bucket_policy = {
      create = true
      statements = {
        All = {
          actions = ["s3tables:*"]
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

  expect_failures = [var.bucket_policy]
}

run "bucket_policy_non_s3tables_action" {
  command = plan

  variables {
    bucket_policy = {
      create = true
      statements = {
        Objects = {
          actions = ["s3:GetObject"]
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

  expect_failures = [var.bucket_policy]
}

run "bucket_policy_bad_resource" {
  command = plan

  variables {
    bucket_policy = {
      create = true
      statements = {
        Ns = {
          actions = ["s3tables:GetNamespace"]
          principals = [
            {
              type        = "AWS"
              identifiers = ["arn:aws:iam::111122223333:role/shop-dev-admin"]
            },
          ]
          resources = ["namespace"]
        }
      }
    }
  }

  expect_failures = [var.bucket_policy]
}

run "bucket_policy_reserved_key" {
  command = plan

  variables {
    bucket_policy = {
      create = true
      statements = {
        Readers = {
          actions = ["s3tables:GetTableData"]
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

  expect_failures = [var.bucket_policy]
}

run "bucket_policy_key_not_sid" {
  command = plan

  variables {
    bucket_policy = {
      create = true
      statements = {
        "read-hr" = {
          actions = ["s3tables:GetTableData"]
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

  expect_failures = [var.bucket_policy]
}

run "bucket_policy_bad_effect" {
  command = plan

  variables {
    bucket_policy = {
      create = true
      statements = {
        Maybe = {
          effect  = "allow"
          actions = ["s3tables:GetTableData"]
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

  expect_failures = [var.bucket_policy]
}

run "bucket_policy_repeated_condition" {
  command = plan

  variables {
    bucket_policy = {
      create = true
      statements = {
        Twice = {
          actions = ["s3tables:GetTableData"]
          principals = [
            {
              type        = "AWS"
              identifiers = ["arn:aws:iam::111122223333:role/shop-dev-admin"]
            },
          ]
          conditions = [
            {
              test     = "StringLike"
              variable = "s3tables:namespace"
              values   = ["hr"]
            },
            {
              test     = "StringLike"
              variable = "s3tables:namespace"
              values   = ["finance"]
            },
          ]
        }
      }
    }
  }

  expect_failures = [var.bucket_policy]
}

run "bucket_policy_too_large" {
  command   = apply
  state_key = "bucket_policy_too_large"

  variables {
    bucket_policy = {
      create = true
      readers = {
        for i in range(300) : "r${i}" => "arn:aws:iam::111122223333:role/shop-dev-reader-with-a-long-name-${i}"
      }
    }
  }

  expect_failures = [aws_s3tables_table_bucket_policy.this]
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
      local.alarms.putrows_commit_blocked.metric_queries.blocked.expression == "SELECT MAX(\"PutRowsCommitBlocked\") FROM \"AWS/S3/Tables\" WHERE \"TableBucketName\" = 'shop-dev-lake'",
      local.alarms.putrows_commit_blocked.metric_queries.blocked.period == 300,
      local.alarms.putrows_commit_blocked.metric_queries.blocked.return_data == true,
      local.alarms.putrows_commit_blocked.comparison_operator == "GreaterThanOrEqualToThreshold",
      local.alarms.putrows_commit_blocked.threshold == 1,
      local.alarms.putrows_commit_blocked.evaluation_periods == 1,
      local.alarms.putrows_commit_blocked.treat_missing_data == "notBreaching",
    ])
    error_message = "putrows_commit_blocked must query PutRowsCommitBlocked for this bucket with the documented settings."
  }
}

run "alarms_threshold_override" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
      thresholds = {
        putrows_commit_blocked = 2
      }
    }
  }

  assert {
    condition     = local.alarms.putrows_commit_blocked.threshold == 2
    error_message = "thresholds must override the default by key."
  }
}

run "alarms_disabled_key" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
      disabled      = ["putrows_commit_blocked"]
    }
  }

  assert {
    condition     = output.alarm_arns == {}
    error_message = "disabled must skip the key."
  }
}

run "alarms_unknown_disabled_key" {
  command = plan

  variables {
    alarms = {
      create   = true
      disabled = ["bucket_size"]
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_threshold_key" {
  command = plan

  variables {
    alarms = {
      create = true
      thresholds = {
        bucket_size = 1
      }
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_not_positive" {
  command = plan

  variables {
    alarms = {
      create = true
      thresholds = {
        putrows_commit_blocked = 0
      }
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_topic_wrong_type" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-alerts"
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
