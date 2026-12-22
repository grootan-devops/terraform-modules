mock_provider "aws" {
  mock_resource "aws_iam_role" {
    defaults = {
      arn       = "arn:aws:iam::111122223333:role/shop-prod-lake-replication"
      unique_id = "AROAEXAMPLEUNIQUEID01"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:shop-prod-lake-replication_failed"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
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
  application             = "shop"
  environment             = "prod"
  name                    = "lake"
  kms_key_arn             = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  source_table_bucket_arn = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake"
  destinations = {
    dr = {
      table_bucket_arn = "arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr"
      kms_key_arn      = "arn:aws:kms:us-west-2:111122223333:key/2222abcd-12ab-34cd-86ef-1234567890ab"
    }
  }
  bucket_replication = {
    create       = true
    destinations = ["dr"]
  }
}

# ---------------------------------------------------------------------------
# B1 defaults: bucket replication to one destination
# ---------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition = alltrue([
      aws_s3tables_table_bucket_replication.this["this"].table_bucket_arn == "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake",
      aws_s3tables_table_bucket_replication.this["this"].role == module.role.arn,
      length(aws_s3tables_table_bucket_replication.this["this"].rule) == 1,
      [for destination in aws_s3tables_table_bucket_replication.this["this"].rule[0].destination : destination.destination_table_bucket_arn] == ["arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr"],
      length(aws_s3tables_table_replication.this) == 0,
    ])
    error_message = "One bucket replication rule to the dr destination must be written with the module's role."
  }

  assert {
    condition     = module.role.name == "shop-prod-lake-replication" && output.name == module.role.name && output.role_arn == module.role.arn
    error_message = "The role must be named <application>-<environment>-<name>-replication and exported."
  }

  assert {
    condition = alltrue([
      output.id == var.source_table_bucket_arn,
      output.arn == var.source_table_bucket_arn,
      output.kms_key_arn == var.kms_key_arn,
      output.destination_table_bucket_arns == { dr = "arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr" },
      output.alarm_arns == {},
    ])
    error_message = "Baseline outputs must be set; kms_key_arn must equal the input; alarms off."
  }

  assert {
    condition = jsondecode(local.replication_policy) == {
      Version = "2012-10-17"
      Statement = [
        {
          Sid      = "ReadSourceTables"
          Effect   = "Allow"
          Action   = ["s3tables:GetTable", "s3tables:GetTableData", "s3tables:GetTableMaintenanceConfiguration", "s3tables:GetTableMetadataLocation"]
          Resource = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/table/*"
        },
        {
          Sid      = "ListSourceTables"
          Effect   = "Allow"
          Action   = ["s3tables:ListTables"]
          Resource = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake"
        },
        {
          Sid      = "CreateReplicaTables"
          Effect   = "Allow"
          Action   = ["s3tables:CreateNamespace", "s3tables:CreateTable"]
          Resource = ["arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr"]
        },
        {
          Sid      = "WriteReplicaTables"
          Effect   = "Allow"
          Action   = ["s3tables:GetTableData", "s3tables:PutTableData", "s3tables:PutTableMaintenanceConfiguration", "s3tables:UpdateTableMetadataLocation"]
          Resource = ["arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr/table/*"]
        },
        {
          Sid      = "UseSourceKeys"
          Effect   = "Allow"
          Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
          Resource = ["arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"]
          Condition = {
            StringLike = {
              "kms:ViaService" = "s3.us-east-1.amazonaws.com"
            }
            ArnLike = {
              "kms:EncryptionContext:aws:s3:arn" = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/table/*"
            }
          }
        },
        {
          Sid      = "UseDestinationKeydr"
          Effect   = "Allow"
          Action   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]
          Resource = "arn:aws:kms:us-west-2:111122223333:key/2222abcd-12ab-34cd-86ef-1234567890ab"
          Condition = {
            StringLike = {
              "kms:ViaService" = "s3.us-west-2.amazonaws.com"
            }
            ArnLike = {
              "kms:EncryptionContext:aws:s3:arn" = "arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr/table/*"
            }
          }
        },
      ]
    }
    error_message = "The replication role policy must match the AWS replication guide, scoped to the source and destination buckets and keys."
  }

  assert {
    condition = alltrue(flatten([
      for statement in jsondecode(local.replication_policy).Statement : [
        !contains(flatten([statement.Action]), "*"),
        !contains(flatten([statement.Action]), "s3tables:*"),
        !contains(flatten([statement.Action]), "kms:*"),
        !contains(flatten([statement.Resource]), "*"),
      ]
    ]))
    error_message = "The replication role policy must hold no * action or resource."
  }
}

# ---------------------------------------------------------------------------
# B2, B3 tags (the role and alarm children add the mandatory tags; B3 is their test)
# ---------------------------------------------------------------------------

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
      "aws:team" = "data"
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

run "environment_dev" {
  command = apply

  variables {
    environment = "dev"
  }

  assert {
    condition     = module.role.name == "shop-dev-lake-replication"
    error_message = "dev must change only the labels."
  }

  assert {
    condition = alltrue([
      length(jsondecode(local.replication_policy).Statement) == 6,
      output.kms_key_arn == run.defaults.kms_key_arn,
      output.destination_table_bucket_arns == run.defaults.destination_table_bucket_arns,
      output.alarm_arns == run.defaults.alarm_arns,
      [for destination in aws_s3tables_table_bucket_replication.this["this"].rule[0].destination : destination.destination_table_bucket_arn] == ["arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr"],
    ])
    error_message = "dev must use the same policy as prod."
  }
}

# ---------------------------------------------------------------------------
# Identity inputs and B5 long names (the role module truncates with a hash)
# ---------------------------------------------------------------------------

run "name_invalid" {
  command = plan

  variables {
    name = "Lake"
  }

  expect_failures = [var.name]
}

run "long_name_truncated" {
  command = plan

  variables {
    name = join("", [for i in range(60) : "l"])
  }

  assert {
    condition     = length(module.role.name) == 64
    error_message = "A long role name must be truncated to 64 characters with a hash by the role module."
  }
}

# ---------------------------------------------------------------------------
# B6 KMS key (source bucket key)
# ---------------------------------------------------------------------------

run "kms_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-prod-lake"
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
      key_spec       = "ECC_NIST_P256"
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
      key_usage      = "KEY_AGREEMENT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "000000000000"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  }

  expect_failures = [data.aws_kms_key.this]
}

# ---------------------------------------------------------------------------
# Source and destination contracts (B7)
# ---------------------------------------------------------------------------

run "source_general_bucket" {
  command = plan

  variables {
    source_table_bucket_arn = "arn:aws:s3:::shop-prod-lake"
  }

  expect_failures = [var.source_table_bucket_arn]
}

run "source_other_region" {
  command = plan

  variables {
    source_table_bucket_arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-prod-lake"
  }

  expect_failures = [data.aws_region.current]
}

run "destinations_empty" {
  command = plan

  variables {
    destinations = {}
    bucket_replication = {
      create = false
    }
    table_replications = {
      orders = {
        table_arn    = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/table/0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7"
        destinations = ["dr"]
      }
    }
  }

  expect_failures = [var.destinations]
}

run "destination_wrong_type" {
  command = plan

  variables {
    destinations = {
      dr = {
        table_bucket_arn = "arn:aws:s3:::shop-prod-lake-dr"
        kms_key_arn      = "arn:aws:kms:us-west-2:111122223333:key/2222abcd-12ab-34cd-86ef-1234567890ab"
      }
    }
  }

  expect_failures = [var.destinations]
}

run "destination_key_alias" {
  command = plan

  variables {
    destinations = {
      dr = {
        table_bucket_arn = "arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr"
        kms_key_arn      = "arn:aws:kms:us-west-2:111122223333:alias/shop-prod-lake-dr"
      }
    }
  }

  expect_failures = [var.destinations]
}

run "destination_key_other_region" {
  command = plan

  variables {
    destinations = {
      dr = {
        table_bucket_arn = "arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr"
        kms_key_arn      = "arn:aws:kms:us-east-1:111122223333:key/2222abcd-12ab-34cd-86ef-1234567890ab"
      }
    }
  }

  expect_failures = [var.destinations]
}

run "destination_is_source" {
  command = plan

  variables {
    destinations = {
      dr = {
        table_bucket_arn = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake"
        kms_key_arn      = "arn:aws:kms:us-east-1:111122223333:key/2222abcd-12ab-34cd-86ef-1234567890ab"
      }
    }
  }

  expect_failures = [var.destinations]
}

run "destination_repeated" {
  command = plan

  variables {
    destinations = {
      dr = {
        table_bucket_arn = "arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr"
        kms_key_arn      = "arn:aws:kms:us-west-2:111122223333:key/2222abcd-12ab-34cd-86ef-1234567890ab"
      }
      dr2 = {
        table_bucket_arn = "arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr"
        kms_key_arn      = "arn:aws:kms:us-west-2:111122223333:key/2222abcd-12ab-34cd-86ef-1234567890ab"
      }
    }
    bucket_replication = {
      create       = true
      destinations = ["dr", "dr2"]
    }
  }

  expect_failures = [var.destinations]
}

run "destination_key_not_sid" {
  command = plan

  variables {
    destinations = {
      dr_west = {
        table_bucket_arn = "arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr"
        kms_key_arn      = "arn:aws:kms:us-west-2:111122223333:key/2222abcd-12ab-34cd-86ef-1234567890ab"
      }
    }
    bucket_replication = {
      create       = true
      destinations = ["dr_west"]
    }
  }

  expect_failures = [var.destinations]
}

run "destination_unused" {
  command = plan

  variables {
    destinations = {
      dr = {
        table_bucket_arn = "arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr"
        kms_key_arn      = "arn:aws:kms:us-west-2:111122223333:key/2222abcd-12ab-34cd-86ef-1234567890ab"
      }
      eu = {
        table_bucket_arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-prod-lake-eu"
        kms_key_arn      = "arn:aws:kms:eu-west-1:111122223333:key/3333abcd-12ab-34cd-86ef-1234567890ab"
      }
    }
  }

  expect_failures = [var.table_replications]
}

# ---------------------------------------------------------------------------
# Bucket and table replication rules
# ---------------------------------------------------------------------------

run "bucket_replication_switch_off_with_destinations" {
  command = plan

  variables {
    bucket_replication = {
      destinations = ["dr"]
    }
  }

  expect_failures = [var.bucket_replication]
}

run "bucket_replication_unknown_destination" {
  command = plan

  variables {
    bucket_replication = {
      create       = true
      destinations = ["dr", "apac"]
    }
  }

  expect_failures = [var.bucket_replication]
}

run "bucket_replication_too_many_destinations" {
  command = plan

  variables {
    destinations = {
      for i in range(6) : "d${i}" => {
        table_bucket_arn = "arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-d${i}"
        kms_key_arn      = "arn:aws:kms:us-west-2:111122223333:key/2222abcd-12ab-34cd-86ef-12345678900${i}"
      }
    }
    bucket_replication = {
      create       = true
      destinations = [for i in range(6) : "d${i}"]
    }
  }

  expect_failures = [var.bucket_replication]
}

run "nothing_to_replicate" {
  command = plan

  variables {
    bucket_replication = {
      create = false
    }
  }

  expect_failures = [var.table_replications]
}

run "table_replication" {
  command = apply

  variables {
    destinations = {
      dr = {
        table_bucket_arn = "arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr"
        kms_key_arn      = "arn:aws:kms:us-west-2:111122223333:key/2222abcd-12ab-34cd-86ef-1234567890ab"
      }
      partner = {
        table_bucket_arn = "arn:aws:s3tables:us-east-1:000000000000:bucket/partner-lake"
        kms_key_arn      = "arn:aws:kms:us-east-1:000000000000:key/4444abcd-12ab-34cd-86ef-1234567890ab"
      }
    }
    table_replications = {
      orders = {
        table_arn    = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/table/0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7"
        destinations = ["dr", "partner"]
      }
    }
    role = {
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-boundary"
      source_kms_key_arns      = ["arn:aws:kms:us-east-1:111122223333:key/5555abcd-12ab-34cd-86ef-1234567890ab"]
    }
  }

  assert {
    condition = alltrue([
      aws_s3tables_table_replication.this["orders"].table_arn == "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/table/0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7",
      aws_s3tables_table_replication.this["orders"].role == module.role.arn,
      toset([for destination in aws_s3tables_table_replication.this["orders"].rule[0].destination : destination.destination_table_bucket_arn]) == toset([
        "arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr",
        "arn:aws:s3tables:us-east-1:000000000000:bucket/partner-lake",
      ]),
      [for destination in aws_s3tables_table_bucket_replication.this["this"].rule[0].destination : destination.destination_table_bucket_arn] == ["arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr"],
    ])
    error_message = "The table rule must write both destinations; the bucket rule stays on dr."
  }

  assert {
    condition = alltrue([
      [for statement in jsondecode(local.replication_policy).Statement : statement.Resource if statement.Sid == "UseSourceKeys"][0] == [
        "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab",
        "arn:aws:kms:us-east-1:111122223333:key/5555abcd-12ab-34cd-86ef-1234567890ab",
      ],
      [for statement in jsondecode(local.replication_policy).Statement : statement.Resource if statement.Sid == "UseDestinationKeypartner"][0] == "arn:aws:kms:us-east-1:000000000000:key/4444abcd-12ab-34cd-86ef-1234567890ab",
      [for statement in jsondecode(local.replication_policy).Statement : statement.Resource if statement.Sid == "CreateReplicaTables"][0] == [
        "arn:aws:s3tables:us-east-1:000000000000:bucket/partner-lake",
        "arn:aws:s3tables:us-west-2:111122223333:bucket/shop-prod-lake-dr",
      ],
    ])
    error_message = "The role policy must cover the extra source key and every destination bucket and key."
  }
}

run "table_not_in_source_bucket" {
  command = plan

  variables {
    table_replications = {
      orders = {
        table_arn    = "arn:aws:s3tables:us-east-1:111122223333:bucket/other-lake/table/0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7"
        destinations = ["dr"]
      }
    }
  }

  expect_failures = [var.table_replications]
}

run "table_arn_is_bucket" {
  command = plan

  variables {
    table_replications = {
      orders = {
        table_arn    = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake"
        destinations = ["dr"]
      }
    }
  }

  expect_failures = [var.table_replications]
}

run "table_replication_repeated_table" {
  command = plan

  variables {
    table_replications = {
      orders = {
        table_arn    = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/table/0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7"
        destinations = ["dr"]
      }
      orders_again = {
        table_arn    = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/table/0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7"
        destinations = ["dr"]
      }
    }
  }

  expect_failures = [var.table_replications]
}

run "table_replication_no_destinations" {
  command = plan

  variables {
    table_replications = {
      orders = {
        table_arn    = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/table/0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7"
        destinations = []
      }
    }
  }

  expect_failures = [var.table_replications]
}

run "table_replication_unknown_destination" {
  command = plan

  variables {
    table_replications = {
      orders = {
        table_arn    = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/table/0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7"
        destinations = ["eu"]
      }
    }
  }

  expect_failures = [var.table_replications]
}

run "table_replication_key_invalid" {
  command = plan

  variables {
    table_replications = {
      Orders = {
        table_arn    = "arn:aws:s3tables:us-east-1:111122223333:bucket/shop-prod-lake/table/0f1e2d3c-4b5a-6978-8091-a2b3c4d5e6f7"
        destinations = ["dr"]
      }
    }
  }

  expect_failures = [var.table_replications]
}

# ---------------------------------------------------------------------------
# B9 role
# ---------------------------------------------------------------------------

run "role_boundary_invalid" {
  command = plan

  variables {
    role = {
      permissions_boundary_arn = "arn:aws:iam::111122223333:role/not-a-policy"
    }
  }

  expect_failures = [var.role]
}

run "role_source_key_other_region" {
  command = plan

  variables {
    role = {
      source_kms_key_arns = ["arn:aws:kms:us-west-2:111122223333:key/5555abcd-12ab-34cd-86ef-1234567890ab"]
    }
  }

  expect_failures = [var.role]
}

run "role_source_key_alias" {
  command = plan

  variables {
    role = {
      source_kms_key_arns = ["alias/shop-prod-orders"]
    }
  }

  expect_failures = [var.role]
}

# ---------------------------------------------------------------------------
# B8 alarms
# ---------------------------------------------------------------------------

run "alarms_on" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
    }
  }

  assert {
    condition     = keys(output.alarm_arns) == ["replication_failed"]
    error_message = "create = true must yield exactly replication_failed."
  }

  assert {
    condition = alltrue([
      local.alarms.replication_failed.metric_queries.failed.expression == "SELECT MAX(\"TableReplicationFailed\") FROM \"AWS/S3/Tables\" WHERE \"SourceRegion\" = 'us-east-1' AND \"TableBucketName\" = 'shop-prod-lake'",
      local.alarms.replication_failed.metric_queries.failed.period == 300,
      local.alarms.replication_failed.threshold == 1,
      local.alarms.replication_failed.comparison_operator == "GreaterThanOrEqualToThreshold",
      local.alarms.replication_failed.treat_missing_data == "missing",
    ])
    error_message = "replication_failed must query TableReplicationFailed for the source bucket with the documented settings."
  }

  assert {
    condition     = module.alarms.alarm_names["replication_failed"] == "shop-prod-lake-replication_failed"
    error_message = "The alarm must be named <application>-<environment>-<name>-replication_failed."
  }
}

run "alarms_disabled_key" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
      disabled      = ["replication_failed"]
    }
  }

  assert {
    condition     = local.alarms == {}
    error_message = "disabled must skip the key."
  }
}

run "alarms_unknown_disabled_key" {
  command = plan

  variables {
    alarms = {
      create   = true
      disabled = ["replication_latency"]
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
        replication_latency = 900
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
        replication_failed = -1
      }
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
