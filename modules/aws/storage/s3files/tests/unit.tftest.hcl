mock_provider "aws" {
  mock_resource "aws_s3files_file_system" {
    # Known during plan, so check.file_system_status can be evaluated in a run without prior state
    # and every negative run passes on its own.
    override_during = plan

    defaults = {
      id             = "fs-0123456789abcdef0"
      arn            = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0"
      status         = "available"
      status_message = ""
      name           = "shop-dev-data"
      owner_id       = "111122223333"
      creation_time  = "2026-01-01T00:00:00Z"
      region         = "us-east-1"
    }
  }

  mock_resource "aws_s3files_access_point" {
    defaults = {
      id  = "fsap-0123456789abcdef0"
      arn = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef0"
    }
  }

  mock_resource "aws_s3files_mount_target" {
    defaults = {
      id = "fsmt-0123456789abcdef0"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/shop-dev-data-s3files"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:shop-dev-data-export_failures"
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

  mock_data "aws_s3_bucket" {
    defaults = {
      bucket_region = "us-east-1"
    }
  }

  mock_data "aws_subnet" {
    defaults = {
      vpc_id               = "vpc-0123456789abcdef0"
      availability_zone_id = "use1-az1"
      ipv6_cidr_block      = ""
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
  name        = "data"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  bucket_arn  = "arn:aws:s3:::shop-dev-data"

  network = {
    security_group_ids = ["sg-0123456789abcdef0"]
    mount_targets = {
      a = {
        subnet_id = "subnet-0123456789abcdef0"
      }
    }
  }

  clients = {
    app = {
      role_arn = "arn:aws:iam::111122223333:role/shop-dev-app"
    }
  }
}

# ---------------------------------------------------------------------------
# B1 defaults
# ---------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition = aws_s3files_file_system.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-data"
      ManagedBy   = "Terraform"
    })
    error_message = "The file system must carry exactly the four governance tags."
  }

  assert {
    condition = alltrue([
      aws_s3files_file_system.this.bucket == "arn:aws:s3:::shop-dev-data",
      aws_s3files_file_system.this.role_arn == "arn:aws:iam::111122223333:role/shop-dev-data-s3files",
      aws_s3files_file_system.this.prefix == null,
      aws_s3files_file_system.this.accept_bucket_warning == false,
    ])
    error_message = "The file system must link the whole bucket with the module's service role and accept_bucket_warning false."
  }

  assert {
    condition     = aws_s3files_file_system.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "The file system must be encrypted with the caller's key ARN read back from the key."
  }

  assert {
    condition = alltrue([
      length(aws_s3files_mount_target.this) == 1,
      aws_s3files_mount_target.this["a"].subnet_id == "subnet-0123456789abcdef0",
      aws_s3files_mount_target.this["a"].security_groups == toset(["sg-0123456789abcdef0"]),
      aws_s3files_mount_target.this["a"].file_system_id == "fs-0123456789abcdef0",
      aws_s3files_mount_target.this["a"].ip_address_type == null,
    ])
    error_message = "One mount target must be created in the given subnet with the shared security group."
  }

  assert {
    condition     = length(aws_s3files_access_point.this) == 0 && length(aws_s3files_synchronization_configuration.this) == 0
    error_message = "No access point and no synchronization override by default."
  }

  assert {
    condition = jsondecode(aws_s3files_file_system_policy.this.policy) == {
      Version = "2012-10-17"
      Statement = [
        {
          Sid    = "Clientapp"
          Effect = "Allow"
          Principal = {
            AWS = "arn:aws:iam::111122223333:role/shop-dev-app"
          }
          Action   = ["s3files:ClientMount"]
          Resource = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0"
        },
      ]
    }
    error_message = "The default file system policy must hold exactly one read-only Allow for the client."
  }

  assert {
    condition = alltrue([
      output.id == "fs-0123456789abcdef0",
      output.arn == "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0",
      output.name == "shop-dev-data",
      output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab",
      output.role_arn == "arn:aws:iam::111122223333:role/shop-dev-data-s3files",
      output.mount_target_ids == {
        a = "fsmt-0123456789abcdef0"
      },
      output.access_point_ids == {},
      output.access_point_arns == {},
      output.alarm_arns == {},
    ])
    error_message = "Outputs must match the owned resources; maps are empty when nothing is created and alarms are off."
  }

  assert {
    condition     = keys(output.client_policy_json) == ["read", "root", "write"]
    error_message = "client_policy_json must have the read, write and root levels."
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
    access_points = {
      home = {
        posix_user = {
          uid = 1000
          gid = 1000
        }
      }
    }
  }

  assert {
    condition     = aws_s3files_file_system.this.tags["Team"] == "data" && length(aws_s3files_file_system.this.tags) == 5
    error_message = "Caller tags must be kept next to the governance tags on the file system."
  }

  assert {
    condition     = aws_s3files_access_point.this["home"].tags["Team"] == "data" && length(aws_s3files_access_point.this["home"].tags) == 5
    error_message = "Caller tags must be kept on access points."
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
    access_points = {
      home = {
        posix_user = {
          uid = 1000
          gid = 1000
        }
      }
    }
  }

  assert {
    condition = aws_s3files_file_system.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-data"
      ManagedBy   = "Terraform"
    })
    error_message = "Governance tags must win over caller tags on the file system."
  }

  assert {
    condition = aws_s3files_access_point.this["home"].tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-data-home"
      ManagedBy   = "Terraform"
    })
    error_message = "An access point overrides only Name (<rendered>-<key>); governance tags win."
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
      "aws:team" = "data"
    }
  }

  expect_failures = [var.tags]
}

run "tags_invalid_characters" {
  command = plan

  variables {
    tags = {
      Team = "data;ops"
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
    condition     = aws_s3files_file_system.this.tags["Name"] == "shop-prod-data" && aws_s3files_file_system.this.tags["Environment"] == "prod"
    error_message = "prod must change only the labels."
  }

  assert {
    condition = alltrue([
      aws_s3files_file_system.this.prefix == null,
      aws_s3files_file_system.this.accept_bucket_warning == false,
      length(aws_s3files_mount_target.this) == 1,
      length(aws_s3files_synchronization_configuration.this) == 0,
      length(jsondecode(aws_s3files_file_system_policy.this.policy).Statement) == 1,
      length(jsondecode(local.service_role_policy).Statement) == 4,
    ])
    error_message = "prod must use the same settings as dev."
  }

  assert {
    condition = alltrue([
      output.client_policy_json == run.defaults.client_policy_json,
      output.kms_key_arn == run.defaults.kms_key_arn,
      output.alarm_arns == run.defaults.alarm_arns,
      output.mount_target_ids == run.defaults.mount_target_ids,
    ])
    error_message = "prod outputs must match dev apart from labels."
  }
}

# ---------------------------------------------------------------------------
# Identity inputs and B5 long names (validated, not truncated)
# ---------------------------------------------------------------------------

run "application_invalid_characters" {
  command = plan

  variables {
    application = "shop.app"
  }

  expect_failures = [var.application]
}

run "name_invalid_characters" {
  command = plan

  variables {
    name = "data/v1"
  }

  expect_failures = [var.name]
}

run "long_name_fails" {
  command = plan

  variables {
    name = join("", [for i in range(226) : "a"])
  }

  expect_failures = [var.name]
}

run "long_name_boundary" {
  command = plan

  variables {
    name = join("", [for i in range(225) : "a"])
  }

  assert {
    condition     = length(aws_s3files_file_system.this.tags["Name"]) == 234
    error_message = "A 234-character rendered name must pass."
  }
}

# ---------------------------------------------------------------------------
# B6 KMS key (standard 03 section 3.3). A null kms_key_arn is rejected by
# nullable = false before validation runs, so expect_failures cannot catch it.
# ---------------------------------------------------------------------------

run "kms_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-dev-data"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_alias_arn_rejected" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/aws/s3"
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
      key_usage      = "GENERATE_VERIFY_MAC"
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
      arn            = "arn:aws:kms:us-east-1:000000000000:key/1234abcd-12ab-34cd-86ef-1234567890ab"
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

  expect_failures = [aws_s3files_file_system.this]
}

run "kms_mrk_key_accepted" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/mrk-1234abcd12ab34cd56ef1234567890ab"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/mrk-1234abcd12ab34cd56ef1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  assert {
    condition     = aws_s3files_file_system.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/mrk-1234abcd12ab34cd56ef1234567890ab"
    error_message = "A multi-Region key ARN must be accepted and passed as read back."
  }
}

# ---------------------------------------------------------------------------
# B7 integration contracts and V14 partition
# ---------------------------------------------------------------------------

run "bucket_object_arn_rejected" {
  command = plan

  variables {
    bucket_arn = "arn:aws:s3:::shop-dev-data/reports/"
  }

  expect_failures = [var.bucket_arn]
}

run "bucket_wrong_service_rejected" {
  command = plan

  variables {
    bucket_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-data"
  }

  expect_failures = [var.bucket_arn]
}

run "bucket_kms_key_alias_rejected" {
  command = plan

  variables {
    bucket_kms_key_arns = ["arn:aws:kms:us-east-1:111122223333:alias/shop-dev-bucket"]
  }

  expect_failures = [var.bucket_kms_key_arns]
}

run "bucket_kms_key_duplicate_rejected" {
  command = plan

  variables {
    bucket_kms_key_arns = [
      "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab",
      "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab",
    ]
  }

  expect_failures = [var.bucket_kms_key_arns]
}

run "clients_empty_rejected" {
  command = plan

  variables {
    clients = {}
  }

  expect_failures = [var.clients]
}

run "clients_user_arn_rejected" {
  command = plan

  variables {
    clients = {
      app = {
        role_arn = "arn:aws:iam::111122223333:user/alice"
      }
    }
  }

  expect_failures = [var.clients]
}

run "clients_star_rejected" {
  command = plan

  variables {
    clients = {
      app = {
        role_arn = "*"
      }
    }
  }

  expect_failures = [var.clients]
}

run "clients_key_invalid" {
  command = plan

  variables {
    clients = {
      "app-1" = {
        role_arn = "arn:aws:iam::111122223333:role/shop-dev-app"
      }
    }
  }

  expect_failures = [var.clients]
}

run "clients_access_invalid" {
  command = plan

  variables {
    clients = {
      app = {
        role_arn = "arn:aws:iam::111122223333:role/shop-dev-app"
        access   = "admin"
      }
    }
  }

  expect_failures = [var.clients]
}

run "v11_client_unknown_access_point" {
  command = plan

  variables {
    clients = {
      app = {
        role_arn         = "arn:aws:iam::111122223333:role/shop-dev-app"
        access_point_key = "missing"
      }
    }
  }

  expect_failures = [var.clients]
}

run "v14_bucket_other_partition" {
  command = plan

  variables {
    bucket_arn = "arn:aws-cn:s3:::shop-dev-data"
  }

  expect_failures = [aws_s3files_file_system.this]
}

run "v14_kms_other_partition" {
  command = plan

  variables {
    kms_key_arn = "arn:aws-us-gov:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  }

  expect_failures = [aws_s3files_file_system.this]
}

run "v14_bucket_key_other_partition" {
  command = plan

  variables {
    bucket_kms_key_arns = ["arn:aws-cn:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"]
  }

  expect_failures = [aws_s3files_file_system.this]
}

run "bucket_key_other_region" {
  command = plan

  variables {
    bucket_kms_key_arns = ["arn:aws:kms:us-west-2:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"]
  }

  expect_failures = [aws_s3files_file_system.this]
}

run "bucket_other_region" {
  command = plan

  override_data {
    target = data.aws_s3_bucket.this
    values = {
      bucket_region = "eu-west-1"
    }
  }

  expect_failures = [aws_s3files_file_system.this]
}

run "policies_have_no_wildcards" {
  command = apply

  variables {
    access_points = {
      home = {
        posix_user = {
          uid = 1000
          gid = 1000
        }
      }
    }
    clients = {
      reader = {
        role_arn = "arn:aws:iam::111122223333:role/shop-dev-reader"
      }
      writer = {
        role_arn         = "arn:aws:iam::111122223333:role/shop-dev-writer"
        access           = "write"
        access_point_key = "home"
      }
      admin = {
        role_arn        = "arn:aws:iam::111122223333:role/shop-dev-admin"
        access          = "root"
        endpoint_access = true
      }
    }
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_s3files_file_system_policy.this.policy).Statement :
      statement.Principal != "*" && !contains(flatten([statement.Principal.AWS]), "*") && statement.Resource != "*" &&
      alltrue([for action in flatten([statement.Action]) : !strcontains(action, "*")])
    ])
    error_message = "The file system policy must hold no * principal, action or resource."
  }

  assert {
    condition = alltrue(flatten([
      for policy in values(output.client_policy_json) : [
        for statement in jsondecode(policy).Statement :
        statement.Resource != "*" && alltrue([for action in flatten([statement.Action]) : !strcontains(action, "*")])
      ]
    ]))
    error_message = "client_policy_json must hold no * action or resource."
  }

  assert {
    condition = toset(flatten([
      for statement in jsondecode(local.service_role_policy).Statement : [
        for action in flatten([statement.Action]) : action if strcontains(action, "*")
      ]
    ])) == toset(["s3:DeleteObject*", "s3:GetObject*", "s3:List*", "s3:PutObject*"])
    error_message = "The service role may use only the four AWS object-action wildcards named in the README."
  }
}

# ---------------------------------------------------------------------------
# B9 and section 5.1: service role
# ---------------------------------------------------------------------------

run "service_role_policy" {
  command = apply

  assert {
    condition = jsondecode(local.service_role_policy) == {
      Version = "2012-10-17"
      Statement = [
        {
          Sid      = "S3BucketPermissions"
          Effect   = "Allow"
          Action   = ["s3:ListBucket", "s3:ListBucketVersions"]
          Resource = "arn:aws:s3:::shop-dev-data"
          Condition = {
            StringEquals = {
              "aws:ResourceAccount" = "111122223333"
            }
          }
        },
        {
          Sid      = "S3ObjectPermissions"
          Effect   = "Allow"
          Action   = ["s3:AbortMultipartUpload", "s3:DeleteObject*", "s3:GetObject*", "s3:List*", "s3:PutObject*"]
          Resource = "arn:aws:s3:::shop-dev-data/*"
          Condition = {
            StringEquals = {
              "aws:ResourceAccount" = "111122223333"
            }
          }
        },
        {
          Sid      = "EventBridgeManage"
          Effect   = "Allow"
          Action   = ["events:DeleteRule", "events:DisableRule", "events:EnableRule", "events:PutRule", "events:PutTargets", "events:RemoveTargets"]
          Resource = "arn:aws:events:us-east-1:111122223333:rule/DO-NOT-DELETE-S3-Files*"
          Condition = {
            StringEquals = {
              "events:ManagedBy" = "elasticfilesystem.amazonaws.com"
            }
          }
        },
        {
          Sid      = "EventBridgeRead"
          Effect   = "Allow"
          Action   = ["events:DescribeRule", "events:ListRuleNamesByTarget", "events:ListRules", "events:ListTargetsByRule"]
          Resource = "arn:aws:events:us-east-1:111122223333:rule/*"
        },
      ]
    }
    error_message = "With an SSE-S3 bucket the service role policy must hold the bucket, object and EventBridge statements and no KMS statement."
  }

  assert {
    condition = local.service_role_trust_conditions == {
      "elasticfilesystem.amazonaws.com" = {
        source_accounts = ["111122223333"]
        source_arns     = ["arn:aws:s3files:us-east-1:111122223333:file-system/*"]
      }
    }
    error_message = "The trust must be limited to S3 Files file systems in this account and Region."
  }
}

run "service_role_bucket_keys" {
  command = apply

  variables {
    bucket_kms_key_arns = ["arn:aws:kms:us-east-1:111122223333:key/abcd1234-12ab-34cd-86ef-1234567890ab"]
    file_system = {
      prefix = "data/"
    }
  }

  assert {
    condition = [for statement in jsondecode(local.service_role_policy).Statement : statement if statement.Sid == "UseBucketKmsKeysThroughS3"] == [
      {
        Sid      = "UseBucketKmsKeysThroughS3"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
        Resource = ["arn:aws:kms:us-east-1:111122223333:key/abcd1234-12ab-34cd-86ef-1234567890ab"]
        Condition = {
          StringEquals = {
            "kms:ViaService" = "s3.us-east-1.amazonaws.com"
          }
          StringLike = {
            "kms:EncryptionContext:aws:s3:arn" = ["arn:aws:s3:::shop-dev-data", "arn:aws:s3:::shop-dev-data/data/*"]
          }
        }
      },
    ]
    error_message = "bucket_kms_key_arns must add one KMS statement on those keys only, through S3 and for this bucket's objects."
  }

  assert {
    condition     = [for statement in jsondecode(local.service_role_policy).Statement : statement.Resource if statement.Sid == "S3ObjectPermissions"] == ["arn:aws:s3:::shop-dev-data/data/*"]
    error_message = "Object actions must be narrowed to the file system prefix."
  }

  assert {
    condition     = aws_s3files_file_system.this.prefix == "data/"
    error_message = "The prefix must reach the file system."
  }
}

run "service_role_boundary" {
  command = apply

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-boundary"
  }

  assert {
    condition     = output.role_arn == "arn:aws:iam::111122223333:role/shop-dev-data-s3files"
    error_message = "The role must still be created with a boundary."
  }
}

run "service_role_boundary_malformed" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:role/shop-boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}

# ---------------------------------------------------------------------------
# Section 5.2: client policy
# ---------------------------------------------------------------------------

run "client_access_levels" {
  command = apply

  variables {
    clients = {
      reader = {
        role_arn = "arn:aws:iam::111122223333:role/shop-dev-reader"
      }
      writer = {
        role_arn = "arn:aws:iam::111122223333:role/shop-dev-writer"
        access   = "write"
      }
      admin = {
        role_arn = "arn:aws:iam::111122223333:role/shop-dev-admin"
        access   = "root"
      }
      remote = {
        role_arn        = "arn:aws:iam::000000000000:role/shop-dev-remote"
        endpoint_access = true
      }
    }
  }

  assert {
    condition = { for statement in jsondecode(aws_s3files_file_system_policy.this.policy).Statement : statement.Sid => statement.Action } == {
      Clientreader = ["s3files:ClientMount"]
      Clientwriter = ["s3files:ClientMount", "s3files:ClientWrite"]
      Clientadmin  = ["s3files:ClientMount", "s3files:ClientRootAccess", "s3files:ClientWrite"]
      Clientremote = ["s3files:ClientMount", "s3files-endpoint:ClientMount"]
    }
    error_message = "read gives ClientMount, write adds ClientWrite, root adds ClientRootAccess, endpoint_access adds the s3files-endpoint actions."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_s3files_file_system_policy.this.policy).Statement :
      statement.Effect == "Allow" && !can(statement.Condition)
    ])
    error_message = "Without access_point_key there is no Deny and no condition."
  }
}

run "client_access_point_binding" {
  command = apply

  variables {
    access_points = {
      home = {
        posix_user = {
          uid = 1000
          gid = 1000
        }
      }
    }
    clients = {
      writer = {
        role_arn         = "arn:aws:iam::111122223333:role/shop-dev-writer"
        access           = "write"
        access_point_key = "home"
      }
    }
  }

  assert {
    condition = jsondecode(aws_s3files_file_system_policy.this.policy).Statement == [
      {
        Sid    = "Clientwriter"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::111122223333:role/shop-dev-writer"
        }
        Action   = ["s3files:ClientMount", "s3files:ClientWrite"]
        Resource = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0"
        Condition = {
          StringEquals = {
            "s3files:AccessPointArn" = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef0"
          }
        }
      },
      {
        Sid    = "DenyClientwriter"
        Effect = "Deny"
        Principal = {
          AWS = "arn:aws:iam::111122223333:role/shop-dev-writer"
        }
        Action   = ["s3files:ClientMount", "s3files:ClientRootAccess", "s3files:ClientWrite", "s3files-endpoint:ClientMount", "s3files-endpoint:ClientRootAccess", "s3files-endpoint:ClientWrite"]
        Resource = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0"
        Condition = {
          StringNotEquals = {
            "s3files:AccessPointArn" = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef0"
          }
        }
      },
    ]
    error_message = "access_point_key must add the access point condition to the Allow and a paired Deny on every other path."
  }
}

run "client_identity_policies" {
  command = apply

  variables {
    file_system = {
      prefix = "data/"
    }
  }

  assert {
    condition = jsondecode(output.client_policy_json.write) == {
      Version = "2012-10-17"
      Statement = [
        {
          Sid      = "S3FilesClientAccess"
          Effect   = "Allow"
          Action   = ["s3files:ClientMount", "s3files:ClientWrite"]
          Resource = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0"
        },
        {
          Sid      = "S3ObjectReadAccess"
          Effect   = "Allow"
          Action   = ["s3:GetObject", "s3:GetObjectVersion"]
          Resource = "arn:aws:s3:::shop-dev-data/data/*"
        },
        {
          Sid      = "S3BucketListAccess"
          Effect   = "Allow"
          Action   = ["s3:ListBucket"]
          Resource = "arn:aws:s3:::shop-dev-data"
        },
      ]
    }
    error_message = "client_policy_json.write must grant the write client actions, object reads under the prefix and the bucket list."
  }

  assert {
    condition = alltrue([
      jsondecode(output.client_policy_json.read).Statement[0].Action == ["s3files:ClientMount"],
      jsondecode(output.client_policy_json.root).Statement[0].Action == ["s3files:ClientMount", "s3files:ClientRootAccess", "s3files:ClientWrite"],
    ])
    error_message = "client_policy_json.read and .root must carry their level's client actions."
  }
}

run "v12_policy_size_limit" {
  command = apply

  # A fresh state: the policy embeds the file system ARN, so the size is known only during apply.
  state_key = "policy_size"

  # The file system mock is known during plan; this run keeps the real create path, where the ARN
  # and so the policy size are known only during apply.
  override_resource {
    target          = aws_s3files_file_system.this
    override_during = apply
    values = {
      id             = "fs-0123456789abcdef0"
      arn            = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0"
      status         = "available"
      status_message = ""
    }
  }

  variables {
    clients = {
      for i in range(60) : "client${i}" => {
        role_arn        = "arn:aws:iam::111122223333:role/${join("", [for j in range(60) : "r"])}${i}"
        access          = "root"
        endpoint_access = true
      }
    }
  }

  expect_failures = [aws_s3files_file_system_policy.this]
}

# ---------------------------------------------------------------------------
# File system object (V1)
# ---------------------------------------------------------------------------

run "v1_prefix_without_slash" {
  command = plan

  variables {
    file_system = {
      prefix = "data"
    }
  }

  expect_failures = [var.file_system]
}

run "v1_prefix_empty" {
  command = plan

  variables {
    file_system = {
      prefix = ""
    }
  }

  expect_failures = [var.file_system]
}

run "v1_prefix_too_long" {
  command = plan

  variables {
    file_system = {
      prefix = "${join("", [for i in range(1024) : "a"])}/"
    }
  }

  expect_failures = [var.file_system]
}

run "accept_bucket_warning" {
  command = plan

  variables {
    file_system = {
      accept_bucket_warning = true
    }
  }

  assert {
    condition     = aws_s3files_file_system.this.accept_bucket_warning == true
    error_message = "accept_bucket_warning must reach the file system."
  }
}

# ---------------------------------------------------------------------------
# Network and HA (V3 to V7, late checks)
# ---------------------------------------------------------------------------

run "v3_multi_az_one_target" {
  command = plan

  variables {
    ha = {
      multi_az = true
    }
  }

  expect_failures = [var.ha]
}

run "multi_az_two_targets" {
  command = apply

  variables {
    ha = {
      multi_az = true
    }
    network = {
      security_group_ids = ["sg-0123456789abcdef0"]
      mount_targets = {
        a = {
          subnet_id = "subnet-0123456789abcdef0"
        }
        b = {
          subnet_id          = "subnet-0123456789abcdef1"
          security_group_ids = ["sg-0123456789abcdef1", "sg-0123456789abcdef2"]
        }
      }
    }
  }

  override_data {
    target = data.aws_subnet.mount_target["b"]
    values = {
      vpc_id               = "vpc-0123456789abcdef0"
      availability_zone_id = "use1-az2"
      ipv6_cidr_block      = ""
    }
  }

  assert {
    condition = alltrue([
      length(aws_s3files_mount_target.this) == 2,
      aws_s3files_mount_target.this["a"].security_groups == toset(["sg-0123456789abcdef0"]),
      aws_s3files_mount_target.this["b"].security_groups == toset(["sg-0123456789abcdef1", "sg-0123456789abcdef2"]),
    ])
    error_message = "Two mount targets in two AZs must pass; a per-target list replaces the shared one."
  }
}

run "v4_no_security_group" {
  command = plan

  variables {
    network = {
      mount_targets = {
        a = {
          subnet_id = "subnet-0123456789abcdef0"
        }
      }
    }
  }

  expect_failures = [var.network]
}

run "v4_empty_override" {
  command = plan

  variables {
    network = {
      security_group_ids = ["sg-0123456789abcdef0"]
      mount_targets = {
        a = {
          subnet_id          = "subnet-0123456789abcdef0"
          security_group_ids = []
        }
      }
    }
  }

  expect_failures = [var.network]
}

run "v5_too_many_security_groups" {
  command = plan

  variables {
    network = {
      security_group_ids = [for i in range(6) : "sg-0123456789abcdef${i}"]
      mount_targets = {
        a = {
          subnet_id = "subnet-0123456789abcdef0"
        }
      }
    }
  }

  expect_failures = [var.network]
}

run "v5_too_many_override_security_groups" {
  command = plan

  variables {
    network = {
      mount_targets = {
        a = {
          subnet_id          = "subnet-0123456789abcdef0"
          security_group_ids = [for i in range(6) : "sg-0123456789abcdef${i}"]
        }
      }
    }
  }

  expect_failures = [var.network]
}

run "v6_same_subnet_twice" {
  command = plan

  variables {
    network = {
      security_group_ids = ["sg-0123456789abcdef0"]
      mount_targets = {
        a = {
          subnet_id = "subnet-0123456789abcdef0"
        }
        b = {
          subnet_id = "subnet-0123456789abcdef0"
        }
      }
    }
  }

  expect_failures = [var.network]
}

run "v7_ipv4_with_ipv6_only" {
  command = plan

  variables {
    network = {
      security_group_ids = ["sg-0123456789abcdef0"]
      mount_targets = {
        a = {
          subnet_id       = "subnet-0123456789abcdef0"
          ip_address_type = "IPV6_ONLY"
          ipv4_address    = "10.0.1.10"
        }
      }
    }
  }

  expect_failures = [var.network]
}

run "v7_ipv6_with_ipv4_only" {
  command = plan

  variables {
    network = {
      security_group_ids = ["sg-0123456789abcdef0"]
      mount_targets = {
        a = {
          subnet_id       = "subnet-0123456789abcdef0"
          ip_address_type = "IPV4_ONLY"
          ipv6_address    = "2600:1f18::10"
        }
      }
    }
  }

  expect_failures = [var.network]
}

run "v7_ipv6_without_type" {
  command = plan

  variables {
    network = {
      security_group_ids = ["sg-0123456789abcdef0"]
      mount_targets = {
        a = {
          subnet_id    = "subnet-0123456789abcdef0"
          ipv6_address = "2600:1f18::10"
        }
      }
    }
  }

  expect_failures = [var.network]
}

run "ip_address_type_invalid" {
  command = plan

  variables {
    network = {
      security_group_ids = ["sg-0123456789abcdef0"]
      mount_targets = {
        a = {
          subnet_id       = "subnet-0123456789abcdef0"
          ip_address_type = "IPV4"
        }
      }
    }
  }

  expect_failures = [var.network]
}

run "ipv4_address_malformed" {
  command = plan

  variables {
    network = {
      security_group_ids = ["sg-0123456789abcdef0"]
      mount_targets = {
        a = {
          subnet_id    = "subnet-0123456789abcdef0"
          ipv4_address = "10.0.1"
        }
      }
    }
  }

  expect_failures = [var.network]
}

run "subnet_id_malformed" {
  command = plan

  variables {
    network = {
      security_group_ids = ["sg-0123456789abcdef0"]
      mount_targets = {
        a = {
          subnet_id = "sn-0123456789abcdef0"
        }
      }
    }
  }

  expect_failures = [var.network]
}

run "security_group_id_malformed" {
  command = plan

  variables {
    network = {
      security_group_ids = ["default"]
      mount_targets = {
        a = {
          subnet_id = "subnet-0123456789abcdef0"
        }
      }
    }
  }

  expect_failures = [var.network]
}

run "mount_target_key_invalid" {
  command = plan

  variables {
    network = {
      security_group_ids = ["sg-0123456789abcdef0"]
      mount_targets = {
        "az a" = {
          subnet_id = "subnet-0123456789abcdef0"
        }
      }
    }
  }

  expect_failures = [var.network]
}

run "dual_stack_with_ipv6_subnet" {
  command = plan

  variables {
    network = {
      security_group_ids = ["sg-0123456789abcdef0"]
      mount_targets = {
        a = {
          subnet_id       = "subnet-0123456789abcdef0"
          ip_address_type = "DUAL_STACK"
          ipv4_address    = "10.0.1.10"
          ipv6_address    = "2600:1f18::10"
        }
      }
    }
  }

  override_data {
    target = data.aws_subnet.mount_target["a"]
    values = {
      vpc_id               = "vpc-0123456789abcdef0"
      availability_zone_id = "use1-az1"
      ipv6_cidr_block      = "2600:1f18::/64"
    }
  }

  assert {
    condition = alltrue([
      aws_s3files_mount_target.this["a"].ip_address_type == "DUAL_STACK",
      aws_s3files_mount_target.this["a"].ipv4_address == "10.0.1.10",
      aws_s3files_mount_target.this["a"].ipv6_address == "2600:1f18::10",
    ])
    error_message = "DUAL_STACK with both addresses in an IPv6 subnet must pass."
  }
}

run "late_dual_stack_without_ipv6_subnet" {
  command = plan

  variables {
    network = {
      security_group_ids = ["sg-0123456789abcdef0"]
      mount_targets = {
        a = {
          subnet_id       = "subnet-0123456789abcdef0"
          ip_address_type = "DUAL_STACK"
        }
      }
    }
  }

  expect_failures = [aws_s3files_mount_target.this]
}

run "late_subnets_in_two_vpcs" {
  command = plan

  variables {
    network = {
      security_group_ids = ["sg-0123456789abcdef0"]
      mount_targets = {
        a = {
          subnet_id = "subnet-0123456789abcdef0"
        }
        b = {
          subnet_id = "subnet-0123456789abcdef1"
        }
      }
    }
  }

  override_data {
    target = data.aws_subnet.mount_target["b"]
    values = {
      vpc_id               = "vpc-0123456789abcdef9"
      availability_zone_id = "use1-az2"
      ipv6_cidr_block      = ""
    }
  }

  expect_failures = [aws_s3files_mount_target.this]
}

run "late_two_targets_in_one_az" {
  command = plan

  variables {
    network = {
      security_group_ids = ["sg-0123456789abcdef0"]
      mount_targets = {
        a = {
          subnet_id = "subnet-0123456789abcdef0"
        }
        b = {
          subnet_id = "subnet-0123456789abcdef1"
        }
      }
    }
  }

  expect_failures = [aws_s3files_mount_target.this]
}

run "no_mount_targets" {
  command = apply

  variables {
    network = {}
  }

  assert {
    condition     = length(aws_s3files_mount_target.this) == 0 && output.mount_target_ids == {}
    error_message = "With no mount targets (S3 Files Endpoints only) none are created."
  }
}

# ---------------------------------------------------------------------------
# Access points (V10)
# ---------------------------------------------------------------------------

run "access_point_full" {
  command = apply

  variables {
    access_points = {
      home = {
        posix_user = {
          uid            = 1000
          gid            = 1000
          secondary_gids = [2000, 2001]
        }
        root_directory = {
          path = "/home/app"
          creation_permissions = {
            owner_uid   = 1000
            owner_gid   = 1000
            permissions = "0750"
          }
        }
      }
    }
  }

  assert {
    condition = alltrue([
      aws_s3files_access_point.this["home"].file_system_id == "fs-0123456789abcdef0",
      aws_s3files_access_point.this["home"].posix_user[0].uid == 1000,
      aws_s3files_access_point.this["home"].posix_user[0].gid == 1000,
      aws_s3files_access_point.this["home"].posix_user[0].secondary_gids == toset([2000, 2001]),
      aws_s3files_access_point.this["home"].root_directory[0].path == "/home/app",
      aws_s3files_access_point.this["home"].root_directory[0].creation_permissions[0].permissions == "0750",
    ])
    error_message = "posix_user and root_directory must reach the access point."
  }

  assert {
    condition = alltrue([
      output.access_point_ids == {
        home = "fsap-0123456789abcdef0"
      },
      output.access_point_arns == {
        home = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef0"
      },
    ])
    error_message = "access_point_ids and access_point_arns must be keyed by access point key."
  }
}

run "access_point_root_path" {
  command = plan

  variables {
    access_points = {
      root = {
        posix_user = {
          uid = 0
          gid = 0
        }
        root_directory = {
          path = "/"
        }
      }
    }
  }

  assert {
    condition     = length(aws_s3files_access_point.this["root"].root_directory[0].creation_permissions) == 0
    error_message = "A root path of / with no creation_permissions must pass."
  }
}

run "v10_path_too_long" {
  command = plan

  variables {
    access_points = {
      home = {
        posix_user = {
          uid = 1000
          gid = 1000
        }
        root_directory = {
          path = "/${join("", [for i in range(100) : "a"])}"
        }
      }
    }
  }

  expect_failures = [var.access_points]
}

run "v10_path_five_components" {
  command = plan

  variables {
    access_points = {
      home = {
        posix_user = {
          uid = 1000
          gid = 1000
        }
        root_directory = {
          path = "/a/b/c/d/e"
        }
      }
    }
  }

  expect_failures = [var.access_points]
}

run "v10_path_forbidden_character" {
  command = plan

  variables {
    access_points = {
      home = {
        posix_user = {
          uid = 1000
          gid = 1000
        }
        root_directory = {
          path = "/data;rm"
        }
      }
    }
  }

  expect_failures = [var.access_points]
}

run "v10_path_dot_component" {
  command = plan

  variables {
    access_points = {
      home = {
        posix_user = {
          uid = 1000
          gid = 1000
        }
        root_directory = {
          path = "/data/.hidden"
        }
      }
    }
  }

  expect_failures = [var.access_points]
}

run "v10_path_trailing_slash" {
  command = plan

  variables {
    access_points = {
      home = {
        posix_user = {
          uid = 1000
          gid = 1000
        }
        root_directory = {
          path = "/data/"
        }
      }
    }
  }

  expect_failures = [var.access_points]
}

run "access_point_permissions_invalid" {
  command = plan

  variables {
    access_points = {
      home = {
        posix_user = {
          uid = 1000
          gid = 1000
        }
        root_directory = {
          path = "/home"
          creation_permissions = {
            owner_uid   = 1000
            owner_gid   = 1000
            permissions = "0899"
          }
        }
      }
    }
  }

  expect_failures = [var.access_points]
}

run "access_point_uid_out_of_range" {
  command = plan

  variables {
    access_points = {
      home = {
        posix_user = {
          uid = 4294967296
          gid = 1000
        }
      }
    }
  }

  expect_failures = [var.access_points]
}

run "access_point_gid_negative" {
  command = plan

  variables {
    access_points = {
      home = {
        posix_user = {
          uid = 1000
          gid = -1
        }
      }
    }
  }

  expect_failures = [var.access_points]
}

run "access_point_too_many_secondary_gids" {
  command = plan

  variables {
    access_points = {
      home = {
        posix_user = {
          uid            = 1000
          gid            = 1000
          secondary_gids = range(2000, 2017)
        }
      }
    }
  }

  expect_failures = [var.access_points]
}

run "access_point_key_invalid" {
  command = plan

  variables {
    access_points = {
      "home dir" = {
        posix_user = {
          uid = 1000
          gid = 1000
        }
      }
    }
  }

  expect_failures = [var.access_points]
}

run "access_point_name_tag_too_long" {
  command = plan

  variables {
    name = join("", [for i in range(225) : "a"])
    access_points = {
      (join("", [for i in range(30) : "k"])) = {
        posix_user = {
          uid = 1000
          gid = 1000
        }
      }
    }
  }

  expect_failures = [var.access_points]
}

# ---------------------------------------------------------------------------
# Synchronization (V8, V9)
# ---------------------------------------------------------------------------

run "sync_defaults" {
  command = apply

  variables {
    synchronization = {
      create = true
    }
  }

  assert {
    condition = alltrue([
      length(aws_s3files_synchronization_configuration.this) == 1,
      aws_s3files_synchronization_configuration.this["this"].file_system_id == "fs-0123456789abcdef0",
      [for rule in aws_s3files_synchronization_configuration.this["this"].import_data_rule : rule] == [
        {
          prefix         = ""
          size_less_than = 131072
          trigger        = "ON_DIRECTORY_FIRST_ACCESS"
        },
      ],
      [for rule in aws_s3files_synchronization_configuration.this["this"].expiration_data_rule : rule.days_after_last_access] == [30],
    ])
    error_message = "The default override must be one root rule (\"\", 131072 bytes, ON_DIRECTORY_FIRST_ACCESS) and 30 days."
  }
}

run "sync_custom" {
  command = apply

  variables {
    synchronization = {
      create = true
      import_rules = [
        {
          prefix         = ""
          size_less_than = 0
          trigger        = "ON_FILE_ACCESS"
        },
        {
          prefix         = "hot/"
          size_less_than = 10485760
        },
      ]
      expiration_days_after_last_access = 7
    }
  }

  assert {
    condition = alltrue([
      length(aws_s3files_synchronization_configuration.this["this"].import_data_rule) == 2,
      contains([for rule in aws_s3files_synchronization_configuration.this["this"].import_data_rule : rule.trigger if rule.prefix == "hot/"], "ON_DIRECTORY_FIRST_ACCESS"),
      [for rule in aws_s3files_synchronization_configuration.this["this"].expiration_data_rule : rule.days_after_last_access] == [7],
    ])
    error_message = "Custom rules and expiration must reach the synchronization configuration."
  }
}

run "v8_no_rules" {
  command = plan

  variables {
    synchronization = {
      create       = true
      import_rules = []
    }
  }

  expect_failures = [var.synchronization]
}

run "v8_eleven_rules" {
  command = plan

  variables {
    synchronization = {
      create = true
      import_rules = concat(
        [
          {
            prefix = ""
          },
        ],
        [
          for i in range(10) : {
            prefix = "p${i}/"
          }
        ],
      )
    }
  }

  expect_failures = [var.synchronization]
}

run "v8_no_root_rule" {
  command = plan

  variables {
    synchronization = {
      create = true
      import_rules = [
        {
          prefix = "hot/"
        },
      ]
    }
  }

  expect_failures = [var.synchronization]
}

run "v8_duplicate_prefix" {
  command = plan

  variables {
    synchronization = {
      create = true
      import_rules = [
        {
          prefix = ""
        },
        {
          prefix = "hot/"
        },
        {
          prefix = "hot/"
        },
      ]
    }
  }

  expect_failures = [var.synchronization]
}

run "v8_prefix_without_slash" {
  command = plan

  variables {
    synchronization = {
      create = true
      import_rules = [
        {
          prefix = ""
        },
        {
          prefix = "hot"
        },
      ]
    }
  }

  expect_failures = [var.synchronization]
}

run "v8_size_too_big" {
  command = plan

  variables {
    synchronization = {
      create = true
      import_rules = [
        {
          prefix         = ""
          size_less_than = 52673613135873
        },
      ]
    }
  }

  expect_failures = [var.synchronization]
}

run "v8_size_negative" {
  command = plan

  variables {
    synchronization = {
      create = true
      import_rules = [
        {
          prefix         = ""
          size_less_than = -1
        },
      ]
    }
  }

  expect_failures = [var.synchronization]
}

run "v8_trigger_invalid" {
  command = plan

  variables {
    synchronization = {
      create = true
      import_rules = [
        {
          prefix  = ""
          trigger = "ON_MOUNT"
        },
      ]
    }
  }

  expect_failures = [var.synchronization]
}

run "v9_expiration_zero" {
  command = plan

  variables {
    synchronization = {
      create                            = true
      expiration_days_after_last_access = 0
    }
  }

  expect_failures = [var.synchronization]
}

run "v9_expiration_too_long" {
  command = plan

  variables {
    synchronization = {
      create                            = true
      expiration_days_after_last_access = 366
    }
  }

  expect_failures = [var.synchronization]
}

run "v9_expiration_fraction" {
  command = plan

  variables {
    synchronization = {
      create                            = true
      expiration_days_after_last_access = 1.5
    }
  }

  expect_failures = [var.synchronization]
}

# ---------------------------------------------------------------------------
# B8 alarms (V15)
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
    condition     = keys(output.alarm_arns) == ["export_failures", "import_failures", "lost_and_found_files"]
    error_message = "create = true must yield exactly the three documented keys."
  }

  assert {
    condition = { for key, alarm in local.alarms : key => alarm.metric_name } == {
      export_failures      = "ExportFailures"
      import_failures      = "ImportFailures"
      lost_and_found_files = "LostAndFoundFiles"
    }
    error_message = "Each key must use its documented metric."
  }

  assert {
    condition = alltrue([
      for alarm in values(local.alarms) :
      alarm.namespace == "AWS/S3/Files" &&
      alarm.dimensions == {
        FileSystemId = "fs-0123456789abcdef0"
      } &&
      alarm.statistic == "Sum" &&
      alarm.period == 300 &&
      alarm.evaluation_periods == 1 &&
      alarm.comparison_operator == "GreaterThanOrEqualToThreshold" &&
      alarm.threshold == 1 &&
      alarm.treat_missing_data == "notBreaching" &&
      length(alarm.description) <= 1024
    ])
    error_message = "Every alarm must use AWS/S3/Files, FileSystemId, Sum, 300 s, 1 period, >= 1 and notBreaching."
  }
}

run "alarms_threshold_override" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
      thresholds = {
        lost_and_found_files = 10
      }
    }
  }

  assert {
    condition     = local.alarms.lost_and_found_files.threshold == 10 && local.alarms.export_failures.threshold == 1
    error_message = "A caller threshold must override only its key."
  }
}

run "alarms_disabled_key" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
      disabled      = ["lost_and_found_files"]
    }
  }

  assert {
    condition     = keys(output.alarm_arns) == ["export_failures", "import_failures"]
    error_message = "A disabled key must not create its alarm."
  }
}

run "v15_alarms_unknown_disabled_key" {
  command = plan

  variables {
    alarms = {
      create   = true
      disabled = ["pending_exports"]
    }
  }

  expect_failures = [var.alarms]
}

run "v15_alarms_unknown_threshold_key" {
  command = plan

  variables {
    alarms = {
      create = true
      thresholds = {
        export_age = 600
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
        export_failures = 0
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

# ---------------------------------------------------------------------------
# R4 status check: warns, does not block
# ---------------------------------------------------------------------------

run "status_misconfigured_warns" {
  command = apply

  # A fresh state, so the file system is created with the overridden status.
  state_key = "status"

  override_resource {
    target = aws_s3files_file_system.this
    values = {
      id             = "fs-0123456789abcdef0"
      arn            = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0"
      status         = "misconfigured"
      status_message = "The role cannot access the bucket."
    }
  }

  expect_failures = [check.file_system_status]

  assert {
    condition     = output.id == "fs-0123456789abcdef0" && length(aws_s3files_mount_target.this) == 1
    error_message = "A misconfigured file system must warn but still let the apply finish."
  }
}
