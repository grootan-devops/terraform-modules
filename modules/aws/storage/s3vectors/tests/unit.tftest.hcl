mock_provider "aws" {
  mock_resource "aws_s3vectors_vector_bucket" {
    defaults = {
      vector_bucket_arn = "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs"
    }
  }

  mock_resource "aws_s3vectors_index" {
    defaults = {
      index_arn = "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs/index/mock"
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
  name        = "docs"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
}

# ---------------------------------------------------------------------------
# B1 defaults
# ---------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_s3vectors_vector_bucket.this.vector_bucket_name == "shop-dev-docs"
    error_message = "The vector bucket name must be <application>-<environment>-<name>."
  }

  assert {
    condition = aws_s3vectors_vector_bucket.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-docs"
      ManagedBy   = "Terraform"
    })
    error_message = "The vector bucket must carry exactly the four governance tags."
  }

  assert {
    condition = aws_s3vectors_vector_bucket.this.encryption_configuration == tolist([
      {
        sse_type    = "aws:kms"
        kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      },
    ])
    error_message = "The vector bucket must be encrypted with aws:kms and the caller's key."
  }

  assert {
    condition     = aws_s3vectors_vector_bucket.this.force_destroy == false
    error_message = "force_destroy must default to false."
  }

  assert {
    condition     = length(aws_s3vectors_index.this) == 0
    error_message = "No index is created by default."
  }

  assert {
    condition     = aws_s3vectors_vector_bucket_policy.this.vector_bucket_arn == aws_s3vectors_vector_bucket.this.vector_bucket_arn
    error_message = "The bucket policy must attach to this vector bucket."
  }

  assert {
    condition     = jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Version == "2012-10-17"
    error_message = "The bucket policy must set Version 2012-10-17."
  }

  assert {
    condition     = length(jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement) == 1
    error_message = "With no integrations the bucket policy must hold only the TLS deny."
  }

  assert {
    condition = jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement[0] == {
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3vectors:*"
      Resource = [
        "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs",
        "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs/index/*",
      ]
      Condition = {
        Bool = {
          "aws:SecureTransport" = "false"
        }
      }
    }
    error_message = "The TLS-only deny statement must be present and exact."
  }

  assert {
    condition = alltrue([
      output.id == "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs",
      output.arn == "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs",
      output.name == "shop-dev-docs",
      output.kms_key_arn == var.kms_key_arn,
      output.index_arns == {},
      output.reader_policy_json == null,
      output.writer_policy_json == null,
    ])
    error_message = "Outputs must match spec section 4 with no indexes."
  }
}

# ---------------------------------------------------------------------------
# B2, B3 tags
# ---------------------------------------------------------------------------

run "caller_tags" {
  command = plan

  variables {
    tags = {
      Team = "search"
    }
    indexes = {
      docs = {
        dimension       = 1024
        distance_metric = "cosine"
      }
    }
  }

  assert {
    condition     = aws_s3vectors_vector_bucket.this.tags["Team"] == "search" && length(aws_s3vectors_vector_bucket.this.tags) == 5
    error_message = "Caller tags must be kept next to the governance tags on the bucket."
  }

  assert {
    condition     = aws_s3vectors_index.this["docs"].tags["Team"] == "search" && length(aws_s3vectors_index.this["docs"].tags) == 5
    error_message = "Caller tags must be kept next to the governance tags on each index."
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
    indexes = {
      docs = {
        dimension       = 1024
        distance_metric = "cosine"
      }
    }
  }

  assert {
    condition = aws_s3vectors_vector_bucket.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-docs"
      ManagedBy   = "Terraform"
    })
    error_message = "Governance tags must win over caller tags on the bucket."
  }

  assert {
    condition = aws_s3vectors_index.this["docs"].tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-docs-docs"
      ManagedBy   = "Terraform"
    })
    error_message = "Governance tags must win over caller tags on each index, with Name <rendered>-<key>."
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
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_s3vectors_vector_bucket.this.vector_bucket_name == "shop-prod-docs" && aws_s3vectors_vector_bucket.this.tags["Environment"] == "prod"
    error_message = "prod must change only the labels."
  }

  assert {
    condition = alltrue([
      aws_s3vectors_vector_bucket.this.force_destroy == false,
      aws_s3vectors_vector_bucket.this.encryption_configuration[0].sse_type == "aws:kms",
      length(jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement) == 1,
      length(aws_s3vectors_index.this) == 0,
    ])
    error_message = "prod must use the same settings as dev."
  }
}

# ---------------------------------------------------------------------------
# Identity inputs and B5 long names (V1: validated, not hashed)
# ---------------------------------------------------------------------------

run "application_invalid_characters" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "name_invalid_characters" {
  command = plan

  variables {
    name = "docs_v1"
  }

  expect_failures = [var.name]
}

run "name_trailing_hyphen" {
  command = plan

  variables {
    name = "docs-"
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
    condition     = length(aws_s3vectors_vector_bucket.this.vector_bucket_name) == 63
    error_message = "A 63-character rendered name must pass."
  }
}

# ---------------------------------------------------------------------------
# B6 KMS key (standard 03 section 3.3). A null kms_key_arn is rejected by
# nullable = false before validation runs, so expect_failures cannot catch it.
# ---------------------------------------------------------------------------

run "kms_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-dev-docs"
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

  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_region" {
  command = plan

  override_data {
    target = data.aws_region.current
    values = {
      region = "eu-west-1"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# ---------------------------------------------------------------------------
# Indexes (V2 to V5, R8)
# ---------------------------------------------------------------------------

run "indexes" {
  command = apply

  variables {
    indexes = {
      docs = {
        dimension                    = 1024
        distance_metric              = "cosine"
        non_filterable_metadata_keys = ["source_text", "source_url"]
      }
      "images.v2" = {
        dimension       = 512
        distance_metric = "euclidean"
      }
    }
  }

  override_resource {
    target = aws_s3vectors_index.this["docs"]
    values = {
      index_arn = "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs/index/docs"
    }
  }

  override_resource {
    target = aws_s3vectors_index.this["images.v2"]
    values = {
      index_arn = "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs/index/images.v2"
    }
  }

  assert {
    condition     = aws_s3vectors_index.this["docs"].index_name == "docs" && aws_s3vectors_index.this["images.v2"].index_name == "images.v2"
    error_message = "The index name must equal the map key."
  }

  assert {
    condition     = alltrue([for index in aws_s3vectors_index.this : index.vector_bucket_name == "shop-dev-docs" && index.data_type == "float32"])
    error_message = "Every index must be in this bucket with data_type float32."
  }

  assert {
    condition     = aws_s3vectors_index.this["docs"].dimension == 1024 && aws_s3vectors_index.this["docs"].distance_metric == "cosine"
    error_message = "Index fields must pass through."
  }

  assert {
    condition = alltrue([
      for index in aws_s3vectors_index.this : index.encryption_configuration == tolist([
        {
          sse_type    = "aws:kms"
          kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
        },
      ])
    ])
    error_message = "Every index must set aws:kms with the caller's key explicitly (never AES256)."
  }

  assert {
    condition     = toset(aws_s3vectors_index.this["docs"].metadata_configuration[0].non_filterable_metadata_keys) == toset(["source_text", "source_url"])
    error_message = "non_filterable_metadata_keys must pass through."
  }

  assert {
    condition     = length(aws_s3vectors_index.this["images.v2"].metadata_configuration) == 0
    error_message = "An empty non_filterable_metadata_keys set must omit metadata_configuration."
  }

  assert {
    condition = output.index_arns == {
      docs        = "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs/index/docs"
      "images.v2" = "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs/index/images.v2"
    }
    error_message = "index_arns must map each index name to its ARN."
  }

  assert {
    condition     = output.reader_policy_json != null && output.writer_policy_json != null
    error_message = "Reader and writer policy JSON must be built when indexes exist."
  }
}

run "index_name_uppercase" {
  command = plan

  variables {
    indexes = {
      Docs = {
        dimension       = 1024
        distance_metric = "cosine"
      }
    }
  }

  expect_failures = [var.indexes]
}

run "index_name_too_short" {
  command = plan

  variables {
    indexes = {
      ab = {
        dimension       = 1024
        distance_metric = "cosine"
      }
    }
  }

  expect_failures = [var.indexes]
}

run "index_name_trailing_dot" {
  command = plan

  variables {
    indexes = {
      "docs." = {
        dimension       = 1024
        distance_metric = "cosine"
      }
    }
  }

  expect_failures = [var.indexes]
}

run "index_dimension_zero" {
  command = plan

  variables {
    indexes = {
      docs = {
        dimension       = 0
        distance_metric = "cosine"
      }
    }
  }

  expect_failures = [var.indexes]
}

run "index_dimension_too_large" {
  command = plan

  variables {
    indexes = {
      docs = {
        dimension       = 4097
        distance_metric = "cosine"
      }
    }
  }

  expect_failures = [var.indexes]
}

run "index_dimension_fraction" {
  command = plan

  variables {
    indexes = {
      docs = {
        dimension       = 1.5
        distance_metric = "cosine"
      }
    }
  }

  expect_failures = [var.indexes]
}

run "index_dimension_boundary" {
  command = plan

  variables {
    indexes = {
      low = {
        dimension       = 1
        distance_metric = "cosine"
      }
      high = {
        dimension       = 4096
        distance_metric = "euclidean"
      }
    }
  }

  assert {
    condition     = aws_s3vectors_index.this["low"].dimension == 1 && aws_s3vectors_index.this["high"].dimension == 4096
    error_message = "Dimensions 1 and 4096 must pass."
  }
}

run "index_distance_metric_invalid" {
  command = plan

  variables {
    indexes = {
      docs = {
        dimension       = 1024
        distance_metric = "dotproduct"
      }
    }
  }

  expect_failures = [var.indexes]
}

run "index_data_type_invalid" {
  command = plan

  variables {
    indexes = {
      docs = {
        dimension       = 1024
        distance_metric = "cosine"
        data_type       = "float16"
      }
    }
  }

  expect_failures = [var.indexes]
}

run "index_too_many_metadata_keys" {
  command = plan

  variables {
    indexes = {
      docs = {
        dimension                    = 1024
        distance_metric              = "cosine"
        non_filterable_metadata_keys = [for i in range(11) : "key${i}"]
      }
    }
  }

  expect_failures = [var.indexes]
}

run "index_metadata_key_too_long" {
  command = plan

  variables {
    indexes = {
      docs = {
        dimension                    = 1024
        distance_metric              = "cosine"
        non_filterable_metadata_keys = [join("", [for i in range(64) : "k"])]
      }
    }
  }

  expect_failures = [var.indexes]
}

run "index_metadata_key_empty" {
  command = plan

  variables {
    indexes = {
      docs = {
        dimension                    = 1024
        distance_metric              = "cosine"
        non_filterable_metadata_keys = [""]
      }
    }
  }

  expect_failures = [var.indexes]
}

# ---------------------------------------------------------------------------
# B7 integration contracts (readers, writers, bucket_policy_statements)
# ---------------------------------------------------------------------------

run "readers_and_writers" {
  command = apply

  variables {
    indexes = {
      docs = {
        dimension       = 1024
        distance_metric = "cosine"
      }
    }
    readers = {
      search = "arn:aws:iam::111122223333:role/shop-dev-search"
    }
    writers = {
      ingest = "arn:aws:iam::111122223333:role/shop-dev-ingest"
    }
  }

  assert {
    condition = jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement[1] == {
      Sid    = "ReaderRoles"
      Effect = "Allow"
      Principal = {
        AWS = ["arn:aws:iam::111122223333:role/shop-dev-search"]
      }
      Action = [
        "s3vectors:ListIndexes",
        "s3vectors:GetIndex",
        "s3vectors:GetVectors",
        "s3vectors:ListVectors",
        "s3vectors:QueryVectors",
      ]
      Resource = [
        "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs",
        "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs/index/docs",
      ]
    }
    error_message = "The ReaderRoles statement must be exact."
  }

  assert {
    condition = jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement[2] == {
      Sid    = "WriterRoles"
      Effect = "Allow"
      Principal = {
        AWS = ["arn:aws:iam::111122223333:role/shop-dev-ingest"]
      }
      Action = [
        "s3vectors:DeleteVectors",
        "s3vectors:PutVectors",
      ]
      Resource = [
        "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs/index/docs",
      ]
    }
    error_message = "The WriterRoles statement must be exact."
  }

  assert {
    condition = jsondecode(output.reader_policy_json) == {
      Version = "2012-10-17"
      Statement = [
        {
          Sid      = "ReadVectorIndexes"
          Effect   = "Allow"
          Action   = ["s3vectors:GetIndex", "s3vectors:GetVectors", "s3vectors:ListVectors", "s3vectors:QueryVectors"]
          Resource = ["arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs/index/docs"]
        },
        {
          Sid      = "ListVectorIndexes"
          Effect   = "Allow"
          Action   = ["s3vectors:ListIndexes"]
          Resource = "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs"
        },
        {
          Sid      = "DecryptVectorData"
          Effect   = "Allow"
          Action   = ["kms:Decrypt"]
          Resource = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
        },
      ]
    }
    error_message = "reader_policy_json must be exact."
  }

  assert {
    condition = jsondecode(output.writer_policy_json) == {
      Version = "2012-10-17"
      Statement = [
        {
          Sid      = "WriteVectorIndexes"
          Effect   = "Allow"
          Action   = ["s3vectors:DeleteVectors", "s3vectors:PutVectors"]
          Resource = ["arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs/index/docs"]
        },
        {
          Sid      = "DecryptVectorData"
          Effect   = "Allow"
          Action   = ["kms:Decrypt"]
          Resource = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
        },
      ]
    }
    error_message = "writer_policy_json must be exact."
  }

  assert {
    condition = alltrue(flatten([
      for document in [aws_s3vectors_vector_bucket_policy.this.policy, output.reader_policy_json, output.writer_policy_json] : [
        for statement in jsondecode(document).Statement : statement.Sid == "DenyInsecureTransport" || (
          !anytrue([for action in flatten([statement.Action]) : endswith(action, "*")]) &&
          !anytrue([for resource in flatten([statement.Resource]) : resource == "*"])
        )
      ]
    ]))
    error_message = "No statement except the TLS deny may use a * action or a * resource."
  }
}

run "readers_wrong_type" {
  command = plan

  variables {
    indexes = {
      docs = {
        dimension       = 1024
        distance_metric = "cosine"
      }
    }
    readers = {
      search = "arn:aws:sns:us-east-1:111122223333:shop-dev-search"
    }
  }

  expect_failures = [var.readers]
}

run "writers_wrong_type" {
  command = plan

  variables {
    indexes = {
      docs = {
        dimension       = 1024
        distance_metric = "cosine"
      }
    }
    writers = {
      ingest = "arn:aws:iam::111122223333:user/ingest"
    }
  }

  expect_failures = [var.writers]
}

run "readers_key_invalid" {
  command = plan

  variables {
    indexes = {
      docs = {
        dimension       = 1024
        distance_metric = "cosine"
      }
    }
    readers = {
      "search-role" = "arn:aws:iam::111122223333:role/shop-dev-search"
    }
  }

  expect_failures = [var.readers]
}

run "writers_key_invalid" {
  command = plan

  variables {
    indexes = {
      docs = {
        dimension       = 1024
        distance_metric = "cosine"
      }
    }
    writers = {
      "1ingest" = "arn:aws:iam::111122223333:role/shop-dev-ingest"
    }
  }

  expect_failures = [var.writers]
}

run "readers_without_indexes" {
  command = plan

  variables {
    readers = {
      search = "arn:aws:iam::111122223333:role/shop-dev-search"
    }
  }

  expect_failures = [var.readers]
}

run "writers_without_indexes" {
  command = plan

  variables {
    writers = {
      ingest = "arn:aws:iam::111122223333:role/shop-dev-ingest"
    }
  }

  expect_failures = [var.writers]
}

run "bucket_policy_statement" {
  command = plan

  variables {
    bucket_policy_statements = {
      AuditRead = {
        actions = ["s3vectors:GetVectorBucket", "s3vectors:ListIndexes"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"]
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
    }
  }

  assert {
    condition = jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement[1] == {
      Sid    = "AuditRead"
      Effect = "Allow"
      Principal = {
        AWS = ["arn:aws:iam::111122223333:role/shop-dev-audit"]
      }
      Action = ["s3vectors:GetVectorBucket", "s3vectors:ListIndexes"]
      Resource = [
        "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs",
        "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-docs/index/*",
      ]
      Condition = {
        StringEquals = {
          "aws:PrincipalAccount" = ["111122223333"]
        }
      }
    }
    error_message = "A caller statement must render with its Sid, principals, actions, the bucket resources and its conditions."
  }

  assert {
    condition     = jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement[0].Sid == "DenyInsecureTransport"
    error_message = "The TLS deny must stay first when caller statements are added."
  }
}

run "bucket_policy_statement_reserved_key" {
  command = plan

  variables {
    bucket_policy_statements = {
      ReaderRoles = {
        actions = ["s3vectors:GetVectorBucket"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"]
          },
        ]
      }
    }
  }

  expect_failures = [var.bucket_policy_statements]
}

run "bucket_policy_statement_key_invalid" {
  command = plan

  variables {
    bucket_policy_statements = {
      "audit-read" = {
        actions = ["s3vectors:GetVectorBucket"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"]
          },
        ]
      }
    }
  }

  expect_failures = [var.bucket_policy_statements]
}

run "bucket_policy_statement_effect_invalid" {
  command = plan

  variables {
    bucket_policy_statements = {
      AuditRead = {
        effect  = "allow"
        actions = ["s3vectors:GetVectorBucket"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"]
          },
        ]
      }
    }
  }

  expect_failures = [var.bucket_policy_statements]
}

run "bucket_policy_statement_no_actions" {
  command = plan

  variables {
    bucket_policy_statements = {
      AuditRead = {
        actions = []
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"]
          },
        ]
      }
    }
  }

  expect_failures = [var.bucket_policy_statements]
}

run "bucket_policy_statement_wildcard_action" {
  command = plan

  variables {
    bucket_policy_statements = {
      AuditRead = {
        actions = ["s3vectors:*"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"]
          },
        ]
      }
    }
  }

  expect_failures = [var.bucket_policy_statements]
}

run "bucket_policy_statement_star_action" {
  command = plan

  variables {
    bucket_policy_statements = {
      AuditRead = {
        actions = ["*"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"]
          },
        ]
      }
    }
  }

  expect_failures = [var.bucket_policy_statements]
}

run "bucket_policy_statement_principal_type_invalid" {
  command = plan

  variables {
    bucket_policy_statements = {
      AuditRead = {
        actions = ["s3vectors:GetVectorBucket"]
        principals = [
          {
            type        = "Role"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"]
          },
        ]
      }
    }
  }

  expect_failures = [var.bucket_policy_statements]
}

run "bucket_policy_statement_star_principal" {
  command = plan

  variables {
    bucket_policy_statements = {
      PublicRead = {
        actions = ["s3vectors:QueryVectors"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["*"]
          },
        ]
      }
    }
  }

  expect_failures = [var.bucket_policy_statements]
}

run "bucket_policy_statement_no_principal" {
  command = plan

  variables {
    bucket_policy_statements = {
      AuditRead = {
        actions = ["s3vectors:GetVectorBucket"]
        principals = [
          {
            type        = "AWS"
            identifiers = []
          },
        ]
      }
    }
  }

  expect_failures = [var.bucket_policy_statements]
}

run "bucket_policy_statement_duplicate_condition" {
  command = plan

  variables {
    bucket_policy_statements = {
      AuditRead = {
        actions = ["s3vectors:GetVectorBucket"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"]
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

  expect_failures = [var.bucket_policy_statements]
}

# ---------------------------------------------------------------------------
# vector_bucket settings
# ---------------------------------------------------------------------------

run "force_destroy_on" {
  command = plan

  variables {
    vector_bucket = {
      force_destroy = true
    }
  }

  assert {
    condition     = aws_s3vectors_vector_bucket.this.force_destroy == true
    error_message = "vector_bucket.force_destroy must pass through."
  }
}
