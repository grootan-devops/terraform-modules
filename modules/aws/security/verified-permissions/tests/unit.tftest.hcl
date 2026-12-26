variables {
  application = "shop"
  environment = "dev"
  name        = "authz"
  encryption  = "aws_key"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_verifiedpermissions_policy_store" {
    defaults = {
      id  = "store-1"
      arn = "arn:aws:verifiedpermissions::111122223333:policy-store/store-1"
    }
  }

  mock_resource "aws_verifiedpermissions_policy_template" {
    defaults = { policy_template_id = "template-1" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_verifiedpermissions_policy_store.this[0].deletion_protection == "ENABLED" && aws_verifiedpermissions_policy_store.this[0].validation_settings[0].mode == "STRICT" && aws_verifiedpermissions_policy_store.this[0].description == null && aws_verifiedpermissions_policy_store.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-authz", ManagedBy = "Terraform" }) && length(aws_verifiedpermissions_schema.this) + length(aws_verifiedpermissions_policy.this) + length(aws_verifiedpermissions_policy_template.this) + length(aws_verifiedpermissions_policy.grant) + length(aws_verifiedpermissions_identity_source.this) == 0
    error_message = "Only the store must exist, protected and strict."
  }

  assert {
    condition     = output.id == "store-1" && output.arn == "arn:aws:verifiedpermissions::111122223333:policy-store/store-1" && length(output.policy_template_ids) == 0
    error_message = "The outputs must describe the store."
  }
}

run "environment_staging" {
  command = plan

  variables {
    environment = "staging"
  }

  assert {
    condition     = aws_verifiedpermissions_policy_store.this[0].tags["Name"] == "shop-staging-authz" && aws_verifiedpermissions_policy_store.this[0].deletion_protection == "ENABLED"
    error_message = "The environment must only change the name."
  }
}

run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_verifiedpermissions_policy_store.this[0].tags["Name"] == "shop-prod-authz" && aws_verifiedpermissions_policy_store.this[0].deletion_protection == "ENABLED"
    error_message = "The environment must only change the name."
  }
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "application_empty" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "application_space" {
  command = plan

  variables {
    application = "my shop"
  }

  expect_failures = [var.application]
}

run "name_empty" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "name_space" {
  command = plan

  variables {
    name = "my shop"
  }

  expect_failures = [var.name]
}

run "name_at_limit" {
  command = plan

  variables {
    name = replace(format("%247s", ""), " ", "x")
  }

  assert {
    condition     = length(local.rendered_name) == 256
    error_message = "256 characters must be accepted."
  }
}

run "name_too_long" {
  command = plan

  variables {
    name = replace(format("%248s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "tags_merge" {
  command = plan

  variables {
    tags = { Team = "sec", Name = "other" }
  }

  assert {
    condition     = aws_verifiedpermissions_policy_store.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-authz", ManagedBy = "Terraform", Team = "sec" })
    error_message = "Caller tags must be kept and governance tags must win."
  }
}

run "tags_at_limit" {
  command = plan

  variables {
    tags = { for i in range(46) : "key${i}" => replace(format("%256s", ""), " ", "v") }
  }

  assert {
    condition     = length(aws_verifiedpermissions_policy_store.this[0].tags) == 50
    error_message = "46 caller tags must be accepted."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "key${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    tags = { "bad key" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_key" {
  command = plan

  variables {
    tags = { (replace(format("%129s", ""), " ", "k")) = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_value" {
  command = plan

  variables {
    tags = { a = replace(format("%257s", ""), " ", "v") }
  }

  expect_failures = [var.tags]
}

run "tags_null_value" {
  command = plan

  variables {
    tags = { a = null }
  }

  expect_failures = [var.tags]
}

run "settings" {
  command = plan

  variables {
    description         = "Shop rules"
    validate_policies   = false
    deletion_protection = false
  }

  assert {
    condition     = aws_verifiedpermissions_policy_store.this[0].description == "Shop rules" && aws_verifiedpermissions_policy_store.this[0].deletion_protection == "DISABLED" && aws_verifiedpermissions_policy_store.this[0].validation_settings[0].mode == "OFF"
    error_message = "The settings must reach the store."
  }
}

run "description_at_limit" {
  command = plan

  variables {
    description = replace(format("%150s", ""), " ", "d")
  }

  assert {
    condition     = length(aws_verifiedpermissions_policy_store.this[0].description) == 150
    error_message = "150 characters must be accepted."
  }
}

run "description_empty" {
  command = plan

  variables {
    description = ""
  }

  expect_failures = [var.description]
}

run "description_too_long" {
  command = plan

  variables {
    description = replace(format("%151s", ""), " ", "d")
  }

  expect_failures = [var.description]
}

run "schema" {
  command = apply

  variables {
    schema_json = "{\"Shop\":{}}"
  }

  assert {
    condition     = aws_verifiedpermissions_schema.this[0].definition[0].value == "{\"Shop\":{}}" && aws_verifiedpermissions_schema.this[0].policy_store_id == "store-1"
    error_message = "The schema must reach the store."
  }
}

run "schema_at_limit" {
  command = plan

  variables {
    schema_json = "{\"a\":\"${replace(format("%99992s", ""), " ", "x")}\"}"
  }

  assert {
    condition     = length(aws_verifiedpermissions_schema.this[0].definition[0].value) == 100000
    error_message = "100,000 characters must be accepted."
  }
}

run "schema_json_not_json" {
  command = plan

  variables {
    schema_json = "x"
  }

  expect_failures = [var.schema_json]
}

run "schema_json_too_long" {
  command = plan

  variables {
    schema_json = "{\"a\":\"${replace(format("%99993s", ""), " ", "x")}\"}"
  }

  expect_failures = [var.schema_json]
}

run "policies" {
  command = apply

  variables {
    schema_json = "{}"
    policies    = { a = { statement = "permit(principal, action, resource);", description = "All" }, b = { statement = "forbid (principal, action, resource);" } }
  }

  assert {
    condition     = aws_verifiedpermissions_policy.this["a"].definition[0].static[0].statement == "permit(principal, action, resource);" && aws_verifiedpermissions_policy.this["a"].definition[0].static[0].description == "All" && aws_verifiedpermissions_policy.this["b"].definition[0].static[0].description == null && aws_verifiedpermissions_policy.this["a"].policy_store_id == "store-1"
    error_message = "Each policy must reach the store."
  }
}

run "validate_policies_no_schema" {
  command = plan

  variables {
    policies          = { a = { statement = "permit(principal, action, resource);" } }
    validate_policies = true
  }

  expect_failures = [var.validate_policies]
}

run "validate_policies_templates_no_schema" {
  command = plan

  variables {
    policy_templates = { a = { statement = "permit(principal == ?principal, action, resource == ?resource);" } }
  }

  expect_failures = [var.validate_policies]
}

run "policies_without_validation" {
  command = plan

  variables {
    validate_policies = false
    policies          = { a = { statement = "permit(principal, action, resource);" } }
  }

  assert {
    condition     = length(aws_verifiedpermissions_policy.this) == 1 && length(aws_verifiedpermissions_schema.this) == 0
    error_message = "Without validation no schema must be needed."
  }
}

run "policies_null_entry" {
  command = plan

  variables {
    schema_json = "{}"
    policies    = { a = null }
  }

  expect_failures = [var.policies]
}

run "policies_bad_key" {
  command = plan

  variables {
    schema_json = "{}"
    policies    = { A = { statement = "permit(principal, action, resource);" } }
  }

  expect_failures = [var.policies]
}

run "policies_not_cedar" {
  command = plan

  variables {
    schema_json = "{}"
    policies    = { a = { statement = "allow all" } }
  }

  expect_failures = [var.policies]
}

run "policies_too_long" {
  command = plan

  variables {
    schema_json = "{}"
    policies    = { a = { statement = "permit(principal, action, resource);${replace(format("%9965s", ""), " ", "x")}" } }
  }

  expect_failures = [var.policies]
}

run "policies_with_blank" {
  command = plan

  variables {
    schema_json = "{}"
    policies    = { a = { statement = "permit(principal == ?principal, action, resource == ?resource);" } }
  }

  expect_failures = [var.policies]
}

run "policies_empty_description" {
  command = plan

  variables {
    schema_json = "{}"
    policies    = { a = { statement = "permit(principal, action, resource);", description = "" } }
  }

  expect_failures = [var.policies]
}

run "policies_long_description" {
  command = plan

  variables {
    schema_json = "{}"
    policies    = { a = { statement = "permit(principal, action, resource);", description = replace(format("%151s", ""), " ", "d") } }
  }

  expect_failures = [var.policies]
}

run "policy_at_limit" {
  command = plan

  variables {
    schema_json = "{}"
    policies    = { a = { statement = "permit(principal, action, resource);${replace(format("%9964s", ""), " ", "x")}" } }
  }

  assert {
    condition     = length(aws_verifiedpermissions_policy.this["a"].definition[0].static[0].statement) == 10000
    error_message = "10,000 characters must be accepted."
  }
}

run "templates" {
  command = apply

  variables {
    schema_json = "{}"
    policy_templates = {
      both = { statement = "permit(principal == ?principal, action, resource == ?resource);", description = "Share", grants = { jane = { principal = { type = "Shop::User", id = "jane" }, resource = { type = "Shop::Order", id = "1" } } } }
      who  = { statement = "permit(principal == ?principal, action, resource);", grants = { jane = { principal = { type = "Shop::User", id = "jane" } } } }
      what = { statement = "permit(principal, action, resource in ?resource);", grants = { one = { resource = { type = "Shop::Order", id = "1" } } } }
    }
  }

  assert {
    condition     = aws_verifiedpermissions_policy_template.this["both"].description == "Share" && aws_verifiedpermissions_policy_template.this["who"].description == null && aws_verifiedpermissions_policy_template.this["both"].statement == "permit(principal == ?principal, action, resource == ?resource);" && aws_verifiedpermissions_policy_template.this["both"].policy_store_id == "store-1"
    error_message = "Each template must reach the store."
  }

  assert {
    condition     = keys(aws_verifiedpermissions_policy.grant) == ["both/jane", "what/one", "who/jane"] && aws_verifiedpermissions_policy.grant["both/jane"].policy_store_id == "store-1" && aws_verifiedpermissions_policy.grant["both/jane"].definition[0].template_linked[0].policy_template_id == "template-1" && aws_verifiedpermissions_policy.grant["both/jane"].definition[0].template_linked[0].principal[0].entity_type == "Shop::User" && aws_verifiedpermissions_policy.grant["both/jane"].definition[0].template_linked[0].principal[0].entity_id == "jane" && aws_verifiedpermissions_policy.grant["both/jane"].definition[0].template_linked[0].resource[0].entity_type == "Shop::Order" && aws_verifiedpermissions_policy.grant["both/jane"].definition[0].template_linked[0].resource[0].entity_id == "1"
    error_message = "A grant must fill in both blanks."
  }

  assert {
    condition     = length(aws_verifiedpermissions_policy.grant["who/jane"].definition[0].template_linked[0].resource) == 0 && length(aws_verifiedpermissions_policy.grant["what/one"].definition[0].template_linked[0].principal) == 0
    error_message = "A blank that the template does not have must be left out."
  }

  assert {
    condition     = output.policy_template_ids == tomap({ both = "template-1", what = "template-1", who = "template-1" })
    error_message = "The output must give the ID by key."
  }
}

run "policy_templates_null_entry" {
  command = plan

  variables {
    schema_json      = "{}"
    policy_templates = { a = null }
  }

  expect_failures = [var.policy_templates]
}

run "policy_templates_bad_key" {
  command = plan

  variables {
    schema_json      = "{}"
    policy_templates = { A = { statement = "permit(principal == ?principal, action, resource == ?resource);" } }
  }

  expect_failures = [var.policy_templates]
}

run "policy_templates_no_blank" {
  command = plan

  variables {
    schema_json      = "{}"
    policy_templates = { a = { statement = "permit(principal, action, resource);" } }
  }

  expect_failures = [var.policy_templates]
}

run "policy_templates_not_cedar" {
  command = plan

  variables {
    schema_json      = "{}"
    policy_templates = { a = { statement = "?principal" } }
  }

  expect_failures = [var.policy_templates]
}

run "policy_templates_empty_description" {
  command = plan

  variables {
    schema_json      = "{}"
    policy_templates = { a = { statement = "permit(principal == ?principal, action, resource == ?resource);", description = "" } }
  }

  expect_failures = [var.policy_templates]
}

run "policy_templates_grant_bad_key" {
  command = plan

  variables {
    schema_json      = "{}"
    policy_templates = { a = { statement = "permit(principal == ?principal, action, resource == ?resource);", grants = { J = { principal = { type = "Shop::User", id = "jane" }, resource = { type = "Shop::Order", id = "1" } } } } }
  }

  expect_failures = [var.policy_templates]
}

run "policy_templates_grant_null" {
  command = plan

  variables {
    schema_json      = "{}"
    policy_templates = { a = { statement = "permit(principal == ?principal, action, resource == ?resource);", grants = { j = null } } }
  }

  expect_failures = [var.policy_templates]
}

run "policy_templates_grant_missing_resource" {
  command = plan

  variables {
    schema_json      = "{}"
    policy_templates = { a = { statement = "permit(principal == ?principal, action, resource == ?resource);", grants = { j = { principal = { type = "Shop::User", id = "jane" } } } } }
  }

  expect_failures = [var.policy_templates]
}

run "policy_templates_grant_missing_principal" {
  command = plan

  variables {
    schema_json      = "{}"
    policy_templates = { a = { statement = "permit(principal == ?principal, action, resource == ?resource);", grants = { j = { resource = { type = "Shop::Order", id = "1" } } } } }
  }

  expect_failures = [var.policy_templates]
}

run "policy_templates_grant_extra_resource" {
  command = plan

  variables {
    schema_json      = "{}"
    policy_templates = { a = { statement = "permit(principal == ?principal, action, resource);", grants = { j = { principal = { type = "Shop::User", id = "jane" }, resource = { type = "Shop::Order", id = "1" } } } } }
  }

  expect_failures = [var.policy_templates]
}

run "policy_templates_grant_bad_type" {
  command = plan

  variables {
    schema_json      = "{}"
    policy_templates = { a = { statement = "permit(principal == ?principal, action, resource == ?resource);", grants = { j = { principal = { type = "a b", id = "x" }, resource = { type = "Shop::Order", id = "1" } } } } }
  }

  expect_failures = [var.policy_templates]
}

run "policy_templates_grant_empty_id" {
  command = plan

  variables {
    schema_json      = "{}"
    policy_templates = { a = { statement = "permit(principal == ?principal, action, resource == ?resource);", grants = { j = { principal = { type = "Shop::User", id = "jane" }, resource = { type = "A", id = "" } } } } }
  }

  expect_failures = [var.policy_templates]
}

run "policy_templates_grant_long_id" {
  command = plan

  variables {
    schema_json      = "{}"
    policy_templates = { a = { statement = "permit(principal == ?principal, action, resource == ?resource);", grants = { j = { principal = { type = "Shop::User", id = "jane" }, resource = { type = "A", id = replace(format("%201s", ""), " ", "x") } } } } }
  }

  expect_failures = [var.policy_templates]
}

run "policy_templates_too_many" {
  command = plan

  variables {
    schema_json      = "{}"
    policy_templates = { for i in range(41) : "t${i}" => { statement = "permit(principal == ?principal, action, resource == ?resource);" } }
  }

  expect_failures = [var.policy_templates]
}

run "templates_40" {
  command = plan

  variables {
    schema_json      = "{}"
    policy_templates = { for i in range(40) : "t${i}" => { statement = "permit(principal == ?principal, action, resource == ?resource);" } }
  }

  assert {
    condition     = length(aws_verifiedpermissions_policy_template.this) == 40
    error_message = "40 templates must be accepted."
  }
}

run "cognito" {
  command = apply

  variables {
    identity_source = { user_type = "Shop::User", cognito = { user_pool_arn = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_a", client_ids = ["b", "a"], group_type = "Shop::Group" } }
  }

  assert {
    condition     = aws_verifiedpermissions_identity_source.this[0].principal_entity_type == "Shop::User" && aws_verifiedpermissions_identity_source.this[0].policy_store_id == "store-1" && aws_verifiedpermissions_identity_source.this[0].configuration[0].cognito_user_pool_configuration[0].user_pool_arn == "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_a" && aws_verifiedpermissions_identity_source.this[0].configuration[0].cognito_user_pool_configuration[0].client_ids == tolist(["a", "b"]) && aws_verifiedpermissions_identity_source.this[0].configuration[0].cognito_user_pool_configuration[0].group_configuration[0].group_entity_type == "Shop::Group" && length(aws_verifiedpermissions_identity_source.this[0].configuration[0].open_id_connect_configuration) == 0
    error_message = "Every field must reach the Cognito source."
  }
}

run "cognito_minimal" {
  command = plan

  variables {
    identity_source = { cognito = { user_pool_arn = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_a", client_ids = ["a"] } }
  }

  assert {
    condition     = length(aws_verifiedpermissions_identity_source.this[0].configuration[0].cognito_user_pool_configuration[0].group_configuration) == 0
    error_message = "Without a group type there must be no group settings."
  }
}

run "oidc_access" {
  command = plan

  variables {
    identity_source = { oidc = { issuer = "https://login.example.com", audiences = ["b", "a"], user_prefix = "corp", group_claim = "groups", group_type = "Shop::Group" } }
  }

  assert {
    condition     = aws_verifiedpermissions_identity_source.this[0].configuration[0].open_id_connect_configuration[0].issuer == "https://login.example.com" && aws_verifiedpermissions_identity_source.this[0].configuration[0].open_id_connect_configuration[0].entity_id_prefix == "corp" && aws_verifiedpermissions_identity_source.this[0].configuration[0].open_id_connect_configuration[0].token_selection[0].access_token_only[0].audiences == tolist(["a", "b"]) && aws_verifiedpermissions_identity_source.this[0].configuration[0].open_id_connect_configuration[0].token_selection[0].access_token_only[0].principal_id_claim == "sub" && length(aws_verifiedpermissions_identity_source.this[0].configuration[0].open_id_connect_configuration[0].token_selection[0].identity_token_only) == 0 && aws_verifiedpermissions_identity_source.this[0].configuration[0].open_id_connect_configuration[0].group_configuration[0].group_claim == "groups" && aws_verifiedpermissions_identity_source.this[0].configuration[0].open_id_connect_configuration[0].group_configuration[0].group_entity_type == "Shop::Group" && length(aws_verifiedpermissions_identity_source.this[0].configuration[0].cognito_user_pool_configuration) == 0
    error_message = "Every field must reach the OIDC source."
  }
}

run "oidc_identity" {
  command = plan

  variables {
    identity_source = { oidc = { issuer = "https://login.example.com", token = "identity", audiences = ["a"], user_claim = "email" } }
  }

  assert {
    condition     = aws_verifiedpermissions_identity_source.this[0].configuration[0].open_id_connect_configuration[0].token_selection[0].identity_token_only[0].client_ids == tolist(["a"]) && aws_verifiedpermissions_identity_source.this[0].configuration[0].open_id_connect_configuration[0].token_selection[0].identity_token_only[0].principal_id_claim == "email" && length(aws_verifiedpermissions_identity_source.this[0].configuration[0].open_id_connect_configuration[0].token_selection[0].access_token_only) == 0 && length(aws_verifiedpermissions_identity_source.this[0].configuration[0].open_id_connect_configuration[0].group_configuration) == 0 && aws_verifiedpermissions_identity_source.this[0].configuration[0].open_id_connect_configuration[0].entity_id_prefix == null
    error_message = "ID tokens must be accepted instead."
  }
}

run "identity_source_nothing" {
  command = plan

  variables {
    identity_source = {}
  }

  expect_failures = [var.identity_source]
}

run "identity_source_both" {
  command = plan

  variables {
    identity_source = { cognito = { user_pool_arn = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_a", client_ids = ["a"] }, oidc = { issuer = "https://a.example.com", audiences = ["a"] } }
  }

  expect_failures = [var.identity_source]
}

run "identity_source_bad_pool" {
  command = plan

  variables {
    identity_source = { cognito = { user_pool_arn = "pool", client_ids = ["a"] } }
  }

  expect_failures = [var.identity_source]
}

run "identity_source_null_pool" {
  command = plan

  variables {
    identity_source = { cognito = { user_pool_arn = null, client_ids = ["a"] } }
  }

  expect_failures = [var.identity_source]
}

run "identity_source_no_clients" {
  command = plan

  variables {
    identity_source = { cognito = { user_pool_arn = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_a" } }
  }

  expect_failures = [var.identity_source]
}

run "identity_source_http_issuer" {
  command = plan

  variables {
    identity_source = { oidc = { issuer = "http://a.example.com", audiences = ["a"] } }
  }

  expect_failures = [var.identity_source]
}

run "identity_source_null_issuer" {
  command = plan

  variables {
    identity_source = { oidc = { issuer = null, audiences = ["a"] } }
  }

  expect_failures = [var.identity_source]
}

run "identity_source_no_audiences" {
  command = plan

  variables {
    identity_source = { oidc = { issuer = "https://a.example.com" } }
  }

  expect_failures = [var.identity_source]
}

run "identity_source_bad_token" {
  command = plan

  variables {
    identity_source = { oidc = { issuer = "https://a.example.com", audiences = ["a"], token = "refresh" } }
  }

  expect_failures = [var.identity_source]
}

run "identity_source_claim_without_type" {
  command = plan

  variables {
    identity_source = { oidc = { issuer = "https://a.example.com", audiences = ["a"], group_claim = "groups" } }
  }

  expect_failures = [var.identity_source]
}

run "identity_source_type_without_claim" {
  command = plan

  variables {
    identity_source = { oidc = { issuer = "https://a.example.com", audiences = ["a"], group_type = "A" } }
  }

  expect_failures = [var.identity_source]
}

run "identity_source_bad_user_type" {
  command = plan

  variables {
    identity_source = { user_type = "a b", cognito = { user_pool_arn = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_a", client_ids = ["a"] } }
  }

  expect_failures = [var.identity_source]
}

run "identity_source_bad_group_type" {
  command = plan

  variables {
    identity_source = { cognito = { user_pool_arn = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_a", client_ids = ["a"], group_type = "a b" } }
  }

  expect_failures = [var.identity_source]
}

run "identity_source_bad_oidc_group_type" {
  command = plan

  variables {
    identity_source = { oidc = { issuer = "https://a.example.com", audiences = ["a"], group_claim = "g", group_type = "a b" } }
  }

  expect_failures = [var.identity_source]
}

run "all_on" {
  state_key = "toggle"
  command   = apply

  variables {
    schema_json      = "{}"
    policies         = { a = { statement = "permit(principal, action, resource);" } }
    policy_templates = { a = { statement = "permit(principal == ?principal, action, resource == ?resource);", grants = { j = { principal = { type = "Shop::User", id = "jane" }, resource = { type = "Shop::Order", id = "1" } } } } }
    identity_source  = { cognito = { user_pool_arn = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_a", client_ids = ["a"] } }
  }

  assert {
    condition     = length(aws_verifiedpermissions_schema.this) + length(aws_verifiedpermissions_policy.this) + length(aws_verifiedpermissions_policy_template.this) + length(aws_verifiedpermissions_policy.grant) + length(aws_verifiedpermissions_identity_source.this) == 5
    error_message = "Every resource must exist."
  }
}

run "all_off" {
  state_key = "toggle"
  command   = apply

  assert {
    condition     = length(aws_verifiedpermissions_schema.this) + length(aws_verifiedpermissions_policy.this) + length(aws_verifiedpermissions_policy_template.this) + length(aws_verifiedpermissions_policy.grant) + length(aws_verifiedpermissions_identity_source.this) == 0 && aws_verifiedpermissions_policy_store.this[0].id == "store-1"
    error_message = "Everything optional must go away, and the store must stay."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags                = null
    description         = null
    schema_json         = null
    validate_policies   = null
    deletion_protection = null
    policies            = null
    policy_templates    = null
    identity_source     = null
  }

  assert {
    condition     = length(aws_verifiedpermissions_schema.this) + length(aws_verifiedpermissions_policy.this) + length(aws_verifiedpermissions_policy_template.this) + length(aws_verifiedpermissions_policy.grant) + length(aws_verifiedpermissions_identity_source.this) == 0 && aws_verifiedpermissions_policy_store.this[0].deletion_protection == "ENABLED" && aws_verifiedpermissions_policy_store.this[0].validation_settings[0].mode == "STRICT"
    error_message = "Null must behave like not set."
  }
}

run "null_fields" {
  command = plan

  variables {
    schema_json      = "{}"
    policies         = { a = { statement = "permit(principal, action, resource);", description = null } }
    policy_templates = { a = { statement = "permit(principal == ?principal, action, resource == ?resource);", description = null, grants = null } }
    identity_source  = { user_type = null, cognito = null, oidc = { issuer = "https://a.example.com", audiences = ["a"], token = null, user_claim = null, user_prefix = null, group_claim = null, group_type = null } }
  }

  assert {
    condition     = aws_verifiedpermissions_identity_source.this[0].configuration[0].open_id_connect_configuration[0].token_selection[0].access_token_only[0].principal_id_claim == "sub" && length(aws_verifiedpermissions_policy.grant) == 0
    error_message = "Null fields must behave like not set."
  }
}

run "encryption_default" {
  command = plan

  variables {
    encryption  = null
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  assert {
    condition     = length(aws_verifiedpermissions_policy_store.this) == 0 && aws_cloudcontrolapi_resource.store[0].type_name == "AWS::VerifiedPermissions::PolicyStore" && jsondecode(aws_cloudcontrolapi_resource.store[0].desired_state) == { Description = "", DeletionProtection = { Mode = "ENABLED" }, ValidationSettings = { Mode = "STRICT" }, EncryptionSettings = { KmsEncryptionSettings = { Key = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }, Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-authz" }] }
    error_message = "The store must use your key by default, protected and strict."
  }
}

run "encryption_aws_key" {
  command = plan

  assert {
    condition     = length(aws_cloudcontrolapi_resource.store) == 0 && length(aws_verifiedpermissions_policy_store.this) == 1 && length(data.aws_kms_key.this) == 0
    error_message = "aws_key must not need a KMS key."
  }
}

run "customer_key_options" {
  command = plan

  variables {
    encryption          = "customer_key"
    kms_key_arn         = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    description         = "Shop rules"
    deletion_protection = false
    validate_policies   = false
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.store[0].desired_state).Description == "Shop rules" && jsondecode(aws_cloudcontrolapi_resource.store[0].desired_state).DeletionProtection.Mode == "DISABLED" && jsondecode(aws_cloudcontrolapi_resource.store[0].desired_state).ValidationSettings.Mode == "OFF"
    error_message = "The options must reach the store with your key."
  }
}

run "customer_key_children" {
  command = apply

  variables {
    encryption       = "customer_key"
    kms_key_arn      = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    schema_json      = "{\"Shop\":{}}"
    policies         = { a = { statement = "permit(principal, action, resource);" } }
    policy_templates = { t = { statement = "permit(principal == ?principal, action, resource);", grants = { jane = { principal = { type = "Shop::User", id = "jane" } } } } }
    identity_source  = { cognito = { user_pool_arn = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_a", client_ids = ["a"] } }
  }

  assert {
    condition     = output.id == aws_cloudcontrolapi_resource.store[0].id && output.arn == "arn:aws:verifiedpermissions::111122223333:policy-store/${aws_cloudcontrolapi_resource.store[0].id}" && alltrue([for id in [aws_verifiedpermissions_schema.this[0].policy_store_id, aws_verifiedpermissions_policy.this["a"].policy_store_id, aws_verifiedpermissions_policy_template.this["t"].policy_store_id, aws_verifiedpermissions_policy.grant["t/jane"].policy_store_id, aws_verifiedpermissions_identity_source.this[0].policy_store_id] : id == aws_cloudcontrolapi_resource.store[0].id])
    error_message = "Everything must be in the store with your key."
  }
}

run "customer_key_first" {
  command = apply

  variables {
    encryption  = "customer_key"
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  assert {
    condition     = output.id == aws_cloudcontrolapi_resource.store[0].id
    error_message = "The store must exist."
  }
}

run "customer_key_description_in_place" {
  command = apply

  variables {
    encryption  = "customer_key"
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    description = "New"
  }

  assert {
    condition     = output.id == run.customer_key_first.id
    error_message = "A new description must keep the store."
  }
}

run "customer_key_change_replaces" {
  command = apply

  variables {
    encryption  = "customer_key"
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/1d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  assert {
    condition     = output.id != run.customer_key_first.id
    error_message = "AWS cannot change the key of a store, so another key must create a new one."
  }
}

run "encryption_unknown" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "kms_key_missing" {
  command = plan

  variables {
    encryption = "customer_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_with_aws_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_alias" {
  command = plan

  variables {
    encryption  = "customer_key"
    kms_key_arn = "alias/shop"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_multi_region" {
  command = plan

  variables {
    encryption  = "customer_key"
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/mrk-1234567890abcdef1234567890abcdef"
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.store) == 1
    error_message = "A multi-Region key must be accepted."
  }
}

run "kms_key_disabled" {
  command = plan

  variables {
    encryption  = "customer_key"
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "kms_key_aws_managed" {
  command = plan

  variables {
    encryption  = "customer_key"
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "kms_key_wrong_spec" {
  command = plan

  variables {
    encryption  = "customer_key"
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "kms_key_wrong_usage" {
  command = plan

  variables {
    encryption  = "customer_key"
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "kms_key_other_account" {
  command = plan

  variables {
    encryption  = "customer_key"
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "kms_key_other_region" {
  command = plan

  variables {
    encryption  = "customer_key"
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "kms_key_other_partition" {
  command = plan

  variables {
    encryption  = "customer_key"
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws-cn:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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
