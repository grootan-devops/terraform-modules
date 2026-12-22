# Unit tests: mock provider only, no AWS calls. Account 111122223333, Region us-east-1.

mock_provider "aws" {
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID"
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
      name   = "us-east-1"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/7f3a9c2e-4b1d-4e8a-9c6f-2d5b8a1e3f70"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_data "aws_opensearchserverless_collection_group" {
    defaults = {
      id               = "grpexisting0001"
      generation       = "NEXTGEN"
      standby_replicas = "ENABLED"
      capacity_limits = [{
        min_indexing_capacity_in_ocu = 0
        max_indexing_capacity_in_ocu = 160
        min_search_capacity_in_ocu   = 0
        max_search_capacity_in_ocu   = 320
      }]
    }
  }

  mock_resource "aws_opensearchserverless_collection" {
    defaults = {
      id                  = "abc123def456ghi789"
      arn                 = "arn:aws:aoss:us-east-1:111122223333:collection/abc123def456ghi789"
      kms_key_arn         = "arn:aws:kms:us-east-1:111122223333:key/7f3a9c2e-4b1d-4e8a-9c6f-2d5b8a1e3f70"
      collection_endpoint = "https://abc123def456ghi789.us-east-1.aoss.amazonaws.com"
      dashboard_endpoint  = "https://abc123def456ghi789.us-east-1.aoss.amazonaws.com/_dashboards"
    }
  }

  mock_resource "aws_opensearchserverless_collection_group" {
    defaults = {
      id = "grpowned0001"
    }
  }
}

variables {
  application = "search"
  environment = "dev"
  name        = "docs"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/7f3a9c2e-4b1d-4e8a-9c6f-2d5b8a1e3f70"
  collection = {
    type = "SEARCH"
  }
  network = {
    vpc_endpoint_ids = ["vpce-0123456789abcdef0"]
  }
  reader_arns = {
    app = "arn:aws:iam::111122223333:role/app-reader"
  }
}

# Baselines

run "defaults" {
  command = plan

  assert {
    condition     = aws_opensearchserverless_collection.this.name == "search-dev-docs" && output.name == "search-dev-docs"
    error_message = "The collection must be named <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_opensearchserverless_collection.this.type == "SEARCH" && aws_opensearchserverless_collection.this.standby_replicas == "ENABLED"
    error_message = "The collection must use the caller's type and standby replicas ENABLED."
  }

  assert {
    condition     = aws_opensearchserverless_collection.this.encryption_config[0].kms_key_arn == var.kms_key_arn && aws_opensearchserverless_collection.this.encryption_config[0].aws_owned_key == null
    error_message = "The collection must be encrypted with the caller's key and never an AWS owned key."
  }

  assert {
    condition     = aws_opensearchserverless_collection.this.collection_group_name == "search-dev-docs" && output.collection_group_name == "search-dev-docs"
    error_message = "The collection must join the owned group named after the rendered name."
  }

  assert {
    condition = (
      length(aws_opensearchserverless_collection_group.this) == 1 &&
      aws_opensearchserverless_collection_group.this["this"].generation == "NEXTGEN" &&
      aws_opensearchserverless_collection_group.this["this"].standby_replicas == "ENABLED"
    )
    error_message = "One NEXTGEN group with standby replicas ENABLED must be owned by default."
  }

  assert {
    condition = (
      aws_opensearchserverless_collection_group.this["this"].capacity_limits[0].min_indexing_capacity_in_ocu == 0 &&
      aws_opensearchserverless_collection_group.this["this"].capacity_limits[0].max_indexing_capacity_in_ocu == 96 &&
      aws_opensearchserverless_collection_group.this["this"].capacity_limits[0].min_search_capacity_in_ocu == 0 &&
      aws_opensearchserverless_collection_group.this["this"].capacity_limits[0].max_search_capacity_in_ocu == 96
    )
    error_message = "The owned group must send the AWS default capacity (min 0, max 96) explicitly."
  }

  assert {
    condition     = aws_opensearchserverless_security_policy.network.name == "search-dev-docs-net" && aws_opensearchserverless_security_policy.network.type == "network"
    error_message = "The network policy must be <rendered>-net of type network."
  }

  assert {
    condition     = aws_opensearchserverless_access_policy.data["this"].name == "search-dev-docs-data" && aws_opensearchserverless_access_policy.data["this"].type == "data" && output.access_policy_name == "search-dev-docs-data"
    error_message = "The data access policy must be <rendered>-data of type data."
  }

  assert {
    condition = aws_opensearchserverless_collection.this.tags == tomap({
      Application = "search"
      Environment = "dev"
      Name        = "search-dev-docs"
      ManagedBy   = "Terraform"
    })
    error_message = "The collection must carry exactly the four mandatory tags by default."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "The kms_key_arn output must echo the caller's key and never be null."
  }

  assert {
    condition     = output.endpoint == "https://abc123def456ghi789.us-east-1.aoss.amazonaws.com" && output.id == "abc123def456ghi789"
    error_message = "endpoint and id must come from the collection."
  }

  assert {
    condition     = output.alarm_arns == {} && length(local.alarms) == 0
    error_message = "Alarms must be off by default and alarm_arns must be {}."
  }
}

run "caller_tags_and_precedence" {
  command = plan

  variables {
    tags = {
      Team        = "search-platform"
      Name        = "override"
      ManagedBy   = "someone"
      Environment = "prod"
    }
  }

  assert {
    condition = (
      aws_opensearchserverless_collection.this.tags["Team"] == "search-platform" &&
      aws_opensearchserverless_collection.this.tags["Name"] == "search-dev-docs" &&
      aws_opensearchserverless_collection.this.tags["ManagedBy"] == "Terraform" &&
      aws_opensearchserverless_collection.this.tags["Environment"] == "dev"
    )
    error_message = "Caller tags must be added, and mandatory tags must win on the collection."
  }

  assert {
    condition = (
      aws_opensearchserverless_collection_group.this["this"].tags["Team"] == "search-platform" &&
      aws_opensearchserverless_collection_group.this["this"].tags["Name"] == "search-dev-docs" &&
      aws_opensearchserverless_collection_group.this["this"].tags["ManagedBy"] == "Terraform"
    )
    error_message = "Caller tags must be added, and mandatory tags must win on the group."
  }
}

run "environment_qa_fails" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "tags_over_46_fail" {
  command = plan

  variables {
    tags = { for index in range(47) : "Key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

# The alarm child has the same check; this run proves the error comes from this module's input.
run "tags_aws_prefix_fails" {
  command = plan

  variables {
    tags = {
      "AWS:CreatedBy" = "someone"
    }
  }

  expect_failures = [var.tags]
}

run "name_budget_27_passes" {
  command = plan

  variables {
    application = "abcdefghijk"
    name        = "abcdefghijk"
  }

  assert {
    condition     = length(aws_opensearchserverless_collection.this.name) == 27 && aws_opensearchserverless_access_policy.data["this"].name == "abcdefghijk-dev-abcdefghijk-data"
    error_message = "A 27-character rendered name must pass, and its -data policy name fits 32 characters."
  }
}

run "name_budget_28_fails" {
  command = plan

  variables {
    application = "abcdefghijk"
    name        = "abcdefghijkl"
  }

  expect_failures = [var.name]
}

run "name_uppercase_fails" {
  command = plan

  variables {
    name = "Docs"
  }

  expect_failures = [var.name]
}

run "name_underscore_fails" {
  command = plan

  variables {
    name = "my_docs"
  }

  expect_failures = [var.name]
}

run "name_empty_fails" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "application_empty_fails" {
  command = plan

  variables {
    application = " "
  }

  expect_failures = [var.application]
}

# KMS

# kms_key_arn = null is rejected by nullable = false before any validation runs ("required
# variable may not be set to null"). Terraform reports that as a hard error, not a checkable
# failure, so expect_failures cannot catch it and a null run would abort this file. The empty
# string is the checkable form of a missing key.
run "kms_key_empty_fails" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/search"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_id_fails" {
  command = plan

  variables {
    kms_key_arn = "7f3a9c2e-4b1d-4e8a-9c6f-2d5b8a1e3f70"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_disabled_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/7f3a9c2e-4b1d-4e8a-9c6f-2d5b8a1e3f70"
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

run "kms_aws_managed_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/7f3a9c2e-4b1d-4e8a-9c6f-2d5b8a1e3f70"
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

run "kms_rsa_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/7f3a9c2e-4b1d-4e8a-9c6f-2d5b8a1e3f70"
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

run "kms_sign_verify_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/7f3a9c2e-4b1d-4e8a-9c6f-2d5b8a1e3f70"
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

run "kms_other_account_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:444455556666:key/7f3a9c2e-4b1d-4e8a-9c6f-2d5b8a1e3f70"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:444455556666:key/7f3a9c2e-4b1d-4e8a-9c6f-2d5b8a1e3f70"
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

run "no_kms_resources" {
  command = plan

  assert {
    condition = alltrue([
      for file in fileset(path.module, "*.tf") : !can(regex("resource\\s+\"aws_kms_", file("${path.module}/${file}")))
    ])
    error_message = "The module must not create any aws_kms_* resource."
  }
}

run "collection_kms_mismatch_fails" {
  command = plan

  override_resource {
    target          = aws_opensearchserverless_collection.this
    override_during = plan
    values = {
      id          = "abc123def456ghi789"
      arn         = "arn:aws:aoss:us-east-1:111122223333:collection/abc123def456ghi789"
      kms_key_arn = "auto"
    }
  }

  expect_failures = [aws_opensearchserverless_collection.this]
}

# Collection

run "collection_type_invalid_fails" {
  command = plan

  variables {
    collection = {
      type = "LOGS"
    }
  }

  expect_failures = [var.collection]
}

run "collection_description_too_long_fails" {
  command = plan

  variables {
    collection = {
      type        = "SEARCH"
      description = join("", [for index in range(1001) : "a"])
    }
  }

  expect_failures = [var.collection]
}

run "vector_acceleration_on_vectorsearch" {
  command = plan

  variables {
    collection = {
      type                = "VECTORSEARCH"
      description         = "Embeddings"
      vector_acceleration = "ENABLED"
    }
  }

  assert {
    condition     = aws_opensearchserverless_collection.this.vector_options[0].serverless_vector_acceleration == "ENABLED" && aws_opensearchserverless_collection.this.description == "Embeddings"
    error_message = "vector_acceleration must set vector_options on a VECTORSEARCH collection."
  }
}

run "vector_acceleration_invalid_value_fails" {
  command = plan

  variables {
    collection = {
      type                = "VECTORSEARCH"
      vector_acceleration = "GPU"
    }
  }

  expect_failures = [var.collection]
}

run "vector_acceleration_on_search_fails" {
  command = plan

  variables {
    collection = {
      type                = "SEARCH"
      vector_acceleration = "ENABLED"
    }
  }

  expect_failures = [var.collection]
}

# Group

run "owned_group_custom_capacity" {
  command = plan

  variables {
    collection_group = {
      description = "Search group"
      capacity = {
        min_indexing_ocu = 2
        max_indexing_ocu = 32
        min_search_ocu   = 4
        max_search_ocu   = 64
      }
    }
  }

  assert {
    condition = (
      aws_opensearchserverless_collection_group.this["this"].description == "Search group" &&
      aws_opensearchserverless_collection_group.this["this"].capacity_limits[0].min_indexing_capacity_in_ocu == 2 &&
      aws_opensearchserverless_collection_group.this["this"].capacity_limits[0].max_indexing_capacity_in_ocu == 32 &&
      aws_opensearchserverless_collection_group.this["this"].capacity_limits[0].min_search_capacity_in_ocu == 4 &&
      aws_opensearchserverless_collection_group.this["this"].capacity_limits[0].max_search_capacity_in_ocu == 64
    )
    error_message = "The owned group must use the caller's description and capacity."
  }
}

run "existing_group" {
  command = plan

  variables {
    collection_group = {
      create        = false
      existing_name = "shared-nextgen"
    }
  }

  assert {
    condition     = length(aws_opensearchserverless_collection_group.this) == 0 && length(data.aws_opensearchserverless_collection_group.existing) == 1
    error_message = "create = false must own no group and read the existing one."
  }

  assert {
    condition     = aws_opensearchserverless_collection.this.collection_group_name == "shared-nextgen" && output.collection_group_name == "shared-nextgen"
    error_message = "The collection must join the existing group."
  }
}

run "existing_group_wrong_generation_fails" {
  command = plan

  variables {
    collection_group = {
      create        = false
      existing_name = "shared-classic"
    }
  }

  override_data {
    target = data.aws_opensearchserverless_collection_group.existing
    values = {
      id               = "grpclassic0001"
      generation       = "CLASSIC"
      standby_replicas = "ENABLED"
    }
  }

  expect_failures = [data.aws_opensearchserverless_collection_group.existing]
}

run "group_create_with_existing_name_fails" {
  command = plan

  variables {
    collection_group = {
      existing_name = "shared-nextgen"
    }
  }

  expect_failures = [var.collection_group]
}

run "group_existing_without_name_fails" {
  command = plan

  variables {
    collection_group = {
      create = false
    }
  }

  expect_failures = [var.collection_group]
}

run "group_existing_with_capacity_fails" {
  command = plan

  variables {
    collection_group = {
      create        = false
      existing_name = "shared-nextgen"
      capacity      = {}
    }
  }

  expect_failures = [var.collection_group]
}

run "group_existing_with_description_fails" {
  command = plan

  variables {
    collection_group = {
      create        = false
      existing_name = "shared-nextgen"
      description   = "not allowed"
    }
  }

  expect_failures = [var.collection_group]
}

run "group_description_too_long_fails" {
  command = plan

  variables {
    collection_group = {
      description = join("", [for index in range(1001) : "a"])
    }
  }

  expect_failures = [var.collection_group]
}

run "group_capacity_step_fails" {
  command = plan

  variables {
    collection_group = {
      capacity = {
        max_search_ocu = 100
      }
    }
  }

  expect_failures = [var.collection_group]
}

run "group_capacity_above_1696_fails" {
  command = plan

  variables {
    collection_group = {
      capacity = {
        max_search_ocu = 1712
      }
    }
  }

  expect_failures = [var.collection_group]
}

run "group_capacity_min_over_max_fails" {
  command = plan

  variables {
    collection_group = {
      capacity = {
        min_indexing_ocu = 32
        max_indexing_ocu = 16
      }
    }
  }

  expect_failures = [var.collection_group]
}

# Network

run "private_with_vpce" {
  command = plan

  assert {
    condition = (
      length(jsondecode(aws_opensearchserverless_security_policy.network.policy)) == 1 &&
      jsondecode(aws_opensearchserverless_security_policy.network.policy)[0].AllowFromPublic == false &&
      jsondecode(aws_opensearchserverless_security_policy.network.policy)[0].SourceVPCEs == ["vpce-0123456789abcdef0"] &&
      !contains(keys(jsondecode(aws_opensearchserverless_security_policy.network.policy)[0]), "SourceServices")
    )
    error_message = "A private collection must allow only the listed VPC endpoints."
  }

  assert {
    condition = jsondecode(aws_opensearchserverless_security_policy.network.policy)[0].Rules == [
      { ResourceType = "collection", Resource = ["collection/search-dev-docs"] }
    ]
    error_message = "The network policy must have one collection rule for this collection only."
  }
}

run "private_with_bedrock" {
  command = plan

  variables {
    network = {
      source_services = ["bedrock.amazonaws.com"]
    }
  }

  assert {
    condition = (
      jsondecode(aws_opensearchserverless_security_policy.network.policy)[0].AllowFromPublic == false &&
      jsondecode(aws_opensearchserverless_security_policy.network.policy)[0].SourceServices == ["bedrock.amazonaws.com"] &&
      !contains(keys(jsondecode(aws_opensearchserverless_security_policy.network.policy)[0]), "SourceVPCEs")
    )
    error_message = "A Bedrock-only private collection must list only the Bedrock source service."
  }
}

run "public" {
  command = plan

  variables {
    network = {
      allow_public = true
    }
  }

  assert {
    condition = (
      jsondecode(aws_opensearchserverless_security_policy.network.policy)[0].AllowFromPublic == true &&
      !contains(keys(jsondecode(aws_opensearchserverless_security_policy.network.policy)[0]), "SourceVPCEs") &&
      !contains(keys(jsondecode(aws_opensearchserverless_security_policy.network.policy)[0]), "SourceServices")
    )
    error_message = "A public collection must allow public access with no source lists."
  }
}

run "dashboards_private" {
  command = plan

  variables {
    network = {
      dashboards       = true
      vpc_endpoint_ids = ["vpce-0123456789abcdef0"]
      source_services  = ["bedrock.amazonaws.com"]
    }
  }

  assert {
    condition = (
      length(jsondecode(aws_opensearchserverless_security_policy.network.policy)) == 2 &&
      jsondecode(aws_opensearchserverless_security_policy.network.policy)[1].Rules == [{ ResourceType = "dashboard", Resource = ["collection/search-dev-docs"] }] &&
      jsondecode(aws_opensearchserverless_security_policy.network.policy)[1].SourceVPCEs == ["vpce-0123456789abcdef0"] &&
      !contains(keys(jsondecode(aws_opensearchserverless_security_policy.network.policy)[1]), "SourceServices")
    )
    error_message = "Dashboards must get a second rule set reachable only through the VPC endpoints."
  }

  assert {
    condition = (
      length(jsondecode(output.data_plane_policy_json).Statement) == 2 &&
      jsondecode(output.data_plane_policy_json).Statement[1].Action == ["aoss:DashboardsAccessAll"] &&
      jsondecode(output.data_plane_policy_json).Statement[1].Resource == ["arn:aws:aoss:us-east-1:111122223333:dashboards/default"]
    )
    error_message = "data_plane_policy_json must add aoss:DashboardsAccessAll on dashboards/default when dashboards is on."
  }
}

run "data_plane_policy_without_dashboards" {
  command = plan

  assert {
    condition = (
      jsondecode(output.data_plane_policy_json).Version == "2012-10-17" &&
      length(jsondecode(output.data_plane_policy_json).Statement) == 1 &&
      jsondecode(output.data_plane_policy_json).Statement[0].Effect == "Allow" &&
      jsondecode(output.data_plane_policy_json).Statement[0].Action == ["aoss:APIAccessAll"] &&
      jsondecode(output.data_plane_policy_json).Statement[0].Resource == ["arn:aws:aoss:us-east-1:111122223333:collection/abc123def456ghi789"]
    )
    error_message = "data_plane_policy_json must allow only aoss:APIAccessAll on the collection ARN."
  }
}

run "public_with_sources_fails" {
  command = plan

  variables {
    network = {
      allow_public     = true
      vpc_endpoint_ids = ["vpce-0123456789abcdef0"]
    }
  }

  expect_failures = [var.network]
}

run "private_without_sources_fails" {
  command = plan

  variables {
    network = {}
  }

  expect_failures = [var.network]
}

run "dashboards_private_without_vpce_fails" {
  command = plan

  variables {
    network = {
      dashboards      = true
      source_services = ["bedrock.amazonaws.com"]
    }
  }

  expect_failures = [var.network]
}

run "source_service_not_bedrock_fails" {
  command = plan

  variables {
    network = {
      source_services = ["firehose.amazonaws.com"]
    }
  }

  expect_failures = [var.network]
}

run "vpce_id_invalid_fails" {
  command = plan

  variables {
    network = {
      vpc_endpoint_ids = ["vpc-0123456789abcdef0"]
    }
  }

  expect_failures = [var.network]
}

run "dashboards_without_principal_fails" {
  command = plan

  variables {
    network = {
      dashboards       = true
      vpc_endpoint_ids = ["vpce-0123456789abcdef0"]
    }
    reader_arns = {}
  }

  expect_failures = [var.network]
}

run "network_policy_too_large_fails" {
  command = plan

  variables {
    network = {
      vpc_endpoint_ids = [for index in range(500) : format("vpce-%017x", index)]
    }
  }

  expect_failures = [aws_opensearchserverless_security_policy.network]
}

# Access policy

run "access_policy_reader_only" {
  command = plan

  assert {
    condition = (
      length(jsondecode(aws_opensearchserverless_access_policy.data["this"].policy)) == 1 &&
      jsondecode(aws_opensearchserverless_access_policy.data["this"].policy)[0].Principal == ["arn:aws:iam::111122223333:role/app-reader"]
    )
    error_message = "Only the reader tier may appear when only reader_arns is set."
  }

  assert {
    condition = jsondecode(aws_opensearchserverless_access_policy.data["this"].policy)[0].Rules == [
      { ResourceType = "collection", Resource = ["collection/search-dev-docs"], Permission = ["aoss:DescribeCollectionItems"] },
      { ResourceType = "index", Resource = ["index/search-dev-docs/*"], Permission = ["aoss:DescribeIndex", "aoss:ReadDocument"] },
    ]
    error_message = "Readers must get one collection rule and one index rule with read permissions only."
  }
}

run "access_policy_all_tiers_sorted" {
  command = plan

  variables {
    reader_arns = {
      zeta  = "arn:aws:iam::111122223333:role/zeta-reader"
      alpha = "arn:aws:iam::111122223333:role/alpha-reader"
    }
    writer_arns = {
      ingest = "arn:aws:iam::111122223333:role/ingest"
    }
    admin_arns = {
      ops = "arn:aws:iam::111122223333:role/ops/search-admin"
    }
  }

  assert {
    condition = (
      length(jsondecode(aws_opensearchserverless_access_policy.data["this"].policy)) == 3 &&
      jsondecode(aws_opensearchserverless_access_policy.data["this"].policy)[0].Principal == ["arn:aws:iam::111122223333:role/alpha-reader", "arn:aws:iam::111122223333:role/zeta-reader"] &&
      jsondecode(aws_opensearchserverless_access_policy.data["this"].policy)[1].Principal == ["arn:aws:iam::111122223333:role/ingest"] &&
      jsondecode(aws_opensearchserverless_access_policy.data["this"].policy)[2].Principal == ["arn:aws:iam::111122223333:role/ops/search-admin"]
    )
    error_message = "Statements must be reader, writer, admin, each with sorted principals."
  }

  assert {
    condition = (
      jsondecode(aws_opensearchserverless_access_policy.data["this"].policy)[1].Rules[1].Permission == ["aoss:CreateIndex", "aoss:DescribeIndex", "aoss:ReadDocument", "aoss:UpdateIndex", "aoss:WriteDocument"] &&
      jsondecode(aws_opensearchserverless_access_policy.data["this"].policy)[2].Rules[0].Permission == ["aoss:CreateCollectionItems", "aoss:DeleteCollectionItems", "aoss:DescribeCollectionItems", "aoss:DescribeSnapshot", "aoss:RestoreSnapshot", "aoss:UpdateCollectionItems"] &&
      contains(jsondecode(aws_opensearchserverless_access_policy.data["this"].policy)[2].Rules[1].Permission, "aoss:DeleteIndex")
    )
    error_message = "Writer and admin permission sets must match the documented tiers."
  }

  assert {
    condition     = !strcontains(aws_opensearchserverless_access_policy.data["this"].policy, "aoss:*") && !strcontains(local.data_plane_policy_json, "aoss:*")
    error_message = "The module must never write aoss:*."
  }
}

run "access_policy_absent_without_principals" {
  command = plan

  variables {
    reader_arns = {}
  }

  assert {
    condition     = length(aws_opensearchserverless_access_policy.data) == 0 && output.access_policy_name == null
    error_message = "No data access policy may exist when every principal map is empty."
  }
}

run "reader_arn_not_role_fails" {
  command = plan

  variables {
    reader_arns = {
      user = "arn:aws:iam::111122223333:user/alice"
    }
  }

  expect_failures = [var.reader_arns]
}

# Non-ASCII characters are outside IAM's role name set and would make the L3 character count
# undercount the policy's byte size.
run "reader_arn_iam_charset_passes" {
  command = plan

  variables {
    reader_arns = {
      app = "arn:aws:iam::111122223333:role/team/a_b/app+reader=1,x.y@z"
    }
  }

  assert {
    condition     = jsondecode(aws_opensearchserverless_access_policy.data["this"].policy)[0].Principal == ["arn:aws:iam::111122223333:role/team/a_b/app+reader=1,x.y@z"]
    error_message = "Role ARNs with a path and any IAM name character (+=,.@_-) must pass X10."
  }
}

run "reader_arn_non_ascii_fails" {
  command = plan

  variables {
    reader_arns = {
      app = "arn:aws:iam::111122223333:role/app-réader"
    }
  }

  expect_failures = [var.reader_arns]
}

run "writer_arn_invalid_fails" {
  command = plan

  variables {
    writer_arns = {
      bad = "ingest-role"
    }
  }

  expect_failures = [var.writer_arns]
}

run "admin_arn_invalid_fails" {
  command = plan

  variables {
    admin_arns = {
      bad = "arn:aws:iam::111122223333:root"
    }
  }

  expect_failures = [var.admin_arns]
}

run "principal_other_account_fails" {
  command = plan

  variables {
    writer_arns = {
      other = "arn:aws:iam::444455556666:role/ingest"
    }
  }

  expect_failures = [aws_opensearchserverless_access_policy.data]
}

run "access_policy_too_large_fails" {
  command = plan

  variables {
    reader_arns = { for index in range(300) : "reader${index}" => "arn:aws:iam::111122223333:role/reader-role-${index}" }
  }

  expect_failures = [aws_opensearchserverless_access_policy.data]
}

# Alarms

run "alarms_on_defaults" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:search-alerts"
    }
  }

  assert {
    condition     = keys(local.alarms) == sort(["server_errors", "search_request_errors", "ingestion_request_errors", "search_latency", "ingestion_latency", "search_ocu", "indexing_ocu"])
    error_message = "alarms.create = true must create the seven documented keys."
  }

  assert {
    condition     = local.alarms["search_ocu"].threshold == 96 * 0.8 && local.alarms["indexing_ocu"].threshold == 96 * 0.8
    error_message = "OCU thresholds must default to 80% of the owned group's maximum."
  }

  assert {
    condition = (
      local.alarms["server_errors"].namespace == "AWS/AOSS" &&
      local.alarms["server_errors"].metric_name == "5xx" &&
      local.alarms["server_errors"].period == 60 &&
      local.alarms["server_errors"].evaluation_periods == 5 &&
      local.alarms["server_errors"].datapoints_to_alarm == 5 &&
      local.alarms["server_errors"].treat_missing_data == "notBreaching" &&
      local.alarms["search_latency"].statistic == "Average" &&
      local.alarms["search_latency"].threshold == 1000
    )
    error_message = "Alarm defaults must match the documented namespace, period, datapoints and thresholds."
  }

  assert {
    condition = (
      local.alarms["server_errors"].dimensions == tomap({ ClientId = "111122223333", CollectionId = "abc123def456ghi789", CollectionName = "search-dev-docs" }) &&
      local.alarms["search_ocu"].dimensions == tomap({ ClientId = "111122223333", CollectionGroupId = "grpowned0001", CollectionGroupName = "search-dev-docs" })
    )
    error_message = "Collection alarms must use collection dimensions and OCU alarms group dimensions."
  }

  assert {
    condition     = length(output.alarm_arns) == 7 && length(module.alarms.alarm_names) == 7 && module.alarms.alarm_names["search_ocu"] == "search-dev-docs-search_ocu"
    error_message = "Seven alarms named <rendered>-<key> must be created."
  }
}

run "alarms_custom_capacity_thresholds" {
  command = plan

  variables {
    collection_group = {
      capacity = {
        max_indexing_ocu = 32
        max_search_ocu   = 64
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:search-alerts"
    }
  }

  assert {
    condition     = local.alarms["search_ocu"].threshold == 64 * 0.8 && local.alarms["indexing_ocu"].threshold == 32 * 0.8
    error_message = "OCU thresholds must follow the owned group's custom maximum."
  }
}

run "alarms_existing_group_thresholds" {
  command = plan

  variables {
    collection_group = {
      create        = false
      existing_name = "shared-nextgen"
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:search-alerts"
    }
  }

  assert {
    condition     = local.alarms["search_ocu"].threshold == 320 * 0.8 && local.alarms["indexing_ocu"].threshold == 160 * 0.8
    error_message = "OCU thresholds must follow the existing group's maximum read from the data source."
  }

  assert {
    condition     = local.alarms["indexing_ocu"].dimensions == tomap({ ClientId = "111122223333", CollectionGroupId = "grpexisting0001", CollectionGroupName = "shared-nextgen" })
    error_message = "OCU alarms must use the existing group's dimensions."
  }
}

run "alarms_disabled_and_threshold_override" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:search-alerts"
      disabled      = ["search_latency", "ingestion_latency"]
      thresholds = {
        server_errors = 5
        search_ocu    = 40
      }
    }
  }

  assert {
    condition     = length(local.alarms) == 5 && !contains(keys(local.alarms), "search_latency") && !contains(keys(local.alarms), "ingestion_latency")
    error_message = "disabled must skip the listed keys."
  }

  assert {
    condition     = local.alarms["server_errors"].threshold == 5 && local.alarms["search_ocu"].threshold == 40
    error_message = "thresholds must override the default by key."
  }
}

run "alarms_zero_max_search_ocu_fails" {
  command = plan

  variables {
    collection_group = {
      capacity = {
        max_search_ocu = 0
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:search-alerts"
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_zero_max_with_key_disabled_passes" {
  command = plan

  variables {
    collection_group = {
      capacity = {
        max_search_ocu = 0
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:search-alerts"
      disabled      = ["search_ocu"]
    }
  }

  assert {
    condition     = !contains(keys(local.alarms), "search_ocu") && local.alarms["indexing_ocu"].threshold == 96 * 0.8
    error_message = "A 0 search maximum must pass when search_ocu is disabled, and indexing_ocu must stay."
  }
}

run "alarms_existing_group_zero_max_fails" {
  command = plan

  variables {
    collection_group = {
      create        = false
      existing_name = "shared-nextgen"
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:search-alerts"
    }
  }

  override_data {
    target = data.aws_opensearchserverless_collection_group.existing
    values = {
      id               = "grpexisting0001"
      generation       = "NEXTGEN"
      standby_replicas = "ENABLED"
      capacity_limits = [{
        min_indexing_capacity_in_ocu = 0
        max_indexing_capacity_in_ocu = 0
        min_search_capacity_in_ocu   = 0
        max_search_capacity_in_ocu   = 320
      }]
    }
  }

  expect_failures = [data.aws_opensearchserverless_collection_group.existing]
}

run "alarms_without_topic_warns" {
  command = plan

  variables {
    alarms = {
      create = true
    }
  }

  expect_failures = [check.alarm_actions]
}

run "alarms_unknown_disabled_key_fails" {
  command = plan

  variables {
    alarms = {
      create   = true
      disabled = ["cpu_utilization"]
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_threshold_key_fails" {
  command = plan

  variables {
    alarms = {
      create     = true
      thresholds = { free_storage = 10 }
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_negative_threshold_fails" {
  command = plan

  variables {
    alarms = {
      create     = true
      thresholds = { server_errors = -1 }
    }
  }

  expect_failures = [var.alarms]
}
