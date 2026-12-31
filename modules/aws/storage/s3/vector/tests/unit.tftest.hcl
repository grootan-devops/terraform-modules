variables {
  application = "shop"
  environment = "dev"
  name        = "knowledge"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_s3vectors_vector_bucket" {
    defaults = { vector_bucket_arn = "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-knowledge" }
  }
}
run "defaults" {
  command = apply

  assert {
    condition     = aws_s3vectors_vector_bucket.this.vector_bucket_name == "shop-dev-knowledge" && aws_s3vectors_vector_bucket.this.force_destroy == false
    error_message = "The bucket must have the rendered name and keep force_destroy off."
  }

  assert {
    condition     = aws_s3vectors_vector_bucket.this.encryption_configuration[0].sse_type == "aws:kms" && aws_s3vectors_vector_bucket.this.encryption_configuration[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "The bucket must use your key."
  }

  assert {
    condition     = aws_s3vectors_vector_bucket.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-knowledge", ManagedBy = "Terraform" })
    error_message = "The bucket must have the governance tags."
  }

  assert {
    condition     = length(aws_s3vectors_index.this) == 0 && length(output.index_arns) == 0 && toset(keys(data.aws_kms_key.this)) == toset(["bucket"])
    error_message = "No index, and only the key of the bucket is checked."
  }

  assert {
    condition     = jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement == [{ Sid = "DenyInsecureTransport", Effect = "Deny", Principal = "*", Action = "s3vectors:*", Resource = ["arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-knowledge", "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-knowledge/index/*"], Condition = { Bool = { "aws:SecureTransport" = "false" } } }]
    error_message = "By default the bucket policy only denies calls without TLS: no other account has access."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "ReadVectors", Effect = "Allow", Action = ["s3vectors:GetIndex", "s3vectors:GetVectors", "s3vectors:ListVectors", "s3vectors:QueryVectors"], Resource = ["arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-knowledge/index/*"] }, { Sid = "DecryptToRead", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"] }] }
    error_message = "Without indexes the reader policy covers every index of this bucket."
  }

  assert {
    condition     = jsondecode(output.writer_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "WriteVectors", Effect = "Allow", Action = ["s3vectors:DeleteVectors", "s3vectors:GetIndex", "s3vectors:PutVectors"], Resource = ["arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-knowledge/index/*"] }, { Sid = "DecryptToWrite", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"] }] }
    error_message = "The writer policy puts and deletes, and decrypts."
  }

  assert {
    condition     = output.arn == aws_s3vectors_vector_bucket.this.vector_bucket_arn && output.name == "shop-dev-knowledge"
    error_message = "The outputs must name the bucket."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null

    indexes = {
      documents = { dimension = 1024, distance_metric = "cosine" }
    }
  }

  assert {
    condition     = aws_s3vectors_vector_bucket.this.encryption_configuration[0].sse_type == "AES256" && aws_s3vectors_index.this["documents"].encryption_configuration[0].sse_type == "AES256"
    error_message = "Bucket and index must use the key of S3."
  }

  assert {
    condition     = length(data.aws_kms_key.this) == 0
    error_message = "No key is read."
  }

  assert {
    condition     = length(jsondecode(output.reader_policy_json).Statement) == 1 && length(jsondecode(output.writer_policy_json).Statement) == 1
    error_message = "No KMS statement without your key."
  }
}

run "indexes" {
  command = apply

  variables {
    tags          = { Team = "search", Name = "mine" }
    force_destroy = true

    indexes = {
      documents = {
        dimension       = 1024
        distance_metric = "cosine"
        for_bedrock     = true
      }
      products = {
        dimension                    = 512
        distance_metric              = "euclidean"
        non_filterable_metadata_keys = ["image_url", "description"]
      }
      plain = {
        dimension       = 3
        distance_metric = "cosine"
        data_type       = "float32"
      }
    }
  }

  assert {
    condition     = aws_s3vectors_vector_bucket.this.force_destroy == true && aws_s3vectors_vector_bucket.this.tags.Name == "shop-dev-knowledge" && aws_s3vectors_vector_bucket.this.tags.Team == "search"
    error_message = "force_destroy and tags must reach the bucket, and the governance tags win."
  }

  assert {
    condition     = alltrue([for key, index in aws_s3vectors_index.this : index.index_name == key && index.vector_bucket_name == "shop-dev-knowledge" && index.data_type == "float32"]) && length(aws_s3vectors_index.this) == 3
    error_message = "One index per key, in this bucket."
  }

  assert {
    condition     = aws_s3vectors_index.this["documents"].dimension == 1024 && aws_s3vectors_index.this["documents"].distance_metric == "cosine" && aws_s3vectors_index.this["products"].dimension == 512 && aws_s3vectors_index.this["products"].distance_metric == "euclidean"
    error_message = "Dimension and metric must reach the index."
  }

  assert {
    condition     = aws_s3vectors_index.this["documents"].metadata_configuration[0].non_filterable_metadata_keys == toset(["AMAZON_BEDROCK_METADATA", "AMAZON_BEDROCK_TEXT"])
    error_message = "for_bedrock must set the two keys of Bedrock."
  }

  assert {
    condition     = aws_s3vectors_index.this["products"].metadata_configuration[0].non_filterable_metadata_keys == toset(["description", "image_url"]) && length(aws_s3vectors_index.this["plain"].metadata_configuration) == 0
    error_message = "Own keys must reach the index, and an index without keys has no block."
  }

  assert {
    condition     = alltrue([for index in aws_s3vectors_index.this : index.encryption_configuration[0].sse_type == "aws:kms" && index.encryption_configuration[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"])
    error_message = "Every index must take the encryption of the bucket."
  }

  assert {
    condition     = aws_s3vectors_index.this["products"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-knowledge-products", ManagedBy = "Terraform", Team = "search" })
    error_message = "An index has its own Name tag."
  }

  assert {
    condition     = output.index_arns == tomap({ documents = aws_s3vectors_index.this["documents"].index_arn, plain = aws_s3vectors_index.this["plain"].index_arn, products = aws_s3vectors_index.this["products"].index_arn })
    error_message = "index_arns must be keyed like indexes."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json).Statement[0].Resource == [for key in ["documents", "plain", "products"] : aws_s3vectors_index.this[key].index_arn] && jsondecode(output.writer_policy_json).Statement[0].Resource == jsondecode(output.reader_policy_json).Statement[0].Resource
    error_message = "With indexes the policies name exactly their ARNs."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json).Statement[1].Resource == ["arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"]
    error_message = "The same key is listed once."
  }
}

run "index_encryption" {
  command = apply

  variables {
    indexes = {
      shared = { dimension = 4, distance_metric = "cosine" }
      owned = {
        dimension       = 4
        distance_metric = "cosine"
        encryption      = "customer_key"
        kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      }
      sse-s3 = {
        dimension       = 4
        distance_metric = "cosine"
        encryption      = "aws_key"
      }
    }
  }

  assert {
    condition     = aws_s3vectors_index.this["owned"].encryption_configuration[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-2222-4333-8444-555555555555" && aws_s3vectors_index.this["owned"].encryption_configuration[0].sse_type == "aws:kms"
    error_message = "An index can have its own key."
  }

  assert {
    condition     = aws_s3vectors_index.this["sse-s3"].encryption_configuration[0].sse_type == "AES256" && aws_s3vectors_index.this["shared"].encryption_configuration[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "An index can use the key of S3, and the others follow the bucket."
  }

  assert {
    condition     = toset(keys(data.aws_kms_key.this)) == toset(["bucket", "index/owned"])
    error_message = "Each of your keys is checked."
  }

  assert {
    condition     = jsondecode(output.writer_policy_json).Statement[1].Resource == ["arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", "arn:aws:kms:us-east-1:111122223333:key/11111111-2222-4333-8444-555555555555"]
    error_message = "The policies must decrypt with both keys."
  }
}

run "own_key_in_an_aws_key_bucket" {
  command = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null

    indexes = {
      owned = {
        dimension       = 4
        distance_metric = "cosine"
        encryption      = "customer_key"
        kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      }
    }
  }

  assert {
    condition     = aws_s3vectors_vector_bucket.this.encryption_configuration[0].sse_type == "AES256" && aws_s3vectors_index.this["owned"].encryption_configuration[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-2222-4333-8444-555555555555"
    error_message = "An index can use your key in a bucket with the key of S3."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json).Statement[1].Resource == ["arn:aws:kms:us-east-1:111122223333:key/11111111-2222-4333-8444-555555555555"]
    error_message = "Only the key of the index is needed."
  }
}

run "on" {
  command   = apply
  state_key = "toggle"

  variables {
    indexes = {
      documents = { dimension = 1024, distance_metric = "cosine" }
      products  = { dimension = 512, distance_metric = "cosine" }
    }

    policy_statements = {
      PartnerSearch = {
        principals = ["arn:aws:iam::444455556666:role/partner-search"]
        actions    = ["s3vectors:QueryVectors", "s3vectors:GetVectors"]
        indexes    = ["products"]
        conditions = [
          { test = "StringEquals", variable = "aws:PrincipalAccount", values = ["444455556666"] },
        ]
      }
      WholeAccount = {
        principals = ["arn:aws:iam::444455556666:root"]
        actions    = ["s3vectors:ListIndexes"]
      }
    }
  }

  assert {
    condition     = jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement[1] == { Sid = "PartnerSearch", Effect = "Allow", Principal = { AWS = ["arn:aws:iam::444455556666:role/partner-search"] }, Action = ["s3vectors:QueryVectors", "s3vectors:GetVectors"], Resource = ["arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-knowledge", "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-knowledge/index/products"], Condition = { StringEquals = { "aws:PrincipalAccount" = ["444455556666"] } } }
    error_message = "A statement names exactly the principals, actions, indexes and conditions given."
  }

  assert {
    condition     = jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement[2] == { Sid = "WholeAccount", Effect = "Allow", Principal = { AWS = ["arn:aws:iam::444455556666:root"] }, Action = ["s3vectors:ListIndexes"], Resource = ["arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-knowledge", "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-knowledge/index/*"] }
    error_message = "Without indexes a statement covers the bucket and every index."
  }

  assert {
    condition     = jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement[0].Effect == "Deny" && length(jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement) == 3
    error_message = "The TLS deny stays."
  }
}

run "off" {
  command   = apply
  state_key = "toggle"

  variables {
    indexes = {
      documents = { dimension = 1024, distance_metric = "cosine" }
    }
  }

  assert {
    condition     = toset(keys(aws_s3vectors_index.this)) == toset(["documents"]) && length(jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement) == 1
    error_message = "A removed key removes its index, and removed statements leave only the TLS deny."
  }

  assert {
    condition     = aws_s3vectors_vector_bucket.this.vector_bucket_name == "shop-dev-knowledge"
    error_message = "The bucket stays."
  }
}

run "null_inputs" {
  command = apply

  variables {
    tags              = null
    encryption        = null
    force_destroy     = null
    policy_statements = null

    indexes = {
      documents = {
        dimension                    = 1024
        distance_metric              = "cosine"
        data_type                    = null
        for_bedrock                  = null
        non_filterable_metadata_keys = null
        encryption                   = null
        kms_key_arn                  = null
      }
    }
  }

  assert {
    condition     = aws_s3vectors_vector_bucket.this.force_destroy == false && aws_s3vectors_vector_bucket.this.encryption_configuration[0].sse_type == "aws:kms" && length(aws_s3vectors_vector_bucket.this.tags) == 4
    error_message = "null must behave as not set."
  }

  assert {
    condition     = aws_s3vectors_index.this["documents"].data_type == "float32" && length(aws_s3vectors_index.this["documents"].metadata_configuration) == 0
    error_message = "null fields of an index must take their defaults."
  }
}

run "null_indexes" {
  command = apply

  variables {
    indexes = null
  }

  assert {
    condition     = length(aws_s3vectors_index.this) == 0
    error_message = "null indexes create none."
  }
}

run "null_statement_fields" {
  command = apply

  variables {
    policy_statements = {
      Other = {
        principals = ["arn:aws:iam::444455556666:user/analyst"]
        actions    = ["s3vectors:ListIndexes"]
        indexes    = null
        conditions = null
      }
    }
  }

  assert {
    condition     = jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement[1].Resource == ["arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-knowledge", "arn:aws:s3vectors:us-east-1:111122223333:bucket/shop-dev-knowledge/index/*"] && !contains(keys(jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement[1]), "Condition")
    error_message = "null fields of a statement take their defaults."
  }
}

run "limits" {
  command = apply

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

    indexes = {
      abc                                                               = { dimension = 1, distance_metric = "cosine" }
      "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb" = { dimension = 4096, distance_metric = "euclidean", non_filterable_metadata_keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkk"] }
      "a.b-c"                                                           = { dimension = 2, distance_metric = "cosine", for_bedrock = true, non_filterable_metadata_keys = ["1", "2", "3", "4", "5", "6", "7", "8", "AMAZON_BEDROCK_TEXT"] }
    }
  }

  assert {
    condition     = length(aws_s3vectors_vector_bucket.this.vector_bucket_name) == 63 && length(aws_s3vectors_index.this) == 3
    error_message = "The highest and lowest values are accepted."
  }

  assert {
    condition     = length(aws_s3vectors_index.this["a.b-c"].metadata_configuration[0].non_filterable_metadata_keys) == 10
    error_message = "A key that for_bedrock also adds counts once."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  override_resource {
    target = aws_s3vectors_vector_bucket.this
    values = { vector_bucket_arn = "arn:aws-cn:s3vectors:cn-north-1:111122223333:bucket/shop-dev-knowledge" }
  }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

    indexes = {
      documents = { dimension = 4, distance_metric = "cosine" }
    }
  }

  assert {
    condition     = startswith(jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement[0].Resource[1], "arn:aws-cn:s3vectors:cn-north-1:")
    error_message = "ARNs come from the bucket, so another partition works."
  }
}

run "application_uppercase" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "application_starts_with_hyphen" {
  command = plan

  variables {
    application = "-shop"
  }

  expect_failures = [var.application]
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_underscore" {
  command = plan

  variables {
    name = "my_vectors"
  }

  expect_failures = [var.name]
}

run "name_ends_with_hyphen" {
  command = plan

  variables {
    name = "vectors-"
  }

  expect_failures = [var.name]
}

run "name_too_long" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "too_many_tags" {
  command = plan

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tag_key_invalid" {
  command = plan

  variables {
    tags = { "a#b" = "v" }
  }

  expect_failures = [var.tags]
}

run "tag_key_aws" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "tag_value_null" {
  command = plan

  variables {
    tags = { a = null }
  }

  expect_failures = [var.tags]
}

run "encryption_off" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "key_missing" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_alias" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/mine"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_id" {
  command = plan

  variables {
    kms_key_arn = "11111111-1111-1111-1111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "index_name_short" {
  command = plan

  variables {
    indexes = {
      "ab" = { dimension = 4, distance_metric = "cosine" }
    }
  }

  expect_failures = [var.indexes]
}

run "index_name_uppercase" {
  command = plan

  variables {
    indexes = {
      "Documents" = { dimension = 4, distance_metric = "cosine" }
    }
  }

  expect_failures = [var.indexes]
}

run "index_name_long" {
  command = plan

  variables {
    indexes = {
      "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" = { dimension = 4, distance_metric = "cosine" }
    }
  }

  expect_failures = [var.indexes]
}

run "index_null" {
  command = plan

  variables {
    indexes = {
      "documents" = null
    }
  }

  expect_failures = [var.indexes]
}

run "dimension_zero" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = 0, distance_metric = "cosine" }
    }
  }

  expect_failures = [var.indexes]
}

run "dimension_too_big" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = 4097, distance_metric = "cosine" }
    }
  }

  expect_failures = [var.indexes]
}

run "dimension_fraction" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = 1.5, distance_metric = "cosine" }
    }
  }

  expect_failures = [var.indexes]
}

run "dimension_null" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = null, distance_metric = "cosine" }
    }
  }

  expect_failures = [var.indexes]
}

run "metric_unknown" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = 4, distance_metric = "dot" }
    }
  }

  expect_failures = [var.indexes]
}

run "metric_null" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = 4, distance_metric = null }
    }
  }

  expect_failures = [var.indexes]
}

run "data_type_binary" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = 4, distance_metric = "cosine", data_type = "binary" }
    }
  }

  expect_failures = [var.indexes]
}

run "metadata_key_empty" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = 4, distance_metric = "cosine", non_filterable_metadata_keys = [""] }
    }
  }

  expect_failures = [var.indexes]
}

run "metadata_key_long" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = 4, distance_metric = "cosine", non_filterable_metadata_keys = ["kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkk"] }
    }
  }

  expect_failures = [var.indexes]
}

run "metadata_keys_eleven" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = 4, distance_metric = "cosine", non_filterable_metadata_keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11"] }
    }
  }

  expect_failures = [var.indexes]
}

run "metadata_keys_nine_and_bedrock" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = 4, distance_metric = "cosine", for_bedrock = true, non_filterable_metadata_keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9"] }
    }
  }

  expect_failures = [var.indexes]
}

run "index_encryption_off" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = 4, distance_metric = "cosine", encryption = "off" }
    }
  }

  expect_failures = [var.indexes]
}

run "index_key_missing" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = 4, distance_metric = "cosine", encryption = "customer_key" }
    }
  }

  expect_failures = [var.indexes]
}

run "index_key_without_choice" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = 4, distance_metric = "cosine", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-2222-4333-8444-555555555555" }
    }
  }

  expect_failures = [var.indexes]
}

run "index_key_with_aws_key" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = 4, distance_metric = "cosine", encryption = "aws_key", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-2222-4333-8444-555555555555" }
    }
  }

  expect_failures = [var.indexes]
}

run "index_key_alias" {
  command = plan

  variables {
    indexes = {
      "documents" = { dimension = 4, distance_metric = "cosine", encryption = "customer_key", kms_key_arn = "alias/mine" }
    }
  }

  expect_failures = [var.indexes]
}

run "sid_reserved" {
  command = plan

  variables {
    policy_statements = {
      "DenyInsecureTransport" = { principals = ["arn:aws:iam::444455556666:root"], actions = ["s3vectors:QueryVectors"] }
    }
  }

  expect_failures = [var.policy_statements]
}

run "sid_invalid" {
  command = plan

  variables {
    policy_statements = {
      "other-account" = { principals = ["arn:aws:iam::444455556666:root"], actions = ["s3vectors:QueryVectors"] }
    }
  }

  expect_failures = [var.policy_statements]
}

run "statement_null" {
  command = plan

  variables {
    policy_statements = {
      "Other" = null
    }
  }

  expect_failures = [var.policy_statements]
}

run "principal_star" {
  command = plan

  variables {
    policy_statements = {
      "Other" = { principals = ["*"], actions = ["s3vectors:QueryVectors"] }
    }
  }

  expect_failures = [var.policy_statements]
}

run "principal_account_id" {
  command = plan

  variables {
    policy_statements = {
      "Other" = { principals = ["444455556666"], actions = ["s3vectors:QueryVectors"] }
    }
  }

  expect_failures = [var.policy_statements]
}

run "principal_none" {
  command = plan

  variables {
    policy_statements = {
      "Other" = { principals = [], actions = ["s3vectors:QueryVectors"] }
    }
  }

  expect_failures = [var.policy_statements]
}

run "action_wildcard" {
  command = plan

  variables {
    policy_statements = {
      "Other" = { principals = ["arn:aws:iam::444455556666:root"], actions = ["s3vectors:*"] }
    }
  }

  expect_failures = [var.policy_statements]
}

run "action_other_service" {
  command = plan

  variables {
    policy_statements = {
      "Other" = { principals = ["arn:aws:iam::444455556666:root"], actions = ["s3:GetObject"] }
    }
  }

  expect_failures = [var.policy_statements]
}

run "action_none" {
  command = plan

  variables {
    policy_statements = {
      "Other" = { principals = ["arn:aws:iam::444455556666:root"], actions = [] }
    }
  }

  expect_failures = [var.policy_statements]
}

run "statement_index_unknown" {
  command = plan

  variables {
    policy_statements = {
      "Other" = { principals = ["arn:aws:iam::444455556666:root"], actions = ["s3vectors:QueryVectors"], indexes = ["missing"] }
    }
  }

  expect_failures = [var.policy_statements]
}

run "condition_without_values" {
  command = plan

  variables {
    policy_statements = {
      "Other" = { principals = ["arn:aws:iam::444455556666:root"], actions = ["s3vectors:QueryVectors"], conditions = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = [] }] }
    }
  }

  expect_failures = [var.policy_statements]
}

run "key_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "key_managed_by_aws" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "key_asymmetric" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "key_for_signing" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "key_of_another_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "444455556666"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_in_another_region" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "key_in_another_partition" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws-cn:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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
