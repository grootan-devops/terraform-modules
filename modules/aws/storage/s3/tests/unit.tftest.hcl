mock_provider "aws" {
  mock_resource "aws_s3_bucket" {
    defaults = {
      id                          = "shop-dev-assets-553c8dad"
      arn                         = "arn:aws:s3:::shop-dev-assets-553c8dad"
      bucket_regional_domain_name = "shop-dev-assets-553c8dad.s3.us-east-1.amazonaws.com"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/shop-dev-assets-replication"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:shop-dev-assets"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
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
  name        = "assets"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
}

# ---------------------------------------------------------------------------
# B1 defaults
# ---------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_s3_bucket.this.bucket == "shop-dev-assets-553c8dad"
    error_message = "The bucket name must be <application>-<environment>-<name>-<first 8 hex of md5(account-region)>."
  }

  assert {
    condition     = aws_s3_bucket.this.bucket_namespace == "global"
    error_message = "The bucket must be created in the global namespace."
  }

  assert {
    condition     = aws_s3_bucket.this.force_destroy == false
    error_message = "force_destroy must default to false."
  }

  assert {
    condition = aws_s3_bucket.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-assets"
      ManagedBy   = "Terraform"
    })
    error_message = "The bucket must carry exactly the four governance tags; Name is the rendered name."
  }

  assert {
    condition     = aws_s3_bucket_ownership_controls.this.rule[0].object_ownership == "BucketOwnerEnforced"
    error_message = "ACLs must be disabled (BucketOwnerEnforced)."
  }

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.this.block_public_acls,
      aws_s3_bucket_public_access_block.this.block_public_policy,
      aws_s3_bucket_public_access_block.this.ignore_public_acls,
      aws_s3_bucket_public_access_block.this.restrict_public_buckets,
    ])
    error_message = "All four public access block flags must default to true."
  }

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Enabled"
    error_message = "Versioning must default to Enabled."
  }

  assert {
    condition = alltrue([
      one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "aws:kms",
      one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].kms_master_key_id == var.kms_key_arn,
      one(aws_s3_bucket_server_side_encryption_configuration.this.rule).bucket_key_enabled == true,
      one(aws_s3_bucket_server_side_encryption_configuration.this.rule).blocked_encryption_types == tolist(["SSE-C"]),
    ])
    error_message = "Default encryption must be SSE-KMS with the caller's key, a bucket key, and SSE-C blocked."
  }

  assert {
    condition     = jsondecode(aws_s3_bucket_policy.this.policy).Version == "2012-10-17"
    error_message = "The bucket policy must set Version 2012-10-17."
  }

  assert {
    condition = [for statement in jsondecode(aws_s3_bucket_policy.this.policy).Statement : statement.Sid] == [
      "DenyInsecureTransport",
      "DenyOutdatedTls",
      "DenyUnexpectedEncryptionAlgorithm",
      "DenyUnexpectedKmsKey",
    ]
    error_message = "With no caller statements the policy must hold exactly the four generated denies."
  }

  assert {
    condition = jsondecode(aws_s3_bucket_policy.this.policy).Statement[0] == {
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource = [
        "arn:aws:s3:::shop-dev-assets-553c8dad",
        "arn:aws:s3:::shop-dev-assets-553c8dad/*",
      ]
      Condition = {
        Bool = {
          "aws:SecureTransport" = "false"
        }
      }
    }
    error_message = "The TLS-only deny must be present and exact."
  }

  assert {
    condition = jsondecode(aws_s3_bucket_policy.this.policy).Statement[1].Condition == {
      NumericLessThan = {
        "s3:TlsVersion" = "1.2"
      }
    }
    error_message = "The outdated-TLS deny must deny TLS versions below 1.2."
  }

  assert {
    condition = jsondecode(aws_s3_bucket_policy.this.policy).Statement[2] == {
      Sid       = "DenyUnexpectedEncryptionAlgorithm"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:PutObject"
      Resource  = "arn:aws:s3:::shop-dev-assets-553c8dad/*"
      Condition = {
        StringNotEquals = {
          "s3:x-amz-server-side-encryption" = "aws:kms"
        }
        Null = {
          "s3:x-amz-server-side-encryption" = "false"
        }
      }
    }
    error_message = "The algorithm deny must deny a PutObject that names another algorithm, and only when the header is present."
  }

  assert {
    condition = jsondecode(aws_s3_bucket_policy.this.policy).Statement[3] == {
      Sid       = "DenyUnexpectedKmsKey"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:PutObject"
      Resource  = "arn:aws:s3:::shop-dev-assets-553c8dad/*"
      Condition = {
        StringNotEquals = {
          "s3:x-amz-server-side-encryption-aws-kms-key-id" = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
        }
        Null = {
          "s3:x-amz-server-side-encryption-aws-kms-key-id" = "false"
        }
      }
    }
    error_message = "The key deny must deny a PutObject that names another key, and only when the header is present."
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this) == 1 && length(aws_s3_bucket_lifecycle_configuration.this["this"].rule) == 1
    error_message = "Lifecycle must be on by default with only the built-in rule."
  }

  assert {
    condition = alltrue([
      aws_s3_bucket_lifecycle_configuration.this["this"].rule[0].id == "abort-incomplete-multipart-uploads",
      aws_s3_bucket_lifecycle_configuration.this["this"].rule[0].status == "Enabled",
      aws_s3_bucket_lifecycle_configuration.this["this"].rule[0].abort_incomplete_multipart_upload[0].days_after_initiation == 7,
      length(aws_s3_bucket_lifecycle_configuration.this["this"].rule[0].expiration) == 0,
      length(aws_s3_bucket_lifecycle_configuration.this["this"].rule[0].noncurrent_version_expiration) == 0,
    ])
    error_message = "The built-in rule must abort incomplete multipart uploads after 7 days and expire nothing."
  }

  assert {
    condition = alltrue([
      length(aws_s3_bucket_logging.this) == 0,
      length(aws_s3_bucket_replication_configuration.this) == 0,
      length(aws_s3_bucket_notification.this) == 0,
      length(aws_lambda_permission.this) == 0,
      length(aws_s3_bucket_metric.this) == 0,
      length(module.replication_role) == 0,
    ])
    error_message = "Logging, replication, notifications, request metrics and the role must be off by default."
  }

  assert {
    condition     = output.alarm_arns == {}
    error_message = "Alarms must be off by default."
  }

  assert {
    condition     = output.role_arn == null
    error_message = "role_arn must be null without replication."
  }

  assert {
    condition = alltrue([
      output.id == "shop-dev-assets-553c8dad",
      output.name == "shop-dev-assets-553c8dad",
      output.arn == "arn:aws:s3:::shop-dev-assets-553c8dad",
      output.bucket_regional_domain_name == "shop-dev-assets-553c8dad.s3.us-east-1.amazonaws.com",
      output.kms_key_arn == var.kms_key_arn,
    ])
    error_message = "Baseline outputs must come from the bucket and the key."
  }
}

# ---------------------------------------------------------------------------
# B2, B3 tags
# ---------------------------------------------------------------------------

run "caller_tags" {
  command = plan

  variables {
    tags = {
      Team = "media"
    }
  }

  assert {
    condition     = aws_s3_bucket.this.tags["Team"] == "media" && length(aws_s3_bucket.this.tags) == 5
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
    condition = aws_s3_bucket.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-assets"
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

# Keys starting with aws: are reserved by AWS in any casing.
run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:Team" = "orders" }
  }

  expect_failures = [var.tags]
}

# The tags also tag the replication role, so with replication on they must be valid IAM tags.
run "tags_iam_characters_with_replication" {
  command = plan

  variables {
    tags = { "Team#1" = "orders" }
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
        }
      }
    }
  }

  expect_failures = [var.tags]
}

run "tags_iam_characters_boundary" {
  command = plan

  variables {
    tags = { "cost:centre/team_a=b+c@d-e.f" = "Orders team 1" }
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
        }
      }
    }
  }

  assert {
    condition     = length(module.replication_role) == 1 && aws_s3_bucket.this.tags["cost:centre/team_a=b+c@d-e.f"] == "Orders team 1"
    error_message = "Every IAM tag character (letters, digits, spaces and _ . : / = + @ -) must pass with replication on."
  }
}

# IAM tag keys are not case-sensitive, so with replication on two keys that differ only by case
# fail on S3's tags, not inside module.replication_role.
run "tags_case_duplicate_with_replication" {
  command = plan

  variables {
    tags = { team = "orders", Team = "payments" }
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
        }
      }
    }
  }

  expect_failures = [var.tags]
}

# A case variant of a governance key (name for Name) would clash with the role's Name tag in IAM.
run "tags_governance_case_variant_with_replication" {
  command = plan

  variables {
    tags = { name = "orders" }
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
        }
      }
    }
  }

  expect_failures = [var.tags]
}

# S3 tag keys are case-sensitive: without replication the same keys plan.
run "tags_case_variants_without_replication" {
  command = plan

  variables {
    tags = { team = "orders", Team = "payments", name = "orders" }
  }

  assert {
    condition     = length(module.replication_role) == 0 && aws_s3_bucket.this.tags["team"] == "orders" && aws_s3_bucket.this.tags["Team"] == "payments" && aws_s3_bucket.this.tags["name"] == "orders"
    error_message = "Keys that differ only by case must pass on the bucket when replication is off."
  }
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
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition = alltrue([
      aws_s3_bucket.this.bucket == "shop-prod-assets-553c8dad",
      aws_s3_bucket.this.force_destroy == false,
      aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Enabled",
      one(aws_s3_bucket_server_side_encryption_configuration.this.rule).bucket_key_enabled == true,
      aws_s3_bucket_public_access_block.this.block_public_policy == true,
      length(aws_s3_bucket_lifecycle_configuration.this) == 1,
      length(aws_s3_bucket_logging.this) == 0,
      length(local.alarms) == 0,
    ])
    error_message = "prod must plan the same settings as dev apart from labels."
  }
}

# ---------------------------------------------------------------------------
# B5 names
# ---------------------------------------------------------------------------

run "application_invalid_characters" {
  command = plan

  variables {
    application = "Shop.Web"
  }

  expect_failures = [var.application]
}

run "application_reserved_prefix" {
  command = plan

  variables {
    application = "xn--shop"
  }

  expect_failures = [var.application]
}

run "name_invalid_characters" {
  command = plan

  variables {
    name = "assets_"
  }

  expect_failures = [var.name]
}

run "long_name_fails" {
  command = plan

  variables {
    # shop-dev- (9) + 46 = 55 characters, one over the 54 limit.
    name = join("", [for i in range(46) : "a"])
  }

  expect_failures = [var.name]
}

run "long_name_boundary" {
  command = plan

  variables {
    name = join("", [for i in range(45) : "a"])
  }

  assert {
    condition     = length(aws_s3_bucket.this.bucket) == 63
    error_message = "A 54-character rendered name plus - and the 8-character hash (63) must pass."
  }
}

run "name_override" {
  command = plan

  variables {
    name = join("", [for i in range(60) : "a"])
    bucket = {
      name_override = "shop-legacy-assets"
    }
  }

  assert {
    condition     = aws_s3_bucket.this.bucket == "shop-legacy-assets" && aws_s3_bucket.this.tags["Name"] == "shop-dev-${join("", [for i in range(60) : "a"])}"
    error_message = "name_override must set the exact bucket name, skip the length rule and leave the Name tag rendered."
  }
}

run "name_override_invalid" {
  command = plan

  variables {
    bucket = {
      name_override = "Shop.Assets"
    }
  }

  expect_failures = [var.bucket]
}

run "name_override_reserved_suffix" {
  command = plan

  variables {
    bucket = {
      name_override = "shop-assets-s3alias"
    }
  }

  expect_failures = [var.bucket]
}

# ---------------------------------------------------------------------------
# B6 KMS key (standard 03 section 3.3). A null kms_key_arn is rejected by
# nullable = false before validation runs, so expect_failures cannot catch it.
# ---------------------------------------------------------------------------

run "kms_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-dev-assets"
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

run "kms_pending_deletion_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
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

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_key_id_form" {
  command = apply

  variables {
    kms_key_arn = "1234abcd-12ab-34cd-86ef-1234567890ab"
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].kms_master_key_id == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "A key ID must be resolved to the key ARN in the default encryption."
  }

  assert {
    condition     = jsondecode(aws_s3_bucket_policy.this.policy).Statement[3].Condition.StringNotEquals["s3:x-amz-server-side-encryption-aws-kms-key-id"] == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "The key deny must name the key ARN, not the key ID."
  }

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "kms_key_arn output must be the key ARN read back from the key."
  }
}

# ---------------------------------------------------------------------------
# Encryption, versioning and public access
# ---------------------------------------------------------------------------

run "encryption_dsse" {
  command = plan

  variables {
    encryption = {
      sse_algorithm      = "aws:kms:dsse"
      bucket_key_enabled = false
    }
  }

  assert {
    condition = alltrue([
      one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "aws:kms:dsse",
      one(aws_s3_bucket_server_side_encryption_configuration.this.rule).bucket_key_enabled == false,
      jsondecode(aws_s3_bucket_policy.this.policy).Statement[2].Condition.StringNotEquals["s3:x-amz-server-side-encryption"] == "aws:kms:dsse",
    ])
    error_message = "DSSE-KMS must reach the default encryption and the algorithm deny."
  }
}

run "encryption_sse_s3_rejected" {
  command = plan

  variables {
    encryption = {
      sse_algorithm = "AES256"
    }
  }

  expect_failures = [var.encryption]
}

run "encryption_dsse_with_bucket_key_rejected" {
  command = plan

  variables {
    encryption = {
      sse_algorithm = "aws:kms:dsse"
    }
  }

  expect_failures = [var.encryption]
}

run "versioning_invalid" {
  command = plan

  variables {
    versioning = {
      status = "Disabled"
    }
  }

  expect_failures = [var.versioning]
}

run "public_access_opt_out" {
  command = plan

  variables {
    public_access_block = {
      block_public_policy = false
    }
  }

  assert {
    condition     = aws_s3_bucket_public_access_block.this.block_public_policy == false && aws_s3_bucket_public_access_block.this.block_public_acls == true
    error_message = "A single public access flag must be settable without changing the others."
  }
}

run "force_destroy_and_suspended" {
  command = plan

  variables {
    bucket = {
      force_destroy = true
    }
    versioning = {
      status = "Suspended"
    }
  }

  assert {
    condition     = aws_s3_bucket.this.force_destroy == true && aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Suspended"
    error_message = "force_destroy and a suspended versioning status must pass through."
  }
}

# ---------------------------------------------------------------------------
# Bucket policy statements
# ---------------------------------------------------------------------------

run "policy_statements" {
  command = plan

  variables {
    policy_statements = {
      AllowReader = {
        actions = ["s3:GetObject", "s3:ListBucket"]
        resource_suffixes = [
          "",
          "/reports/*",
        ]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-reader"]
          },
        ]
        conditions = [
          {
            test     = "StringEquals"
            variable = "aws:PrincipalAccount"
            values   = ["111122223333"]
          },
        ]
      }
      DenyOutsideOrg = {
        effect  = "Deny"
        actions = ["s3:GetObject"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["*"]
          },
        ]
        conditions = [
          {
            test     = "StringNotEquals"
            variable = "aws:PrincipalOrgID"
            values   = ["o-exampleorgid"]
          },
        ]
      }
    }
  }

  assert {
    condition = jsondecode(aws_s3_bucket_policy.this.policy).Statement[4] == {
      Sid    = "AllowReader"
      Effect = "Allow"
      Principal = {
        AWS = ["arn:aws:iam::111122223333:role/shop-dev-reader"]
      }
      Action = ["s3:GetObject", "s3:ListBucket"]
      Resource = [
        "arn:aws:s3:::shop-dev-assets-553c8dad",
        "arn:aws:s3:::shop-dev-assets-553c8dad/reports/*",
      ]
      Condition = {
        StringEquals = {
          "aws:PrincipalAccount" = ["111122223333"]
        }
      }
    }
    error_message = "A caller statement must render with its Sid, principals, resource suffixes and conditions."
  }

  assert {
    condition     = jsondecode(aws_s3_bucket_policy.this.policy).Statement[5].Resource == ["arn:aws:s3:::shop-dev-assets-553c8dad/*"] && jsondecode(aws_s3_bucket_policy.this.policy).Statement[5].Effect == "Deny"
    error_message = "resource_suffixes must default to every object, and a * principal is allowed on Deny."
  }
}

run "policy_has_no_wildcard_actions" {
  command = plan

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_s3_bucket_policy.this.policy).Statement :
      statement.Effect == "Deny" || (statement.Action != "*" && statement.Action != "s3:*")
    ])
    error_message = "Only Deny statements may use s3:* (the README-named TLS denies)."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(local.replication_policy).Statement :
      !contains(flatten([statement.Action]), "*") && !contains(flatten([statement.Resource]), "*")
    ])
    error_message = "The replication policy must have no * action or resource."
  }
}

run "policy_reserved_sid" {
  command = plan

  variables {
    policy_statements = {
      DenyInsecureTransport = {
        actions = ["s3:GetObject"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:root"]
          },
        ]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "policy_invalid_sid" {
  command = plan

  variables {
    policy_statements = {
      "allow-reader" = {
        actions = ["s3:GetObject"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:root"]
          },
        ]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "policy_invalid_effect" {
  command = plan

  variables {
    policy_statements = {
      AllowReader = {
        effect  = "Permit"
        actions = ["s3:GetObject"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:root"]
          },
        ]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "policy_wildcard_action" {
  command = plan

  variables {
    policy_statements = {
      AllowAll = {
        actions = ["s3:*"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:root"]
          },
        ]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "policy_invalid_resource_suffix" {
  command = plan

  variables {
    policy_statements = {
      AllowReader = {
        actions           = ["s3:GetObject"]
        resource_suffixes = ["reports/*"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:root"]
          },
        ]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "policy_invalid_principal_type" {
  command = plan

  variables {
    policy_statements = {
      AllowReader = {
        actions = ["s3:GetObject"]
        principals = [
          {
            type        = "User"
            identifiers = ["arn:aws:iam::111122223333:root"]
          },
        ]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "policy_public_allow" {
  command = plan

  variables {
    policy_statements = {
      AllowPublic = {
        actions = ["s3:GetObject"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["*"]
          },
        ]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "policy_duplicate_condition" {
  command = plan

  variables {
    policy_statements = {
      AllowReader = {
        actions = ["s3:GetObject"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:root"]
          },
        ]
        conditions = [
          {
            test     = "StringEquals"
            variable = "aws:PrincipalAccount"
            values   = ["111122223333"]
          },
          {
            test     = "StringEquals"
            variable = "aws:PrincipalAccount"
            values   = ["000000000000"]
          },
        ]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "policy_size_limit" {
  command = plan

  variables {
    policy_statements = {
      for i in range(60) : "AllowReader${i}" => {
        actions = ["s3:GetObject"]
        principals = [
          {
            type        = "AWS"
            identifiers = [for j in range(5) : "arn:aws:iam::111122223333:role/shop-dev-reader-with-a-long-role-name-${i}-${j}"]
          },
        ]
      }
    }
  }

  expect_failures = [aws_s3_bucket_policy.this]
}

# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

run "lifecycle_rules" {
  command = plan

  variables {
    lifecycle_configuration = {
      abort_incomplete_multipart_upload_days = 3
      rules = {
        logs = {
          filter = {
            prefix = "logs/"
          }
          expiration = {
            days = 90
          }
          transitions = [
            {
              days          = 30
              storage_class = "STANDARD_IA"
            },
          ]
          noncurrent_version_expiration = {
            noncurrent_days           = 30
            newer_noncurrent_versions = 3
          }
        }
        tagged = {
          filter = {
            tags = {
              Retention = "short"
            }
          }
          expiration = {
            days = 7
          }
        }
        mixed = {
          filter = {
            prefix = "tmp/"
            tags = {
              Retention = "short"
            }
            object_size_greater_than = 1024
          }
          transitions = [
            {
              date          = "2027-01-01T00:00:00Z"
              storage_class = "GLACIER"
            },
          ]
        }
        sized = {
          filter = {
            object_size_less_than = 131072
          }
          noncurrent_version_transitions = [
            {
              noncurrent_days = 30
              storage_class   = "GLACIER_IR"
            },
          ]
        }
        markers = {
          expiration = {
            expired_object_delete_marker = true
          }
        }
      }
    }
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this["this"].rule) == 6
    error_message = "The built-in rule and the five caller rules must be present."
  }

  assert {
    condition     = [for rule in aws_s3_bucket_lifecycle_configuration.this["this"].rule : rule.abort_incomplete_multipart_upload[0].days_after_initiation if rule.id == "abort-incomplete-multipart-uploads"] == [3]
    error_message = "abort_incomplete_multipart_upload_days must reach the built-in rule."
  }

  assert {
    condition     = [for rule in aws_s3_bucket_lifecycle_configuration.this["this"].rule : rule.filter[0].prefix if rule.id == "logs"] == ["logs/"]
    error_message = "A prefix-only filter must set filter.prefix."
  }

  assert {
    condition     = [for rule in aws_s3_bucket_lifecycle_configuration.this["this"].rule : rule.filter[0].tag[0].key if rule.id == "tagged"] == ["Retention"]
    error_message = "A single-tag filter must use filter.tag."
  }

  assert {
    condition = [for rule in aws_s3_bucket_lifecycle_configuration.this["this"].rule : {
      prefix = rule.filter[0].and[0].prefix
      size   = rule.filter[0].and[0].object_size_greater_than
      tags   = rule.filter[0].and[0].tags
      } if rule.id == "mixed"] == [{
      prefix = "tmp/"
      size   = 1024
      tags = tomap({
        Retention = "short"
      })
    }]
    error_message = "A filter with several predicates must use filter.and."
  }

  assert {
    condition     = [for rule in aws_s3_bucket_lifecycle_configuration.this["this"].rule : rule.filter[0].object_size_less_than if rule.id == "sized"] == [131072]
    error_message = "A size-only filter must set the size directly on the filter."
  }

  assert {
    condition     = [for rule in aws_s3_bucket_lifecycle_configuration.this["this"].rule : rule.expiration[0].expired_object_delete_marker if rule.id == "markers"] == [true]
    error_message = "expired_object_delete_marker must reach the rule."
  }
}

run "lifecycle_off" {
  command = plan

  variables {
    lifecycle_configuration = {
      create = false
    }
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this) == 0
    error_message = "create = false must remove the lifecycle configuration."
  }
}

run "lifecycle_abort_days_invalid" {
  command = plan

  variables {
    lifecycle_configuration = {
      abort_incomplete_multipart_upload_days = 1.5
    }
  }

  expect_failures = [var.lifecycle_configuration]
}

run "lifecycle_create_without_rules" {
  command = plan

  variables {
    lifecycle_configuration = {
      abort_incomplete_multipart_upload_days = 0
    }
  }

  expect_failures = [var.lifecycle_configuration]
}

run "lifecycle_rules_without_create" {
  command = plan

  variables {
    lifecycle_configuration = {
      create = false
      rules = {
        logs = {
          expiration = {
            days = 30
          }
        }
      }
    }
  }

  expect_failures = [var.lifecycle_configuration]
}

run "lifecycle_too_many_rules" {
  command = plan

  variables {
    lifecycle_configuration = {
      rules = {
        for i in range(1000) : "rule${i}" => {
          expiration = {
            days = 30
          }
        }
      }
    }
  }

  expect_failures = [var.lifecycle_configuration]
}

run "lifecycle_reserved_rule_id" {
  command = plan

  variables {
    lifecycle_configuration = {
      rules = {
        abort-incomplete-multipart-uploads = {
          abort_incomplete_multipart_upload_days = 1
        }
      }
    }
  }

  expect_failures = [var.lifecycle_configuration]
}

run "lifecycle_rule_without_action" {
  command = plan

  variables {
    lifecycle_configuration = {
      rules = {
        empty = {
          filter = {
            prefix = "logs/"
          }
        }
      }
    }
  }

  expect_failures = [var.lifecycle_configuration]
}

run "lifecycle_expiration_two_forms" {
  command = plan

  variables {
    lifecycle_configuration = {
      rules = {
        logs = {
          expiration = {
            days = 30
            date = "2027-01-01T00:00:00Z"
          }
        }
      }
    }
  }

  expect_failures = [var.lifecycle_configuration]
}

run "lifecycle_transition_days_and_date" {
  command = plan

  variables {
    lifecycle_configuration = {
      rules = {
        logs = {
          transitions = [
            {
              days          = 30
              date          = "2027-01-01T00:00:00Z"
              storage_class = "GLACIER"
            },
          ]
        }
      }
    }
  }

  expect_failures = [var.lifecycle_configuration]
}

run "lifecycle_invalid_storage_class" {
  command = plan

  variables {
    lifecycle_configuration = {
      rules = {
        logs = {
          transitions = [
            {
              days          = 30
              storage_class = "STANDARD"
            },
          ]
        }
      }
    }
  }

  expect_failures = [var.lifecycle_configuration]
}

run "lifecycle_newer_versions_out_of_range" {
  command = plan

  variables {
    lifecycle_configuration = {
      rules = {
        logs = {
          noncurrent_version_expiration = {
            noncurrent_days           = 30
            newer_noncurrent_versions = 101
          }
        }
      }
    }
  }

  expect_failures = [var.lifecycle_configuration]
}

run "lifecycle_invalid_days" {
  command = plan

  variables {
    lifecycle_configuration = {
      rules = {
        logs = {
          expiration = {
            days = 0
          }
        }
      }
    }
  }

  expect_failures = [var.lifecycle_configuration]
}

run "lifecycle_invalid_date" {
  command = plan

  variables {
    lifecycle_configuration = {
      rules = {
        logs = {
          expiration = {
            date = "2027-01-01"
          }
        }
      }
    }
  }

  expect_failures = [var.lifecycle_configuration]
}

run "lifecycle_tag_filter_with_abort" {
  command = plan

  variables {
    lifecycle_configuration = {
      rules = {
        tagged = {
          filter = {
            tags = {
              Retention = "short"
            }
          }
          abort_incomplete_multipart_upload_days = 1
        }
      }
    }
  }

  expect_failures = [var.lifecycle_configuration]
}

run "lifecycle_invalid_size_filter" {
  command = plan

  variables {
    lifecycle_configuration = {
      rules = {
        sized = {
          filter = {
            object_size_greater_than = 2048
            object_size_less_than    = 1024
          }
          expiration = {
            days = 30
          }
        }
      }
    }
  }

  expect_failures = [var.lifecycle_configuration]
}

# ---------------------------------------------------------------------------
# Logging
# ---------------------------------------------------------------------------

run "logging_on" {
  command = plan

  variables {
    logging = {
      create = true
      s3 = {
        target_bucket = "shop-dev-access-logs"
      }
    }
  }

  assert {
    condition = alltrue([
      aws_s3_bucket_logging.this["this"].target_bucket == "shop-dev-access-logs",
      aws_s3_bucket_logging.this["this"].target_prefix == "shop-dev-assets-553c8dad/",
      aws_s3_bucket_logging.this["this"].target_object_key_format[0].partitioned_prefix[0].partition_date_source == "EventTime",
      length(aws_s3_bucket_logging.this["this"].target_object_key_format[0].simple_prefix) == 0,
    ])
    error_message = "Logging must default to the bucket name as prefix and the partitioned key format by event time."
  }
}

run "logging_simple" {
  command = plan

  variables {
    logging = {
      create = true
      s3 = {
        target_bucket = "shop-dev-access-logs"
        target_prefix = "assets/"
        key_format    = "simple"
      }
    }
  }

  assert {
    condition     = aws_s3_bucket_logging.this["this"].target_prefix == "assets/" && length(aws_s3_bucket_logging.this["this"].target_object_key_format[0].simple_prefix) == 1 && length(aws_s3_bucket_logging.this["this"].target_object_key_format[0].partitioned_prefix) == 0
    error_message = "The simple key format and a caller prefix must pass through."
  }
}

run "logging_without_target" {
  command = plan

  variables {
    logging = {
      create = true
    }
  }

  expect_failures = [var.logging]
}

run "logging_target_arn_rejected" {
  command = plan

  variables {
    logging = {
      create = true
      s3 = {
        target_bucket = "arn:aws:s3:::shop-dev-access-logs"
      }
    }
  }

  expect_failures = [var.logging]
}

run "logging_invalid_key_format" {
  command = plan

  variables {
    logging = {
      create = true
      s3 = {
        target_bucket = "shop-dev-access-logs"
        key_format    = "hive"
      }
    }
  }

  expect_failures = [var.logging]
}

run "logging_invalid_date_source" {
  command = plan

  variables {
    logging = {
      create = true
      s3 = {
        target_bucket         = "shop-dev-access-logs"
        partition_date_source = "UploadTime"
      }
    }
  }

  expect_failures = [var.logging]
}

run "logging_into_itself" {
  command = plan

  variables {
    logging = {
      create = true
      s3 = {
        target_bucket = "shop-dev-assets-553c8dad"
      }
    }
  }

  expect_failures = [aws_s3_bucket_logging.this]
}

# ---------------------------------------------------------------------------
# Replication and B9 role
# ---------------------------------------------------------------------------

run "replication" {
  command = apply

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-boundary"
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
        }
        audit_copy = {
          destination_bucket_arn   = "arn:aws:s3:::shop-audit-archive"
          replica_kms_key_arn      = "arn:aws:kms:us-east-1:000000000000:key/9999abcd-12ab-34cd-86ef-1234567890ab"
          priority                 = 2
          destination_account_id   = "000000000000"
          storage_class            = "GLACIER_IR"
          replication_time_enabled = true
          filter = {
            prefix = "audit/"
            tags = {
              Class = "audit"
            }
          }
        }
      }
    }
  }

  assert {
    condition     = output.role_arn == "arn:aws:iam::111122223333:role/shop-dev-assets-replication" && aws_s3_bucket_replication_configuration.this["this"].role == output.role_arn
    error_message = "The replication configuration must use the role created through security/iam/role."
  }

  assert {
    condition     = length(aws_s3_bucket_replication_configuration.this["this"].rule) == 2
    error_message = "Each rule must render."
  }

  assert {
    condition = alltrue([
      for rule in aws_s3_bucket_replication_configuration.this["this"].rule :
      rule.source_selection_criteria[0].sse_kms_encrypted_objects[0].status == "Enabled" && rule.destination[0].encryption_configuration[0].replica_kms_key_id != ""
    ])
    error_message = "Every rule must select SSE-KMS objects and set the replica key."
  }

  assert {
    condition = [for rule in aws_s3_bucket_replication_configuration.this["this"].rule : {
      metrics = rule.destination[0].metrics[0].status
      rtc     = length(rule.destination[0].replication_time)
      owner   = length(rule.destination[0].access_control_translation)
      markers = rule.delete_marker_replication[0].status
      filter  = length(rule.filter[0].and)
      } if rule.id == "dr"] == [{
      metrics = "Enabled"
      rtc     = 0
      owner   = 0
      markers = "Disabled"
      filter  = 0
    }]
    error_message = "A default rule must have metrics on, no RTC, no owner override, no delete markers and an empty filter."
  }

  assert {
    condition = [for rule in aws_s3_bucket_replication_configuration.this["this"].rule : {
      account   = rule.destination[0].account
      owner     = rule.destination[0].access_control_translation[0].owner
      class     = rule.destination[0].storage_class
      rtc       = rule.destination[0].replication_time[0].time[0].minutes
      threshold = rule.destination[0].metrics[0].event_threshold[0].minutes
      markers   = rule.delete_marker_replication[0].status
      prefix    = rule.filter[0].and[0].prefix
      } if rule.id == "audit_copy"] == [{
      account   = "000000000000"
      owner     = "Destination"
      class     = "GLACIER_IR"
      rtc       = 15
      threshold = 15
      markers   = "Disabled"
      prefix    = "audit/"
    }]
    error_message = "A cross-account RTC rule must set the account, owner override, storage class, RTC, threshold and an and-filter; a tag-based rule never replicates delete markers."
  }

  assert {
    condition = [for statement in jsondecode(local.replication_policy).Statement : statement.Sid] == [
      "ReadSourceBucket",
      "ReadSourceObjectVersions",
      "ReplicateToDestinations",
      "DecryptSourceObjects",
      "EncryptReplicasAuditCopy",
      "EncryptReplicasDr",
      "ChangeReplicaOwner",
    ]
    error_message = "The replication policy must hold the documented statements."
  }

  assert {
    condition = jsondecode(local.replication_policy).Statement[3].Condition == {
      StringEquals = {
        "kms:ViaService" = "s3.us-east-1.amazonaws.com"
      }
      StringLike = {
        "kms:EncryptionContext:aws:s3:arn" = [
          "arn:aws:s3:::shop-dev-assets-553c8dad",
          "arn:aws:s3:::shop-dev-assets-553c8dad/*",
        ]
      }
    }
    error_message = "Source-key decrypt must be limited to S3 in the bucket's Region and this bucket's encryption context."
  }

  assert {
    condition     = jsondecode(local.replication_policy).Statement[5].Condition.StringEquals["kms:ViaService"] == "s3.eu-west-1.amazonaws.com" && jsondecode(local.replication_policy).Statement[5].Resource == "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "Replica-key use must be limited to S3 in the replica key's Region."
  }

  assert {
    condition     = jsondecode(local.replication_policy).Statement[6].Resource == ["arn:aws:s3:::shop-audit-archive/*"]
    error_message = "The owner override must cover only cross-account destinations."
  }
}

run "replication_role_boundary" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-boundary"
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
        }
      }
    }
  }

  # terraform test cannot read a child module's resources, so the boundary on the role itself is
  # asserted by security/iam/role's own tests. Here the role is planned with the boundary input and
  # its partition precondition passes.
  assert {
    condition     = length(module.replication_role) == 1 && var.permissions_boundary_arn == "arn:aws:iam::111122223333:policy/shop-boundary"
    error_message = "The replication role must be planned with permissions_boundary_arn."
  }
}

run "replication_delete_markers_prefix_filter" {
  command = plan

  variables {
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn    = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn       = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority                  = 1
          delete_marker_replication = true
          filter = {
            prefix = "orders/"
          }
        }
      }
    }
  }

  assert {
    condition = [for rule in aws_s3_bucket_replication_configuration.this["this"].rule : {
      markers = rule.delete_marker_replication[0].status
      prefix  = rule.filter[0].prefix
      tags    = length(rule.filter[0].tag) + length(rule.filter[0].and)
      }] == [{
      markers = "Enabled"
      prefix  = "orders/"
      tags    = 0
    }]
    error_message = "delete_marker_replication = true must render Enabled on a rule with a prefix-only filter."
  }
}

run "replication_delete_markers_with_tag_filter_rejected" {
  command = plan

  variables {
    replication = {
      create = true
      rules = {
        tagged = {
          destination_bucket_arn    = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn       = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority                  = 1
          delete_marker_replication = true
          filter = {
            tags = {
              Class = "audit"
            }
          }
        }
      }
    }
  }

  expect_failures = [var.replication]
}

run "replication_without_rules" {
  command = plan

  variables {
    replication = {
      create = true
    }
  }

  expect_failures = [var.replication]
}

run "replication_rules_without_create" {
  command = plan

  variables {
    replication = {
      rules = {
        dr = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
        }
      }
    }
  }

  expect_failures = [var.replication]
}

run "replication_needs_versioning" {
  command = plan

  variables {
    versioning = {
      status = "Suspended"
    }
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
        }
      }
    }
  }

  expect_failures = [var.replication]
}

run "replication_invalid_rule_key" {
  command = plan

  variables {
    replication = {
      create = true
      rules = {
        Disaster-Recovery = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
        }
      }
    }
  }

  expect_failures = [var.replication]
}

run "replication_destination_wrong_type" {
  command = plan

  variables {
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-assets"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
        }
      }
    }
  }

  expect_failures = [var.replication]
}

run "replication_replica_key_alias" {
  command = plan

  variables {
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:alias/shop-dev-replica"
          priority               = 1
        }
      }
    }
  }

  expect_failures = [var.replication]
}

run "replication_duplicate_priority" {
  command = plan

  variables {
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
        }
        copy = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-copy"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
        }
      }
    }
  }

  expect_failures = [var.replication]
}

run "replication_invalid_storage_class" {
  command = plan

  variables {
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
          storage_class          = "EXPRESS_ONEZONE"
        }
      }
    }
  }

  expect_failures = [var.replication]
}

run "replication_invalid_account" {
  command = plan

  variables {
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
          destination_account_id = "4444-5555-6666"
        }
      }
    }
  }

  expect_failures = [var.replication]
}

run "replication_rtc_without_metrics" {
  command = plan

  variables {
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn   = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn      = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority                 = 1
          metrics_enabled          = false
          replication_time_enabled = true
        }
      }
    }
  }

  expect_failures = [var.replication]
}

run "replication_to_itself" {
  command = plan

  variables {
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-assets-553c8dad"
          replica_kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
        }
      }
    }
  }

  expect_failures = [aws_s3_bucket_replication_configuration.this]
}

run "permissions_boundary_invalid" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:role/shop-boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}

# ---------------------------------------------------------------------------
# Notifications and the Lambda permission (B7 integration contracts)
# ---------------------------------------------------------------------------

run "notifications" {
  command = apply

  variables {
    notifications = {
      create      = true
      eventbridge = true
      queues = {
        uploads = {
          arn           = "arn:aws:sqs:us-east-1:111122223333:shop-dev-uploads"
          events        = ["s3:ObjectCreated:*"]
          filter_prefix = "uploads/"
        }
      }
      topics = {
        deletes = {
          arn    = "arn:aws:sns:us-east-1:111122223333:shop-dev-deletes"
          events = ["s3:ObjectRemoved:*"]
        }
      }
      lambda_functions = {
        thumbnails = {
          arn           = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-thumbnails:live"
          events        = ["s3:ObjectCreated:Put"]
          filter_prefix = "images/"
          filter_suffix = ".jpg"
        }
      }
    }
  }

  assert {
    condition = alltrue([
      aws_s3_bucket_notification.this["this"].eventbridge == true,
      aws_s3_bucket_notification.this["this"].queue[0].id == "uploads",
      aws_s3_bucket_notification.this["this"].queue[0].queue_arn == "arn:aws:sqs:us-east-1:111122223333:shop-dev-uploads",
      aws_s3_bucket_notification.this["this"].topic[0].topic_arn == "arn:aws:sns:us-east-1:111122223333:shop-dev-deletes",
      aws_s3_bucket_notification.this["this"].lambda_function[0].lambda_function_arn == "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-thumbnails:live",
      aws_s3_bucket_notification.this["this"].lambda_function[0].filter_suffix == ".jpg",
    ])
    error_message = "Each destination must render with its ID, ARN and filters."
  }

  assert {
    condition = alltrue([
      aws_lambda_permission.this["thumbnails"].principal == "s3.amazonaws.com",
      aws_lambda_permission.this["thumbnails"].action == "lambda:InvokeFunction",
      aws_lambda_permission.this["thumbnails"].function_name == "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-thumbnails",
      aws_lambda_permission.this["thumbnails"].qualifier == "live",
      aws_lambda_permission.this["thumbnails"].source_arn == "arn:aws:s3:::shop-dev-assets-553c8dad",
      aws_lambda_permission.this["thumbnails"].source_account == "111122223333",
      length(aws_lambda_permission.this["thumbnails"].statement_id) <= 100,
    ])
    error_message = "The Lambda permission must allow only s3.amazonaws.com, for this bucket and account, on the qualified function."
  }
}

run "notifications_without_create" {
  command = plan

  variables {
    notifications = {
      eventbridge = true
    }
  }

  expect_failures = [var.notifications]
}

run "notifications_duplicate_id" {
  command = plan

  variables {
    notifications = {
      create = true
      queues = {
        uploads = {
          arn    = "arn:aws:sqs:us-east-1:111122223333:shop-dev-uploads"
          events = ["s3:ObjectCreated:*"]
        }
      }
      topics = {
        uploads = {
          arn    = "arn:aws:sns:us-east-1:111122223333:shop-dev-uploads"
          events = ["s3:ObjectRemoved:*"]
        }
      }
    }
  }

  expect_failures = [var.notifications]
}

run "notifications_queue_wrong_type" {
  command = plan

  variables {
    notifications = {
      create = true
      queues = {
        uploads = {
          arn    = "arn:aws:sns:us-east-1:111122223333:shop-dev-uploads"
          events = ["s3:ObjectCreated:*"]
        }
      }
    }
  }

  expect_failures = [var.notifications]
}

run "notifications_topic_wrong_type" {
  command = plan

  variables {
    notifications = {
      create = true
      topics = {
        deletes = {
          arn    = "arn:aws:sqs:us-east-1:111122223333:shop-dev-deletes"
          events = ["s3:ObjectRemoved:*"]
        }
      }
    }
  }

  expect_failures = [var.notifications]
}

run "notifications_fifo_queue" {
  command = plan

  variables {
    notifications = {
      create = true
      queues = {
        uploads = {
          arn    = "arn:aws:sqs:us-east-1:111122223333:shop-dev-uploads.fifo"
          events = ["s3:ObjectCreated:*"]
        }
      }
    }
  }

  expect_failures = [var.notifications]
}

run "notifications_lambda_wrong_type" {
  command = plan

  variables {
    notifications = {
      create = true
      lambda_functions = {
        thumbnails = {
          arn    = "arn:aws:iam::111122223333:role/shop-dev-thumbnails"
          events = ["s3:ObjectCreated:*"]
        }
      }
    }
  }

  expect_failures = [var.notifications]
}

run "notifications_invalid_event" {
  command = plan

  variables {
    notifications = {
      create = true
      queues = {
        uploads = {
          arn    = "arn:aws:sqs:us-east-1:111122223333:shop-dev-uploads"
          events = ["s3:ObjectCreated"]
        }
      }
    }
  }

  expect_failures = [var.notifications]
}

run "notifications_wildcard_filter" {
  command = plan

  variables {
    notifications = {
      create = true
      queues = {
        uploads = {
          arn           = "arn:aws:sqs:us-east-1:111122223333:shop-dev-uploads"
          events        = ["s3:ObjectCreated:*"]
          filter_suffix = "*.jpg"
        }
      }
    }
  }

  expect_failures = [var.notifications]
}

run "notifications_overlap" {
  command = plan

  variables {
    notifications = {
      create = true
      queues = {
        uploads = {
          arn           = "arn:aws:sqs:us-east-1:111122223333:shop-dev-uploads"
          events        = ["s3:ObjectCreated:*"]
          filter_prefix = "images/"
        }
      }
      lambda_functions = {
        thumbnails = {
          arn           = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-thumbnails"
          events        = ["s3:ObjectCreated:Put"]
          filter_prefix = "images/raw/"
        }
      }
    }
  }

  expect_failures = [var.notifications]
}

run "notifications_no_overlap" {
  command = plan

  variables {
    notifications = {
      create = true
      queues = {
        images = {
          arn           = "arn:aws:sqs:us-east-1:111122223333:shop-dev-images"
          events        = ["s3:ObjectCreated:*"]
          filter_prefix = "images/"
        }
        logs = {
          arn           = "arn:aws:sqs:us-east-1:111122223333:shop-dev-logs"
          events        = ["s3:ObjectCreated:*"]
          filter_prefix = "logs/"
        }
        removals = {
          arn    = "arn:aws:sqs:us-east-1:111122223333:shop-dev-removals"
          events = ["s3:ObjectRemoved:*"]
        }
      }
    }
  }

  assert {
    condition     = length(aws_s3_bucket_notification.this["this"].queue) == 3
    error_message = "Destinations with distinct prefixes or event types must be accepted."
  }
}

run "notifications_other_region" {
  command = plan

  variables {
    notifications = {
      create = true
      queues = {
        uploads = {
          arn    = "arn:aws:sqs:eu-west-1:111122223333:shop-dev-uploads"
          events = ["s3:ObjectCreated:*"]
        }
      }
    }
  }

  expect_failures = [aws_s3_bucket_notification.this]
}

run "notifications_lambda_other_account" {
  command = plan

  variables {
    notifications = {
      create = true
      lambda_functions = {
        thumbnails = {
          arn    = "arn:aws:lambda:us-east-1:000000000000:function:shop-dev-thumbnails"
          events = ["s3:ObjectCreated:*"]
        }
      }
    }
  }

  expect_failures = [aws_lambda_permission.this["thumbnails"]]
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
    condition     = sort(keys(output.alarm_arns)) == tolist(["bucket_4xx_error_rate", "bucket_5xx_error_rate"])
    error_message = "create = true without replication must yield exactly the two request alarms."
  }

  assert {
    condition     = length(aws_s3_bucket_metric.this) == 1 && aws_s3_bucket_metric.this["this"].name == "EntireBucket" && length(aws_s3_bucket_metric.this["this"].filter) == 0
    error_message = "The request alarms need a whole-bucket metrics configuration named EntireBucket."
  }

  assert {
    condition = alltrue([
      local.alarms.bucket_5xx_error_rate.namespace == "AWS/S3",
      local.alarms.bucket_5xx_error_rate.metric_name == "5xxErrors",
      local.alarms.bucket_5xx_error_rate.dimensions == {
        BucketName = "shop-dev-assets-553c8dad"
        FilterId   = "EntireBucket"
      },
      local.alarms.bucket_5xx_error_rate.statistic == "Average",
      local.alarms.bucket_5xx_error_rate.period == 300,
      local.alarms.bucket_5xx_error_rate.evaluation_periods == 3,
      local.alarms.bucket_5xx_error_rate.threshold == 0.05,
      local.alarms.bucket_5xx_error_rate.treat_missing_data == "notBreaching",
      local.alarms.bucket_4xx_error_rate.metric_name == "4xxErrors",
      local.alarms.bucket_4xx_error_rate.threshold == 0.25,
    ])
    error_message = "The request alarms must use the documented metrics, dimensions and defaults."
  }
}

run "alarms_replication" {
  command = plan

  variables {
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-assets-901653bf"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
        }
        unmetered = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-copy"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 2
          metrics_enabled        = false
        }
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
      disabled      = ["bucket_4xx_error_rate", "bucket_5xx_error_rate"]
      thresholds = {
        replication_failed_dr = 5
      }
    }
  }

  assert {
    condition     = keys(local.alarms) == tolist(["replication_failed_dr"])
    error_message = "Only rules with metrics get a replication alarm, and disabled keys are skipped."
  }

  assert {
    condition = alltrue([
      local.alarms.replication_failed_dr.namespace == "AWS/S3",
      local.alarms.replication_failed_dr.metric_name == "OperationsFailedReplication",
      local.alarms.replication_failed_dr.dimensions == {
        SourceBucket      = "shop-dev-assets-553c8dad"
        DestinationBucket = "shop-dev-assets-901653bf"
        RuleId            = "dr"
      },
      local.alarms.replication_failed_dr.statistic == "Sum",
      local.alarms.replication_failed_dr.period == 300,
      local.alarms.replication_failed_dr.evaluation_periods == 1,
      local.alarms.replication_failed_dr.threshold == 5,
      local.alarms.replication_failed_dr.treat_missing_data == "ignore",
    ])
    error_message = "replication_failed_<rule> must use OperationsFailedReplication with the documented dimensions and settings."
  }

  assert {
    condition     = length(aws_s3_bucket_metric.this) == 0
    error_message = "With both request alarms disabled no metrics configuration is created."
  }
}

run "alarms_replication_metrics_off" {
  command = plan

  variables {
    replication = {
      create = true
      rules = {
        unmetered = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-copy"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
          metrics_enabled        = false
        }
      }
    }
    alarms = {
      create = true
      thresholds = {
        replication_failed_unmetered = 5
      }
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_replication_metrics_off_disabled" {
  command = plan

  variables {
    replication = {
      create = true
      rules = {
        unmetered = {
          destination_bucket_arn = "arn:aws:s3:::shop-dev-copy"
          replica_kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
          priority               = 1
          metrics_enabled        = false
        }
      }
    }
    alarms = {
      create   = true
      disabled = ["replication_failed_unmetered"]
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled_key" {
  command = plan

  variables {
    alarms = {
      create   = true
      disabled = ["replication_failed_dr"]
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
        bucket_size = 0.5
      }
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_rate_out_of_range" {
  command = plan

  variables {
    alarms = {
      create = true
      thresholds = {
        bucket_5xx_error_rate = 5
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
