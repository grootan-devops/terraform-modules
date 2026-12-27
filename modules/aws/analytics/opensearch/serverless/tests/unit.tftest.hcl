variables {
  application = "shop"
  environment = "dev"
  name        = "products"
  type        = "search"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  network     = { vpc_endpoint_ids = ["vpce-0123456789abcdef0"] }
}

mock_provider "aws" {
  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_opensearchserverless_collection_group" {
    defaults = { id = "shared1", generation = "NEXTGEN", capacity_limits = [{ max_indexing_capacity_in_ocu = 16, max_search_capacity_in_ocu = 32, min_indexing_capacity_in_ocu = 0, min_search_capacity_in_ocu = 0 }] }
  }

  mock_resource "aws_opensearchserverless_collection_group" {
    defaults = { id = "group1" }
  }

  mock_resource "aws_opensearchserverless_collection" {
    defaults = { id = "abc123", arn = "arn:aws:aoss:eu-west-1:111122223333:collection/abc123", collection_endpoint = "https://abc123.aoss.eu-west-1.on.aws", dashboard_endpoint = "https://abc123.aoss.eu-west-1.on.aws/_dashboards" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_opensearchserverless_collection.this.name == "shop-dev-products" && aws_opensearchserverless_collection.this.type == "SEARCH" && aws_opensearchserverless_collection.this.collection_group_name == "shop-dev-products" && aws_opensearchserverless_collection.this.encryption_config[0].kms_key_arn == var.kms_key_arn && try(aws_opensearchserverless_collection.this.encryption_config[0].aws_owned_key, null) != true && length(coalesce(aws_opensearchserverless_collection.this.vector_options, [])) == 0 && aws_opensearchserverless_collection.this.standby_replicas == "ENABLED"
    error_message = "The collection uses your key and its own group."
  }

  assert {
    condition     = aws_opensearchserverless_collection_group.this[0].generation == "NEXTGEN" && jsonencode(aws_opensearchserverless_collection_group.this[0].capacity_limits) == jsonencode([{ max_indexing_capacity_in_ocu = 8, max_search_capacity_in_ocu = 8, min_indexing_capacity_in_ocu = 0, min_search_capacity_in_ocu = 0 }])
    error_message = "The newest generation, without cost when nobody uses it."
  }

  assert {
    condition     = jsonencode(aws_opensearchserverless_collection.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-products" }) && jsonencode(aws_opensearchserverless_collection_group.this[0].tags) == jsonencode(aws_opensearchserverless_collection.this.tags)
    error_message = "The four tags must be there."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_opensearchserverless_security_policy.network.policy)) == jsonencode([{ AllowFromPublic = false, Description = "Who reaches the data", Rules = [{ Resource = ["collection/shop-dev-products"], ResourceType = "collection" }], SourceVPCEs = ["vpce-0123456789abcdef0"] }])
    error_message = "Only the VPC endpoint, without Dashboards."
  }

  assert {
    condition     = length(aws_opensearchserverless_access_policy.data) + length(output.alarm_arns) == 0
    error_message = "Nobody has rights, and alarms are off."
  }

  assert {
    condition     = output.id == "abc123" && output.arn == "arn:aws:aoss:eu-west-1:111122223333:collection/abc123" && output.name == "shop-dev-products" && output.endpoint == "https://abc123.aoss.eu-west-1.on.aws" && output.dashboards_url == "https://abc123.aoss.eu-west-1.on.aws/_dashboards" && output.group_name == "shop-dev-products"
    error_message = "The outputs must be there."
  }

  assert {
    condition     = jsonencode(jsondecode(output.user_policy_json).Statement) == jsonencode([{ Action = ["aoss:APIAccessAll"], Effect = "Allow", Resource = ["arn:aws:aoss:eu-west-1:111122223333:collection/abc123"], Sid = "UseCollection" }])
    error_message = "A role may use only this collection."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    tags        = { Team = "search", Name = "x" }
    capacity    = { min_indexing = 2, max_indexing = 4, min_search = 16, max_search = 1696 }
    network     = { vpc_endpoint_ids = ["vpce-0123456789abcdef1", "vpce-0123456789abcdef0"], bedrock = true, dashboards = true }
    reader_arns = { people = "saml/111122223333/company/group/support", center = "iamidentitycenter/ssoins-1234567890abcdef/group/a1" }
    writer_arns = { shop = "arn:aws:iam::111122223333:role/shop" }
    admin_arns  = { platform = "arn:aws:iam::111122223333:role/platform" }
    alarms      = { create = true, disabled = ["write_errors"], thresholds = { search_slow = 500, server_errors = 3 } }
  }

  assert {
    condition     = jsonencode(aws_opensearchserverless_collection_group.this[0].capacity_limits) == jsonencode([{ max_indexing_capacity_in_ocu = 4, max_search_capacity_in_ocu = 1696, min_indexing_capacity_in_ocu = 2, min_search_capacity_in_ocu = 16 }]) && aws_opensearchserverless_collection.this.tags["Team"] == "search" && aws_opensearchserverless_collection.this.tags["Name"] == "shop-dev-products"
    error_message = "The limits must reach AWS."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_opensearchserverless_security_policy.network.policy)) == jsonencode([{ AllowFromPublic = false, Description = "Who reaches the data", Rules = [{ Resource = ["collection/shop-dev-products"], ResourceType = "collection" }], SourceServices = ["bedrock.amazonaws.com"], SourceVPCEs = ["vpce-0123456789abcdef0", "vpce-0123456789abcdef1"] }, { AllowFromPublic = false, Description = "Who reaches Dashboards", Rules = [{ Resource = ["collection/shop-dev-products"], ResourceType = "dashboard" }], SourceVPCEs = ["vpce-0123456789abcdef0", "vpce-0123456789abcdef1"] }])
    error_message = "Bedrock never gets Dashboards."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_opensearchserverless_access_policy.data[0].policy)[*].Principal) == jsonencode([["iamidentitycenter/ssoins-1234567890abcdef/group/a1", "saml/111122223333/company/group/support"], ["arn:aws:iam::111122223333:role/shop"], ["arn:aws:iam::111122223333:role/platform"]])
    error_message = "Three levels with their principals."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_opensearchserverless_access_policy.data[0].policy)[0].Rules) == jsonencode([{ Permission = ["aoss:DescribeCollectionItems"], Resource = ["collection/shop-dev-products"], ResourceType = "collection" }, { Permission = ["aoss:DescribeIndex", "aoss:ReadDocument"], Resource = ["index/shop-dev-products/*"], ResourceType = "index" }])
    error_message = "A reader only reads."
  }

  assert {
    condition     = contains(jsondecode(aws_opensearchserverless_access_policy.data[0].policy)[1].Rules[1].Permission, "aoss:WriteDocument") && !contains(jsondecode(aws_opensearchserverless_access_policy.data[0].policy)[1].Rules[1].Permission, "aoss:DeleteIndex") && contains(jsondecode(aws_opensearchserverless_access_policy.data[0].policy)[2].Rules[1].Permission, "aoss:DeleteIndex") && contains(jsondecode(aws_opensearchserverless_access_policy.data[0].policy)[2].Rules[0].Permission, "aoss:RestoreSnapshot")
    error_message = "Only an admin deletes an index."
  }

  assert {
    condition     = jsondecode(output.user_policy_json).Statement[1].Action[0] == "aoss:DashboardsAccessAll" && jsondecode(output.user_policy_json).Statement[1].Resource[0] == "arn:aws:aoss:eu-west-1:111122223333:dashboards/default" && jsondecode(output.user_policy_json).Statement[1].Condition.StringEquals["aoss:collection"][0] == "shop-dev-products"
    error_message = "Dashboards of this collection."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["indexing_capacity", "search_capacity", "search_errors", "search_slow", "server_errors"]) && abs(local.alarms["search_capacity"].threshold - 1356.8) < 0.001 && local.alarms["server_errors"].threshold == 3 && local.alarms["search_slow"].threshold == 500 && jsonencode(local.alarms["indexing_capacity"].dimensions) == jsonencode({ ClientId = "111122223333", CollectionGroupId = "group1", CollectionGroupName = "shop-dev-products" }) && local.alarms["server_errors"].dimensions.CollectionId == "abc123" && local.alarms["server_errors"].namespace == "AWS/AOSS"
    error_message = "Alarms for the collection and its group."
  }
}

run "back_to_defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_opensearchserverless_collection.this.name == "shop-dev-products" && aws_opensearchserverless_collection.this.type == "SEARCH" && aws_opensearchserverless_collection.this.collection_group_name == "shop-dev-products" && aws_opensearchserverless_collection.this.encryption_config[0].kms_key_arn == var.kms_key_arn && try(aws_opensearchserverless_collection.this.encryption_config[0].aws_owned_key, null) != true && length(coalesce(aws_opensearchserverless_collection.this.vector_options, [])) == 0 && aws_opensearchserverless_collection.this.standby_replicas == "ENABLED"
    error_message = "The collection uses your key and its own group."
  }

  assert {
    condition     = aws_opensearchserverless_collection_group.this[0].generation == "NEXTGEN" && jsonencode(aws_opensearchserverless_collection_group.this[0].capacity_limits) == jsonencode([{ max_indexing_capacity_in_ocu = 8, max_search_capacity_in_ocu = 8, min_indexing_capacity_in_ocu = 0, min_search_capacity_in_ocu = 0 }])
    error_message = "The newest generation, without cost when nobody uses it."
  }

  assert {
    condition     = jsonencode(aws_opensearchserverless_collection.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-products" }) && jsonencode(aws_opensearchserverless_collection_group.this[0].tags) == jsonencode(aws_opensearchserverless_collection.this.tags)
    error_message = "The four tags must be there."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_opensearchserverless_security_policy.network.policy)) == jsonencode([{ AllowFromPublic = false, Description = "Who reaches the data", Rules = [{ Resource = ["collection/shop-dev-products"], ResourceType = "collection" }], SourceVPCEs = ["vpce-0123456789abcdef0"] }])
    error_message = "Only the VPC endpoint, without Dashboards."
  }

  assert {
    condition     = length(aws_opensearchserverless_access_policy.data) + length(output.alarm_arns) == 0
    error_message = "Nobody has rights, and alarms are off."
  }

  assert {
    condition     = output.id == "abc123" && output.arn == "arn:aws:aoss:eu-west-1:111122223333:collection/abc123" && output.name == "shop-dev-products" && output.endpoint == "https://abc123.aoss.eu-west-1.on.aws" && output.dashboards_url == "https://abc123.aoss.eu-west-1.on.aws/_dashboards" && output.group_name == "shop-dev-products"
    error_message = "The outputs must be there."
  }

  assert {
    condition     = jsonencode(jsondecode(output.user_policy_json).Statement) == jsonencode([{ Action = ["aoss:APIAccessAll"], Effect = "Allow", Resource = ["arn:aws:aoss:eu-west-1:111122223333:collection/abc123"], Sid = "UseCollection" }])
    error_message = "A role may use only this collection."
  }
}

run "shared_group_vector" {
  command   = apply
  state_key = "vector"

  variables {
    collection_name     = "knowledge"
    type                = "vector"
    vector_acceleration = "ALLOWED"
    encryption          = "aws_key"
    kms_key_arn         = null
    existing_group      = { name = "shared" }
    network             = { bedrock = true }
    alarms              = { create = true }
  }

  assert {
    condition     = aws_opensearchserverless_collection.this.name == "knowledge" && aws_opensearchserverless_collection.this.type == "VECTORSEARCH" && aws_opensearchserverless_collection.this.collection_group_name == "shared" && aws_opensearchserverless_collection.this.vector_options[0].serverless_vector_acceleration == "ALLOWED" && aws_opensearchserverless_collection.this.encryption_config[0].aws_owned_key && length(data.aws_kms_key.this) + length(aws_opensearchserverless_collection_group.this) == 0
    error_message = "The collection joins the group of another call."
  }

  assert {
    condition     = output.group_name == "shared" && abs(local.alarms["search_capacity"].threshold - 25.6) < 0.001 && local.alarms["search_capacity"].dimensions.CollectionGroupId == "shared1" && length(output.alarm_arns) == 5
    error_message = "The limits come from that group."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_opensearchserverless_security_policy.network.policy)[0].SourceServices) == jsonencode(["bedrock.amazonaws.com"]) && !can(jsondecode(aws_opensearchserverless_security_policy.network.policy)[0].SourceVPCEs)
    error_message = "Only Bedrock gets in."
  }
}

run "public" {
  command   = apply
  state_key = "public"

  variables {
    type    = "time_series"
    network = { public = true, dashboards = true }
  }

  assert {
    condition     = length(jsondecode(aws_opensearchserverless_security_policy.network.policy)) == 2 && alltrue([for rule in jsondecode(aws_opensearchserverless_security_policy.network.policy) : rule.AllowFromPublic && !can(rule.SourceVPCEs)]) && aws_opensearchserverless_collection.this.type == "TIMESERIES"
    error_message = "Public only when it is asked for."
  }
}

run "nulls_are_defaults" {
  command   = apply
  state_key = "nulls"

  variables {
    capacity = { min_indexing = null, max_indexing = null, min_search = null, max_search = null }
    network  = { vpc_endpoint_ids = null, bedrock = true, dashboards = null, public = null }
    alarms   = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = aws_opensearchserverless_collection_group.this[0].capacity_limits[0].max_search_capacity_in_ocu == 8 && length(output.alarm_arns) == 0
    error_message = "Null must be the same as not set."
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
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    network     = { public = true, dashboards = true }
  }

  assert {
    condition     = jsondecode(output.user_policy_json).Statement[1].Resource[0] == "arn:aws-cn:aoss:cn-north-1:111122223333:dashboards/default"
    error_message = "ARNs must have the right partition."
  }
}

run "new_name_stops_fails" {
  command   = plan
  state_key = "all"

  variables {
    name = "other"
  }

  expect_failures = [terraform_data.fixed]
}

run "new_type_stops_fails" {
  command   = plan
  state_key = "all"

  variables {
    type = "time_series"
  }

  expect_failures = [terraform_data.fixed]
}

run "new_key_stops_fails" {
  command   = plan
  state_key = "all"

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
  }

  expect_failures = [terraform_data.fixed]
}

run "new_encryption_stops_fails" {
  command   = plan
  state_key = "all"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  expect_failures = [terraform_data.fixed]
}

run "new_group_stops_fails" {
  command   = plan
  state_key = "all"

  variables {
    existing_group = { name = "shared" }
  }

  expect_failures = [terraform_data.fixed]
}

run "old_group_fails" {
  command = plan

  override_data {
    target = data.aws_opensearchserverless_collection_group.existing[0]
    values = { generation = "CLASSIC" }
  }

  variables {
    existing_group = { name = "old" }
  }

  expect_failures = [data.aws_opensearchserverless_collection_group.existing]
}

run "role_of_another_account_fails" {
  command = plan

  variables {
    writer_arns = { a = "arn:aws:iam::444455556666:role/a" }
  }

  expect_failures = [aws_opensearchserverless_access_policy.data]
}

run "disabled_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "PendingDeletion", enabled = false, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "signing_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "SIGN_VERIFY", key_spec = "RSA_2048", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_another_account_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "application_fails" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a_b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = "a23456789012345678901234567890"
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "collection_name_fails" {
  command = plan

  variables {
    collection_name = "A"
  }

  expect_failures = [var.collection_name]
}

run "type_unknown_fails" {
  command = plan

  variables {
    type = "logs"
  }

  expect_failures = [var.type]
}

run "vector_acceleration_fails" {
  command = plan

  variables {
    vector_acceleration = "ENABLED"
  }

  expect_failures = [var.vector_acceleration]
}

run "vector_acceleration_value_fails" {
  command = plan

  variables {
    type                = "vector"
    vector_acceleration = "ON"
  }

  expect_failures = [var.vector_acceleration]
}

run "encryption_value_fails" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "kms_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_missing_fails" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "capacity_value_fails" {
  command = plan

  variables {
    capacity = { max_search = 3 }
  }

  expect_failures = [var.capacity]
}

run "capacity_zero_fails" {
  command = plan

  variables {
    capacity = { max_search = 0 }
  }

  expect_failures = [var.capacity]
}

run "capacity_high_fails" {
  command = plan

  variables {
    capacity = { max_search = 1712 }
  }

  expect_failures = [var.capacity]
}

run "capacity_order_fails" {
  command = plan

  variables {
    capacity = { min_search = 16 }
  }

  expect_failures = [var.capacity]
}

run "capacity_shared_fails" {
  command = plan

  variables {
    capacity       = { max_search = 16 }
    existing_group = { name = "shared" }
  }

  expect_failures = [var.capacity]
}

run "existing_group_fails" {
  command = plan

  variables {
    existing_group = { name = "A" }
  }

  expect_failures = [var.existing_group]
}

run "network_nobody_fails" {
  command = plan

  variables {
    network = {}
  }

  expect_failures = [var.network]
}

run "network_public_and_endpoint_fails" {
  command = plan

  variables {
    network = { public = true, bedrock = true }
  }

  expect_failures = [var.network]
}

run "network_dashboards_fails" {
  command = plan

  variables {
    network = { bedrock = true, dashboards = true }
  }

  expect_failures = [var.network]
}

run "network_id_fails" {
  command = plan

  variables {
    network = { vpc_endpoint_ids = ["x"] }
  }

  expect_failures = [var.network]
}

run "reader_fails" {
  command = plan

  variables {
    reader_arns = { a = "x" }
  }

  expect_failures = [var.reader_arns]
}

run "writer_fails" {
  command = plan

  variables {
    writer_arns = { a = "arn:aws:iam::111122223333:user/a" }
  }

  expect_failures = [var.writer_arns]
}

run "admin_fails" {
  command = plan

  variables {
    admin_arns = { a = "*" }
  }

  expect_failures = [var.admin_arns]
}

run "alarms_topic_fails" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key_fails" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_fails" {
  command = plan

  variables {
    alarms = { thresholds = { server_errors = 0 } }
  }

  expect_failures = [var.alarms]
}

run "no_index_by_default" {
  command = plan

  assert {
    condition     = length(aws_cloudcontrolapi_resource.index) + length(aws_opensearchserverless_access_policy.indexes) + length(terraform_data.index) + length(output.index_names) == 0
    error_message = "Without indexes nothing more may exist."
  }
}

run "vector_index_for_bedrock" {
  command   = apply
  state_key = "indexes"

  variables {
    type                = "vector"
    network             = { bedrock = true }
    writer_arns         = { knowledge = "arn:aws:iam::111122223333:role/knowledge" }
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/ci/deploy", people = "arn:aws:iam::111122223333:role/admin" }
    indexes             = { handbook = { vectors = { embedding = { dimensions = 1024 } }, fields = { team = "keyword" }, for_bedrock = true } }
  }

  assert {
    condition     = aws_cloudcontrolapi_resource.index["handbook"].type_name == "AWS::OpenSearchServerless::CollectionIndex" && jsondecode(aws_cloudcontrolapi_resource.index["handbook"].desired_state).Id == "abc123" && jsondecode(aws_cloudcontrolapi_resource.index["handbook"].desired_state).IndexName == "handbook"
    error_message = "The index belongs to this collection."
  }

  assert {
    condition = jsonencode(jsondecode(jsondecode(aws_cloudcontrolapi_resource.index["handbook"].desired_state).IndexSchema)) == jsonencode({
      mappings = { properties = {
        AMAZON_BEDROCK_METADATA   = { type = "text", index = false }
        AMAZON_BEDROCK_TEXT_CHUNK = { type = "text", index = true }
        embedding                 = { type = "knn_vector", dimension = 1024, space_type = "l2", method = { name = "hnsw", engine = "faiss" } }
        team                      = { type = "keyword" }
      } }
      settings = { index = { knn = true } }
    })
    error_message = "The index must have the fields that Bedrock needs."
  }

  assert {
    condition = jsonencode(jsondecode(aws_opensearchserverless_access_policy.indexes[0].policy)) == jsonencode([{
      Description = "Make, change and delete indexes, without reading or writing documents"
      Principal   = ["arn:aws:iam::111122223333:role/admin", "arn:aws:iam::111122223333:role/ci/deploy"]
      Rules = [
        { Permission = ["aoss:DescribeCollectionItems"], Resource = ["collection/shop-dev-products"], ResourceType = "collection" },
        { Permission = ["aoss:CreateIndex", "aoss:DeleteIndex", "aoss:DescribeIndex", "aoss:UpdateIndex"], Resource = ["index/shop-dev-products/handbook"], ResourceType = "index" },
      ]
    }])
    error_message = "Terraform may manage this index, and never read or write a document."
  }

  assert {
    condition     = can(regex("^shop-dev-products-index-[0-9a-f]{4}$", aws_opensearchserverless_access_policy.indexes[0].name)) && length(aws_opensearchserverless_access_policy.data) == 1
    error_message = "The policy of Terraform must be apart from the one of the writers."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_opensearchserverless_security_policy.network.policy)[0].SourceServices) == jsonencode(["aoss.amazonaws.com", "bedrock.amazonaws.com"]) && !jsondecode(aws_opensearchserverless_security_policy.network.policy)[0].AllowFromPublic
    error_message = "AWS needs its own service in the network policy to reach a private collection."
  }

  assert {
    condition     = output.index_names == tomap({ handbook = "handbook" })
    error_message = "The output must have the name."
  }
}

run "another_index_is_added" {
  command   = apply
  state_key = "indexes"

  variables {
    type                = "vector"
    network             = { bedrock = true }
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes = {
      handbook = { vectors = { embedding = { dimensions = 1024 } }, fields = { team = "keyword" }, for_bedrock = true }
      photos   = { vectors = { front = { dimensions = 16000, distance = "cosinesimil", compression = "1x" }, bits = { dimensions = 8, binary = true } } }
      notes    = { fields = { title = "text" } }
    }
  }

  assert {
    condition = jsonencode(jsondecode(jsondecode(aws_cloudcontrolapi_resource.index["photos"].desired_state).IndexSchema)) == jsonencode({
      mappings = { properties = {
        bits  = { type = "knn_vector", dimension = 8, space_type = "hamming", data_type = "binary" }
        front = { type = "knn_vector", dimension = 16000, space_type = "cosinesimil", compression_level = "1x" }
      } }
      settings = { index = { knn = true } }
    })
    error_message = "Each field of a vector must reach the index."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.index["notes"].desired_state).IndexSchema == jsonencode({ mappings = { properties = { title = { type = "text" } } } })
    error_message = "An index without vectors needs no settings."
  }
}

run "new_field_without_vectors_is_fine" {
  command   = apply
  state_key = "indexes"

  variables {
    type                = "vector"
    network             = { bedrock = true }
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes = {
      handbook = { vectors = { embedding = { dimensions = 1024 } }, fields = { team = "keyword" }, for_bedrock = true }
      notes    = { fields = { title = "text", written = "date" } }
    }
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.index) == 2 && strcontains(jsondecode(aws_cloudcontrolapi_resource.index["notes"].desired_state).IndexSchema, "written")
    error_message = "A new field must reach the index."
  }
}

run "new_vector_size_stops_fails" {
  command   = plan
  state_key = "indexes"

  variables {
    type                = "vector"
    network             = { bedrock = true }
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { handbook = { vectors = { embedding = { dimensions = 512 } }, fields = { team = "keyword" }, for_bedrock = true }, notes = { fields = { title = "text", written = "date" } } }
  }

  expect_failures = [terraform_data.index["handbook"]]
}

run "new_field_next_to_vectors_stops_fails" {
  command   = plan
  state_key = "indexes"

  variables {
    type                = "vector"
    network             = { bedrock = true }
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { handbook = { vectors = { embedding = { dimensions = 1024 } }, fields = { team = "keyword", topic = "keyword" }, for_bedrock = true }, notes = { fields = { title = "text", written = "date" } } }
  }

  expect_failures = [terraform_data.index["handbook"]]
}

run "new_type_of_field_stops_fails" {
  command   = plan
  state_key = "indexes"

  variables {
    type                = "vector"
    network             = { bedrock = true }
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { handbook = { vectors = { embedding = { dimensions = 1024 } }, fields = { team = "keyword" }, for_bedrock = true }, notes = { fields = { title = "keyword", written = "date" } } }
  }

  expect_failures = [terraform_data.index["notes/title"]]
}

run "new_type_of_added_field_stops_fails" {
  command   = plan
  state_key = "indexes"

  variables {
    type                = "vector"
    network             = { bedrock = true }
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { handbook = { vectors = { embedding = { dimensions = 1024 } }, fields = { team = "keyword" }, for_bedrock = true }, notes = { fields = { title = "text", written = "keyword" } } }
  }

  expect_failures = [terraform_data.index["notes/written"]]
}

run "vectors_in_old_index_stops_fails" {
  command   = plan
  state_key = "indexes"

  variables {
    type                = "vector"
    network             = { bedrock = true }
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { handbook = { vectors = { embedding = { dimensions = 1024 } }, fields = { team = "keyword" }, for_bedrock = true }, notes = { vectors = { embedding = { dimensions = 8 } } } }
  }

  expect_failures = [terraform_data.index["notes"]]
}

run "indexes_off_again" {
  command   = apply
  state_key = "indexes"

  variables {
    type    = "vector"
    network = { bedrock = true }
    indexes = null
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.index) + length(aws_opensearchserverless_access_policy.indexes) == 0 && jsonencode(jsondecode(aws_opensearchserverless_security_policy.network.policy)[0].SourceServices) == jsonencode(["bedrock.amazonaws.com"]) && aws_opensearchserverless_collection.this.id == "abc123"
    error_message = "The indexes, the rights of Terraform and the way in must go, and the collection must stay."
  }
}

run "public_collection_with_index" {
  command = plan

  variables {
    collection_name     = "a2345678901234567890123456789012"
    network             = { public = true }
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { products = { fields = { a = "binary", b = "boolean", c = "byte", d = "date", e = "double", f = "float", g = "geo_point", h = "integer", i = "ip", j = "keyword", k = "long", l = "short", m = "text" } } }
  }

  assert {
    condition     = !can(jsondecode(aws_opensearchserverless_security_policy.network.policy)[0].SourceServices) && length(aws_opensearchserverless_access_policy.indexes[0].name) <= 32
    error_message = "A public collection needs no service in its policy, and a long name must fit."
  }
}

run "index_name_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { Docs = { fields = { a = "text" } } }
  }

  expect_failures = [var.indexes]
}

run "index_null_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = null }
  }

  expect_failures = [var.indexes]
}

run "index_empty_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = {} }
  }

  expect_failures = [var.indexes]
}

run "index_field_name_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = { fields = { "a.b" = "text" } } }
  }

  expect_failures = [var.indexes]
}

run "index_field_twice_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = { vectors = { embedding = { dimensions = 8 } }, fields = { embedding = "text" } } }
  }

  expect_failures = [var.indexes]
}

run "index_field_type_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = { fields = { a = "knn_vector" } } }
  }

  expect_failures = [var.indexes]
}

run "index_dimensions_zero_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = { vectors = { embedding = { dimensions = 0 } } } }
  }

  expect_failures = [var.indexes]
}

run "index_dimensions_16001_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = { vectors = { embedding = { dimensions = 16001 } } } }
  }

  expect_failures = [var.indexes]
}

run "index_binary_dimensions_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = { vectors = { embedding = { dimensions = 9, binary = true } } } }
  }

  expect_failures = [var.indexes]
}

run "index_distance_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = { vectors = { embedding = { dimensions = 8, distance = "hamming" } } } }
  }

  expect_failures = [var.indexes]
}

run "index_binary_distance_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = { vectors = { embedding = { dimensions = 8, binary = true, distance = "innerproduct" } } } }
  }

  expect_failures = [var.indexes]
}

run "index_compression_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = { vectors = { embedding = { dimensions = 8, compression = "4x" } } } }
  }

  expect_failures = [var.indexes]
}

run "index_binary_compression_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = { vectors = { embedding = { dimensions = 8, binary = true, compression = "1x" } } } }
  }

  expect_failures = [var.indexes]
}

run "index_bedrock_without_vector_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = { fields = { a = "text" }, for_bedrock = true } }
  }

  expect_failures = [var.indexes]
}

run "index_bedrock_field_twice_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = { vectors = { embedding = { dimensions = 8 } }, fields = { AMAZON_BEDROCK_METADATA = "text" }, for_bedrock = true } }
  }

  expect_failures = [var.indexes]
}

run "index_vectors_in_search_fails" {
  command = plan

  variables {
    type                = "search"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = { vectors = { embedding = { dimensions = 8 } } } }
  }

  expect_failures = [var.indexes]
}

run "index_without_terraform_role_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = {}
    indexes             = { docs = { fields = { a = "text" } } }
  }

  expect_failures = [var.terraform_role_arns]
}

run "terraform_role_without_index_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = {}
  }

  expect_failures = [var.terraform_role_arns]
}

run "terraform_role_session_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { me = "arn:aws:sts::111122223333:assumed-role/admin/me" }
    indexes             = { docs = { fields = { a = "text" } } }
  }

  expect_failures = [var.terraform_role_arns]
}

run "terraform_role_other_account_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { other = "arn:aws:iam::444455556666:role/deploy" }
    indexes             = { docs = { fields = { a = "text" } } }
  }

  expect_failures = [aws_opensearchserverless_access_policy.indexes[0]]
}

run "index_too_long_fails" {
  command = plan

  variables {
    type                = "vector"
    terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }
    indexes             = { docs = { fields = { for i in range(200) : "field_${i}" => "keyword" } } }
  }

  expect_failures = [aws_cloudcontrolapi_resource.index["docs"]]
}
