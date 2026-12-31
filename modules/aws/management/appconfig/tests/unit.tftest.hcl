variables {
  application = "shop"
  environment = "dev"
  name        = "settings"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_appconfig_application" {
    defaults = { id = "app1234", arn = "arn:aws:appconfig:us-east-1:111122223333:application/app1234" }
  }

  mock_resource "aws_appconfig_environment" {
    defaults = { environment_id = "env1234", arn = "arn:aws:appconfig:us-east-1:111122223333:application/app1234/environment/env1234" }
  }

  mock_resource "aws_appconfig_configuration_profile" {
    defaults = { configuration_profile_id = "pro1234", arn = "arn:aws:appconfig:us-east-1:111122223333:application/app1234/configurationprofile/pro1234" }
  }

  mock_resource "aws_appconfig_hosted_configuration_version" {
    defaults = { version_number = 7 }
  }

  mock_resource "aws_appconfig_deployment_strategy" {
    defaults = { id = "str1234", arn = "arn:aws:appconfig:us-east-1:111122223333:deploymentstrategy/str1234" }
  }

  mock_resource "aws_appconfig_extension" {
    defaults = { arn = "arn:aws:appconfig:us-east-1:111122223333:extension/ext1234/1" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }
}

mock_provider "aws" {
  alias = "china"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_appconfig_application" {
    defaults = { id = "app1234", arn = "arn:aws-cn:appconfig:cn-north-1:111122223333:application/app1234" }
  }

  mock_resource "aws_appconfig_environment" {
    defaults = { environment_id = "env1234", arn = "arn:aws-cn:appconfig:cn-north-1:111122223333:application/app1234/environment/env1234" }
  }

  mock_resource "aws_appconfig_configuration_profile" {
    defaults = { configuration_profile_id = "pro1234", arn = "arn:aws-cn:appconfig:cn-north-1:111122223333:application/app1234/configurationprofile/pro1234" }
  }

  mock_resource "aws_appconfig_hosted_configuration_version" {
    defaults = { version_number = 7 }
  }

  mock_resource "aws_appconfig_deployment_strategy" {
    defaults = { id = "str1234", arn = "arn:aws-cn:appconfig:cn-north-1:111122223333:deploymentstrategy/str1234" }
  }

  mock_resource "aws_appconfig_extension" {
    defaults = { arn = "arn:aws-cn:appconfig:cn-north-1:111122223333:extension/ext1234/1" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-cn:iam::111122223333:role/mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_appconfig_application.this.name == "shop-dev-settings" && aws_appconfig_application.this.description == null && aws_appconfig_application.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-settings", ManagedBy = "Terraform" })
    error_message = "The application must have the rendered name and the governance tags."
  }

  assert {
    condition     = length(aws_appconfig_environment.this) == 0 && length(aws_appconfig_configuration_profile.this) == 0 && length(aws_appconfig_hosted_configuration_version.this) == 0 && length(aws_appconfig_hosted_configuration_version.first) == 0 && length(aws_appconfig_deployment.this) == 0 && length(aws_appconfig_deployment.first) == 0 && length(aws_appconfig_deployment_strategy.this) == 0 && length(aws_appconfig_extension.this) == 0 && length(aws_appconfig_extension_association.this) == 0 && length(aws_appconfig_extension_association.events) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(aws_lambda_permission.validator) == 0
    error_message = "Nothing else exists without an input."
  }

  assert {
    condition     = length(module.retrieval_role) == 0 && length(module.monitor_role) == 0 && length(module.extension_role) == 0
    error_message = "No role without a need."
  }

  assert {
    condition     = output.id == "app1234" && output.arn == "arn:aws:appconfig:us-east-1:111122223333:application/app1234" && length(output.environment_ids) == 0 && length(output.profile_ids) == 0 && length(output.strategy_ids) == 0 && length(output.reader_policy_json) == 0 && output.retrieval_role_arn == null
    error_message = "The outputs must name the application."
  }
}

run "nulls" {
  command = apply

  variables {
    tags             = null
    description      = null
    encryption       = null
    old_kms_key_arns = null
    environments     = null
    profiles         = null
    strategies       = null
    extensions       = null
    roles            = null
    alerts           = null
  }

  assert {
    condition     = aws_appconfig_application.this.name == "shop-dev-settings" && length(aws_appconfig_environment.this) == 0 && length(aws_appconfig_deployment.this) == 0 && length(aws_appconfig_extension_association.events) == 0 && length(module.monitor_role) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command = apply

  variables {
    environments = { dev = { description = null, rollback_alarm_arns = null } }
    profiles     = { limits = { description = null, type = null, hosted = { content = "{}", content_type = null, version_label = null, changed_by_hand = null }, s3 = null, parameter = null, secret = null, json_schema = null, validator_function = null, deploy_to = { dev = { strategy = null, version = null } } } }
    strategies   = { slow = { description = null, duration_minutes = 10, growth_percent = 20, growth_type = null, bake_minutes = null } }
    extensions   = { sns = { arn = "arn:aws:appconfig:us-east-1::extension/AWS.AppConfig.DeploymentNotificationsToSns/1", description = null, functions = null, notify = null, parameters = null, attach_to = null } }
    roles        = { retrieval = null, monitor = { role = null, managed_policy_arns = null, permissions_boundary_arn = null } }
    alerts       = { problems = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = null, environments = null, enabled = null } }
  }

  assert {
    condition     = aws_appconfig_configuration_profile.this["limits"].type == "AWS.Freeform" && aws_appconfig_deployment.this["limits/dev"].deployment_strategy_id == "AppConfig.AllAtOnce" && aws_appconfig_deployment_strategy.this["slow"].growth_type == "LINEAR" && aws_appconfig_deployment_strategy.this["slow"].final_bake_time_in_minutes == 10 && toset(keys(aws_appconfig_extension_association.this)) == toset(["sns/application"]) && aws_cloudwatch_event_rule.alert["problems"].state == "ENABLED"
    error_message = "null fields must use the defaults."
  }
}

run "hosted" {
  command   = apply
  state_key = "hosted"

  variables {
    description  = "Settings of the shop."
    tags         = { Team = "orders", Name = "wrong" }
    environments = { web = { description = "Website" }, workers = {} }
    strategies   = { careful = { description = "Slow", duration_minutes = 20, growth_percent = 12.5, growth_type = "EXPONENTIAL", bake_minutes = 15 } }

    profiles = {
      limits = {
        description        = "Limits"
        hosted             = { content = "max: 5", content_type = "application/x-yaml", version_label = "v1.0" }
        json_schema        = jsonencode({ type = "object" })
        validator_function = { arn = "arn:aws:lambda:us-east-1:111122223333:function:check:live" }
        deploy_to          = { web = { strategy = "careful" }, workers = {} }
      }
      "flags.v1" = {
        type               = "feature_flags"
        hosted             = { content = jsonencode({ version = "1", flags = {}, values = {} }) }
        validator_function = { arn = "arn:aws:lambda:us-east-1:111122223333:function:check" }
        deploy_to          = { web = { strategy = "AppConfig.Canary10Percent20Minutes" } }
      }
    }
  }

  assert {
    condition     = aws_appconfig_application.this.description == "Settings of the shop." && aws_appconfig_application.this.tags["Team"] == "orders" && aws_appconfig_application.this.tags["Name"] == "shop-dev-settings" && aws_appconfig_environment.this["web"].name == "web" && aws_appconfig_environment.this["web"].description == "Website" && aws_appconfig_environment.this["web"].tags["Name"] == "shop-dev-settings-web" && length(aws_appconfig_environment.this["web"].monitor) == 0
    error_message = "Description, tags and environments must reach AWS, and the governance tags win."
  }

  assert {
    condition     = aws_appconfig_configuration_profile.this["limits"].location_uri == "hosted" && aws_appconfig_configuration_profile.this["limits"].type == "AWS.Freeform" && aws_appconfig_configuration_profile.this["limits"].kms_key_identifier == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_appconfig_configuration_profile.this["limits"].retrieval_role_arn == null && aws_appconfig_configuration_profile.this["limits"].description == "Limits" && aws_appconfig_configuration_profile.this["limits"].tags["Name"] == "shop-dev-settings-limits"
    error_message = "Hosted content uses your key and needs no role."
  }

  assert {
    condition     = { for validator in aws_appconfig_configuration_profile.this["limits"].validator : validator.type => nonsensitive(validator.content) } == { JSON_SCHEMA = "{\"type\":\"object\"}", LAMBDA = "arn:aws:lambda:us-east-1:111122223333:function:check:live" }
    error_message = "Both checks must reach the profile."
  }

  assert {
    condition     = aws_appconfig_configuration_profile.this["flags.v1"].type == "AWS.AppConfig.FeatureFlags" && length(aws_appconfig_configuration_profile.this["flags.v1"].validator) == 1
    error_message = "Feature flags have their own type."
  }

  assert {
    condition     = aws_lambda_permission.validator["limits"].function_name == "arn:aws:lambda:us-east-1:111122223333:function:check" && aws_lambda_permission.validator["limits"].qualifier == "live" && aws_lambda_permission.validator["limits"].principal == "appconfig.amazonaws.com" && aws_lambda_permission.validator["limits"].action == "lambda:InvokeFunction" && aws_lambda_permission.validator["limits"].source_account == "111122223333" && aws_lambda_permission.validator["flags.v1"].statement_id == "shop-dev-settings-flags-v1" && aws_lambda_permission.validator["flags.v1"].qualifier == null
    error_message = "AppConfig of this account may call the functions."
  }

  assert {
    condition     = nonsensitive(aws_appconfig_hosted_configuration_version.this["limits"].content) == "max: 5" && aws_appconfig_hosted_configuration_version.this["limits"].content_type == "application/x-yaml" && aws_appconfig_hosted_configuration_version.this["limits"].version_label == "v1.0" && aws_appconfig_hosted_configuration_version.this["flags.v1"].content_type == "application/json" && length(aws_appconfig_hosted_configuration_version.first) == 0
    error_message = "The content must reach the hosted store."
  }

  assert {
    condition     = toset(keys(aws_appconfig_deployment.this)) == toset(["flags.v1/web", "limits/web", "limits/workers"]) && aws_appconfig_deployment.this["limits/web"].configuration_version == "7" && aws_appconfig_deployment.this["limits/web"].deployment_strategy_id == "str1234" && aws_appconfig_deployment.this["limits/workers"].deployment_strategy_id == "AppConfig.AllAtOnce" && aws_appconfig_deployment.this["flags.v1/web"].deployment_strategy_id == "AppConfig.Canary10Percent20Minutes"
    error_message = "Each environment gets the version that was just created."
  }

  assert {
    condition     = aws_appconfig_deployment.this["limits/web"].kms_key_identifier == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_appconfig_deployment.this["limits/web"].application_id == "app1234" && aws_appconfig_deployment.this["limits/web"].environment_id == "env1234" && aws_appconfig_deployment.this["limits/web"].configuration_profile_id == "pro1234" && aws_appconfig_deployment.this["limits/web"].tags["Name"] == "shop-dev-settings-limits-web"
    error_message = "A deployment uses your key."
  }

  assert {
    condition     = aws_appconfig_deployment_strategy.this["careful"].name == "shop-dev-settings-careful" && aws_appconfig_deployment_strategy.this["careful"].description == "Slow" && aws_appconfig_deployment_strategy.this["careful"].deployment_duration_in_minutes == 20 && aws_appconfig_deployment_strategy.this["careful"].growth_factor == 12.5 && aws_appconfig_deployment_strategy.this["careful"].growth_type == "EXPONENTIAL" && aws_appconfig_deployment_strategy.this["careful"].final_bake_time_in_minutes == 15 && aws_appconfig_deployment_strategy.this["careful"].replicate_to == "NONE" && aws_appconfig_deployment_strategy.this["careful"].tags["Name"] == "shop-dev-settings-careful"
    error_message = "Every field of an own strategy must reach AWS."
  }

  assert {
    condition     = output.environment_ids == tomap({ web = "env1234", workers = "env1234" }) && output.profile_ids == tomap({ "flags.v1" = "pro1234", limits = "pro1234" }) && output.strategy_ids == tomap({ careful = "str1234" })
    error_message = "The outputs must list the IDs."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json["web"]) == { Version = "2012-10-17", Statement = [{ Sid = "ReadConfiguration", Effect = "Allow", Action = ["appconfig:GetLatestConfiguration", "appconfig:StartConfigurationSession"], Resource = ["arn:aws:appconfig:us-east-1:111122223333:application/app1234/environment/env1234/configuration/*"] }, { Sid = "DecryptConfiguration", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], Condition = { StringLike = { "kms:EncryptionContext:aws:appconfig:deployment:arn" = ["arn:aws:appconfig:us-east-1:111122223333:application/app1234/environment/env1234/deployment/*"] } } }] }
    error_message = "A reader sees only its environment, and uses the key only for it."
  }
}

run "hosted_off" {
  command   = apply
  state_key = "hosted"

  assert {
    condition     = length(aws_appconfig_environment.this) == 0 && length(aws_appconfig_deployment.this) == 0 && length(aws_appconfig_hosted_configuration_version.this) == 0 && length(aws_appconfig_deployment_strategy.this) == 0 && length(aws_lambda_permission.validator) == 0 && aws_appconfig_application.this.name == "shop-dev-settings"
    error_message = "Everything can go, and the application stays."
  }
}

run "changed_by_hand" {
  command   = apply
  state_key = "hand"

  variables {
    environments = { web = {} }
    profiles     = { flags = { type = "feature_flags", hosted = { content = jsonencode({ version = "1", flags = {}, values = { a = { enabled = true } } }), changed_by_hand = true }, deploy_to = { web = { strategy = "AppConfig.AllAtOnce" } } } }
  }

  assert {
    condition     = length(aws_appconfig_hosted_configuration_version.this) == 0 && length(aws_appconfig_deployment.this) == 0 && toset(keys(aws_appconfig_hosted_configuration_version.first)) == toset(["flags"]) && toset(keys(aws_appconfig_deployment.first)) == toset(["flags/web"])
    error_message = "Terraform makes only the first version and its deployment."
  }

  assert {
    condition     = aws_appconfig_deployment.first["flags/web"].configuration_version == "7" && aws_appconfig_deployment.first["flags/web"].deployment_strategy_id == "AppConfig.AllAtOnce" && aws_appconfig_deployment.first["flags/web"].kms_key_identifier == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_appconfig_deployment.first["flags/web"].application_id == "app1234" && aws_appconfig_deployment.first["flags/web"].environment_id == "env1234" && aws_appconfig_deployment.first["flags/web"].tags["Name"] == "shop-dev-settings-flags-web"
    error_message = "The first deployment is like every other."
  }
}

run "changed_by_hand_again" {
  command   = apply
  state_key = "hand"

  variables {
    encryption   = "aws_key"
    kms_key_arn  = null
    environments = { web = {} }
    profiles     = { flags = { type = "feature_flags", hosted = { content = jsonencode({ version = "1", flags = {}, values = { a = { enabled = false } } }), changed_by_hand = true }, deploy_to = { web = { strategy = "AppConfig.Linear20PercentEvery6Minutes" } } } }
  }

  assert {
    condition     = jsondecode(nonsensitive(aws_appconfig_hosted_configuration_version.first["flags"].content)).values.a.enabled && aws_appconfig_deployment.first["flags/web"].deployment_strategy_id == "AppConfig.AllAtOnce" && aws_appconfig_deployment.first["flags/web"].kms_key_identifier == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    error_message = "A later change in the code must not touch what people changed in the console, also not with a new strategy or key."
  }
}

run "own_strategy_by_hand" {
  command = apply

  variables {
    environments = { web = {} }
    profiles     = { flags = { type = "feature_flags", hosted = { content = jsonencode({ version = "1", flags = {}, values = { a = { enabled = true } } }), changed_by_hand = true }, deploy_to = { web = { strategy = "slow" } } } }
    strategies   = { slow = { duration_minutes = 0, growth_percent = 100, bake_minutes = 0 } }
  }

  assert {
    condition     = aws_appconfig_deployment.first["flags/web"].deployment_strategy_id == "str1234"
    error_message = "An own strategy works here too."
  }
}

run "new_key" {
  command = apply

  variables {
    old_kms_key_arns = ["arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"]
    environments     = { web = {} }
  }

  assert {
    condition     = jsondecode(output.reader_policy_json["web"]).Statement[1].Resource == ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"]
    error_message = "Apps must still read what was deployed with the old key."
  }
}

run "from_own_key_to_aws_key" {
  command = apply

  variables {
    encryption       = "aws_key"
    kms_key_arn      = null
    old_kms_key_arns = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"]
    environments     = { web = {} }
  }

  assert {
    condition     = jsondecode(output.reader_policy_json["web"]).Statement[1].Resource == ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"]
    error_message = "The old key must also work after a change to the key of AWS."
  }
}

run "setup_stored_content" {
  command   = apply
  state_key = "stored"

  module {
    source = "./tests/stored-content"
  }

  variables {
    content        = "{\"flags\":{\"a\":{\"name\":\"A\"}},\"version\":\"1\"}"
    stored_content = "{\"flags\":{\"a\":{\"_createdAt\":\"2026-12-24T10:00:00Z\",\"_updatedAt\":\"2026-12-24T10:00:00Z\",\"name\":\"A\"}},\"version\":\"1\"}"
  }
}

run "content_as_aws_returns_it" {
  command   = apply
  state_key = "stored"

  variables {
    environments = { web = {} }
    profiles     = { flags = { type = "feature_flags", hosted = { content = "{\"flags\":{\"a\":{\"name\":\"A\"}},\"version\":\"1\"}" }, deploy_to = { web = {} } } }
  }

  assert {
    condition     = nonsensitive(aws_appconfig_hosted_configuration_version.this["flags"].content) == "{\"flags\":{\"a\":{\"_createdAt\":\"2026-12-24T10:00:00Z\",\"_updatedAt\":\"2026-12-24T10:00:00Z\",\"name\":\"A\"}},\"version\":\"1\"}" && terraform_data.content["flags"].input == sha256("{\"flags\":{\"a\":{\"name\":\"A\"}},\"version\":\"1\"}")
    error_message = "The fields that AWS adds to flags must not make a new version."
  }
}

run "new_content" {
  command   = apply
  state_key = "stored"

  variables {
    environments = { web = {} }
    profiles     = { flags = { type = "feature_flags", hosted = { content = "{\"flags\":{\"a\":{\"name\":\"B\"}},\"version\":\"1\"}" }, deploy_to = { web = {} } } }
  }

  assert {
    condition     = nonsensitive(aws_appconfig_hosted_configuration_version.this["flags"].content) == "{\"flags\":{\"a\":{\"name\":\"B\"}},\"version\":\"1\"}"
    error_message = "New content in the code must make a new version."
  }
}

run "sources" {
  command   = apply
  state_key = "sources"

  variables {
    environments = { web = {} }

    profiles = {
      prices = { s3 = { bucket_arn = "arn:aws:s3:::shop-settings", key = "web/prices.json" }, deploy_to = { web = { version = "3sL4kqtJlcpXroDTDmJ" } } }
      hours  = { parameter = { arn = "arn:aws:ssm:us-east-1:111122223333:parameter/shop/hours" }, deploy_to = { web = { version = "2" } } }
      login  = { secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/login-x-AbC123" }, json_schema = "{\"type\":\"object\"}" }
    }

    roles = {
      retrieval = { kms_key_arns = ["arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"], managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }
    }
  }

  assert {
    condition     = { for name, profile in aws_appconfig_configuration_profile.this : name => profile.location_uri } == { prices = "s3://shop-settings/web/prices.json", hours = "arn:aws:ssm:us-east-1:111122223333:parameter/shop/hours", login = "secretsmanager://shop/login-x" }
    error_message = "Each source must have the address that AWS wants."
  }

  assert {
    condition     = alltrue([for profile in values(aws_appconfig_configuration_profile.this) : profile.retrieval_role_arn == "arn:aws:iam::111122223333:role/mocked" && profile.kms_key_identifier == null]) && output.retrieval_role_arn == "arn:aws:iam::111122223333:role/mocked" && module.retrieval_role[0].name == "shop-dev-settings-appconfig-retrieval-us-east-1"
    error_message = "AppConfig reads the sources with the role of the module."
  }

  assert {
    condition = { for sid, statement in local.retrieval_statements : sid => jsonencode([statement.actions, statement.resources]) } == {
      ReadFiles      = jsonencode([["s3:GetObject", "s3:GetObjectVersion"], ["arn:aws:s3:::shop-settings/web/prices.json"]])
      ReadBuckets    = jsonencode([["s3:GetBucketLocation", "s3:GetBucketVersioning", "s3:ListBucket", "s3:ListBucketVersions"], ["arn:aws:s3:::shop-settings"]])
      ListBuckets    = jsonencode([["s3:ListAllMyBuckets"], ["*"]])
      ReadParameters = jsonencode([["ssm:GetParameter"], ["arn:aws:ssm:us-east-1:111122223333:parameter/shop/hours"]])
      ReadSecrets    = jsonencode([["secretsmanager:GetSecretValue"], ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/login-x-AbC123"]])
      DecryptSources = jsonencode([["kms:Decrypt"], ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"]])
    }
    error_message = "The role reads only these sources."
  }

  assert {
    condition     = aws_appconfig_deployment.this["prices/web"].configuration_version == "3sL4kqtJlcpXroDTDmJ" && aws_appconfig_deployment.this["hours/web"].configuration_version == "2" && toset(keys(aws_appconfig_deployment.this)) == toset(["hours/web", "prices/web"]) && length(aws_appconfig_hosted_configuration_version.this) == 0
    error_message = "The given version is deployed, and nothing is hosted."
  }
}

run "sources_off" {
  command   = apply
  state_key = "sources"

  variables {
    environments = { web = {} }
  }

  assert {
    condition     = length(module.retrieval_role) == 0 && length(aws_appconfig_configuration_profile.this) == 0 && output.retrieval_role_arn == null && length(aws_appconfig_environment.this) == 1
    error_message = "Without a source the role goes, and the rest stays."
  }
}

run "aws_key" {
  command = apply

  variables {
    environments = { web = {} }

    profiles = {
      prices = { s3 = { bucket_arn = "arn:aws:s3:::shop-settings", key = "web/prices.json" }, deploy_to = { web = { version = "3sL4kqtJlcpXroDTDmJ" } } }
      hours  = { parameter = { arn = "arn:aws:ssm:us-east-1:111122223333:parameter/shop/hours" }, deploy_to = { web = { version = "2" } } }
      login  = { secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/login-x-AbC123" }, json_schema = "{\"type\":\"object\"}" }
    }

    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = length(data.aws_kms_key.this) == 0 && aws_appconfig_deployment.this["hours/web"].kms_key_identifier == null && !contains(keys(local.retrieval_statements), "DecryptSources") && length(jsondecode(output.reader_policy_json["web"]).Statement) == 1
    error_message = "With the key of AWS nobody needs a right on a key."
  }
}

run "own_roles" {
  command = apply

  variables {
    environments = { web = {} }

    profiles = {
      prices = { s3 = { bucket_arn = "arn:aws:s3:::shop-settings", key = "web/prices.json" }, deploy_to = { web = { version = "3sL4kqtJlcpXroDTDmJ" } } }
      hours  = { parameter = { arn = "arn:aws:ssm:us-east-1:111122223333:parameter/shop/hours" }, deploy_to = { web = { version = "2" } } }
      login  = { secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/login-x-AbC123" }, json_schema = "{\"type\":\"object\"}" }
    }

    extensions = { check = { functions = { PRE_START_DEPLOYMENT = "arn:aws:lambda:us-east-1:111122223333:function:f" } } }
    roles = {
      retrieval = { role = { arn = "arn:aws:iam::111122223333:role/read" } }
      monitor   = { role = { arn = "arn:aws:iam::111122223333:role/look" } }
      extension = { role = { arn = "arn:aws:iam::111122223333:role/call" } }
    }
  }

  assert {
    condition     = length(module.retrieval_role) == 0 && length(module.monitor_role) == 0 && length(module.extension_role) == 0 && aws_appconfig_configuration_profile.this["hours"].retrieval_role_arn == "arn:aws:iam::111122223333:role/read" && local.role_arns.monitor == "arn:aws:iam::111122223333:role/look" && one([for point in aws_appconfig_extension.this["check"].action_point : one(point.action).role_arn]) == "arn:aws:iam::111122223333:role/call"
    error_message = "Own roles are used, and the module makes none."
  }
}

run "monitors" {
  command   = apply
  state_key = "monitors"

  variables {
    environments = { web = { rollback_alarm_arns = ["arn:aws:cloudwatch:us-east-1:111122223333:alarm:errors", "arn:aws:cloudwatch:us-east-1:111122223333:alarm:slow page"] }, workers = {} }
  }

  assert {
    condition     = { for monitor in aws_appconfig_environment.this["web"].monitor : monitor.alarm_arn => monitor.alarm_role_arn } == { "arn:aws:cloudwatch:us-east-1:111122223333:alarm:errors" = "arn:aws:iam::111122223333:role/mocked", "arn:aws:cloudwatch:us-east-1:111122223333:alarm:slow page" = "arn:aws:iam::111122223333:role/mocked" } && length(aws_appconfig_environment.this["workers"].monitor) == 0 && module.monitor_role[0].name == "shop-dev-settings-appconfig-monitor-us-east-1"
    error_message = "AppConfig looks at both alarms with the role of the module."
  }
}

run "monitors_off" {
  command   = apply
  state_key = "monitors"

  variables {
    environments = { web = {}, workers = {} }
  }

  assert {
    condition     = length(module.monitor_role) == 0 && length(aws_appconfig_environment.this["web"].monitor) == 0 && aws_appconfig_environment.this["web"].name == "web"
    error_message = "Without alarms the role goes, and the environment stays."
  }
}

run "extensions" {
  command   = apply
  state_key = "extensions"

  variables {
    environments = { web = {} }
    profiles     = { limits = { hosted = { content = "{}" } } }

    extensions = {
      check = {
        description = "Checks"
        functions   = { PRE_START_DEPLOYMENT = "arn:aws:lambda:us-east-1:111122223333:function:f:live", AT_DEPLOYMENT_TICK = "arn:aws:lambda:us-east-1:111122223333:function:g" }
        notify      = { ON_DEPLOYMENT_COMPLETE = "arn:aws:sns:us-east-1:111122223333:t", ON_DEPLOYMENT_START = "arn:aws:sqs:us-east-1:111122223333:q", ON_DEPLOYMENT_STEP = "arn:aws:events:us-east-1:111122223333:event-bus/default" }
        parameters  = { bucket = "b" }
        attach_to   = ["application", "environment/web", "profile/limits"]
      }
      jobs = { arn = "arn:aws:appconfig:us-east-1::extension/AWS.AppConfig.DeploymentNotificationsToSns/1", parameters = { topicArn = "arn:aws:sns:us-east-1:111122223333:t" } }
      tell = { notify = { ON_DEPLOYMENT_ROLLED_BACK = "arn:aws:sns:us-east-1:111122223333:t" } }
    }
  }

  assert {
    condition     = toset(keys(aws_appconfig_extension.this)) == toset(["check", "tell"]) && can(regex("^shop-dev-settings-check-[0-9a-f]{6}$", aws_appconfig_extension.this["check"].name)) && aws_appconfig_extension.this["check"].description == "Checks" && aws_appconfig_extension.this["check"].tags["Name"] == aws_appconfig_extension.this["check"].name && one(aws_appconfig_extension.this["check"].parameter).name == "bucket"
    error_message = "An own extension has a name that changes with its content."
  }

  assert {
    condition = { for point in aws_appconfig_extension.this["check"].action_point : point.point => jsonencode([one(point.action).name, one(point.action).uri, one(point.action).role_arn]) } == {
      PRE_START_DEPLOYMENT   = jsonencode(["check-pre-start-deployment", "arn:aws:lambda:us-east-1:111122223333:function:f:live", "arn:aws:iam::111122223333:role/mocked"])
      AT_DEPLOYMENT_TICK     = jsonencode(["check-at-deployment-tick", "arn:aws:lambda:us-east-1:111122223333:function:g", "arn:aws:iam::111122223333:role/mocked"])
      ON_DEPLOYMENT_COMPLETE = jsonencode(["check-on-deployment-complete", "arn:aws:sns:us-east-1:111122223333:t", null])
      ON_DEPLOYMENT_START    = jsonencode(["check-on-deployment-start", "arn:aws:sqs:us-east-1:111122223333:q", null])
      ON_DEPLOYMENT_STEP     = jsonencode(["check-on-deployment-step", "arn:aws:events:us-east-1:111122223333:event-bus/default", null])
    }
    error_message = "Functions are called with the role, topics and queues without one."
  }

  assert {
    condition = { for key, association in aws_appconfig_extension_association.this : key => jsonencode([association.extension_arn, association.resource_arn, association.parameters]) } == {
      "check/application"     = jsonencode(["arn:aws:appconfig:us-east-1:111122223333:extension/ext1234/1", "arn:aws:appconfig:us-east-1:111122223333:application/app1234", { bucket = "b" }])
      "check/environment/web" = jsonencode(["arn:aws:appconfig:us-east-1:111122223333:extension/ext1234/1", "arn:aws:appconfig:us-east-1:111122223333:application/app1234/environment/env1234", { bucket = "b" }])
      "check/profile/limits"  = jsonencode(["arn:aws:appconfig:us-east-1:111122223333:extension/ext1234/1", "arn:aws:appconfig:us-east-1:111122223333:application/app1234/configurationprofile/pro1234", { bucket = "b" }])
      "jobs/application"      = jsonencode(["arn:aws:appconfig:us-east-1::extension/AWS.AppConfig.DeploymentNotificationsToSns/1", "arn:aws:appconfig:us-east-1:111122223333:application/app1234", { topicArn = "arn:aws:sns:us-east-1:111122223333:t" }])
      "tell/application"      = jsonencode(["arn:aws:appconfig:us-east-1:111122223333:extension/ext1234/1", "arn:aws:appconfig:us-east-1:111122223333:application/app1234", {}])
    }
    error_message = "Each extension is attached where it should be."
  }

  assert {
    condition     = module.extension_role[0].name == "shop-dev-settings-appconfig-extension-us-east-1"
    error_message = "One role calls all functions."
  }
}

run "extensions_off" {
  command   = apply
  state_key = "extensions"

  variables {
    environments = { web = {} }
    extensions   = { tell = { notify = { ON_DEPLOYMENT_ROLLED_BACK = "arn:aws:sns:us-east-1:111122223333:t" } } }
  }

  assert {
    condition     = toset(keys(aws_appconfig_extension.this)) == toset(["tell"]) && length(module.extension_role) == 0 && length(aws_appconfig_extension_association.this) == 1
    error_message = "A topic needs no role, so the role goes."
  }
}

run "alerts" {
  command   = apply
  state_key = "alerts"

  variables {
    environments = { web = {}, workers = {} }
    alerts = {
      problems = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
      all      = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:other", events = ["completed", "rolled_back", "started"], environments = ["web"], enabled = false }
    }
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["problems"].event_pattern) == { source = ["aws.appconfig"], "detail-type" = ["On Deployment Rollback", "On Deployment Rolled Back"], detail = { Application = { Id = ["app1234"] } } }
    error_message = "The rule must see only rollbacks of this application."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern) == { source = ["aws.appconfig"], "detail-type" = ["On Deployment Complete", "On Deployment Rollback", "On Deployment Rolled Back", "On Deployment Start"], detail = { Application = { Id = ["app1234"] }, Environment = { Name = ["web"] } } } && aws_cloudwatch_event_rule.alert["all"].state == "DISABLED" && aws_cloudwatch_event_rule.alert["problems"].state == "ENABLED"
    error_message = "All events of one environment can be chosen, and an alert can be paused."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["problems"].name == "shop-dev-settings-appconfig-problems" && aws_cloudwatch_event_rule.alert["problems"].event_bus_name == "default" && aws_cloudwatch_event_rule.alert["problems"].tags["Name"] == "shop-dev-settings-appconfig-problems" && aws_cloudwatch_event_target.alert["problems"].arn == "arn:aws:sns:us-east-1:111122223333:alerts" && aws_cloudwatch_event_target.alert["problems"].rule == "shop-dev-settings-appconfig-problems"
    error_message = "Name, bus, tags and target of the rule."
  }

  assert {
    condition     = aws_appconfig_extension_association.events[0].extension_arn == "arn:aws:appconfig:us-east-1::extension/AWS.AppConfig.DeploymentNotificationsToEventBridge/1" && aws_appconfig_extension_association.events[0].resource_arn == "arn:aws:appconfig:us-east-1:111122223333:application/app1234"
    error_message = "AWS sends events only with its extension."
  }
}

run "alerts_off" {
  command   = apply
  state_key = "alerts"

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) == 0 && length(aws_cloudwatch_event_target.alert) == 0 && length(aws_appconfig_extension_association.events) == 0 && aws_appconfig_application.this.name == "shop-dev-settings"
    error_message = "Without alerts the rules and events go."
  }
}

run "china" {
  command   = apply
  providers = { aws = aws.china }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    alerts      = { problems = { sns_topic_arn = "arn:aws-cn:sns:cn-north-1:111122223333:alerts" } }
  }

  assert {
    condition     = aws_appconfig_extension_association.events[0].extension_arn == "arn:aws-cn:appconfig:cn-north-1::extension/AWS.AppConfig.DeploymentNotificationsToEventBridge/1"
    error_message = "ARNs must use the partition and Region of the provider."
  }
}

run "limits" {
  command = apply

  variables {
    name         = "a234567890123456789012345678901234567890123456789012345"
    environments = { "A_1-b" = { rollback_alarm_arns = [for number in range(5) : "arn:aws:cloudwatch:us-east-1:111122223333:alarm:a${number}"] } }
    profiles     = { "A_1.b" = { hosted = { content = "x", content_type = "text/plain", version_label = "${join("", [for number in range(63) : "1"])}a" } } }
  }

  assert {
    condition     = length(aws_appconfig_application.this.name) == 64 && length(aws_appconfig_environment.this["A_1-b"].monitor) == 5
    error_message = "The longest values must work."
  }
}

run "bad_application" {
  command         = plan
  expect_failures = [var.application]


  variables {
    application = "Shop"
  }
}

run "bad_environment" {
  command         = plan
  expect_failures = [var.environment]


  variables {
    environment = "production"
  }
}

run "bad_name" {
  command         = plan
  expect_failures = [var.name]


  variables {
    name = "settings_1"
  }
}

run "long_name" {
  command         = plan
  expect_failures = [var.name]


  variables {
    name = "a2345678901234567890123456789012345678901234567890123456"
  }
}

run "too_many_tags" {
  command         = plan
  expect_failures = [var.tags]


  variables {
    tags = { for number in range(47) : "tag${number}" => "x" }
  }
}

run "bad_tag" {
  command         = plan
  expect_failures = [var.tags]


  variables {
    tags = { "a#b" = "x" }
  }
}

run "aws_tag" {
  command         = plan
  expect_failures = [var.tags]


  variables {
    tags = { "AWS:x" = "x" }
  }
}

run "long_description" {
  command         = plan
  expect_failures = [var.description]


  variables {
    description = join("", [for number in range(513) : "xx"])
  }
}

run "bad_encryption" {
  command         = plan
  expect_failures = [var.encryption]


  variables {
    encryption = "off"
  }
}

run "key_alias" {
  command         = plan
  expect_failures = [var.kms_key_arn]


  variables {
    kms_key_arn = "alias/settings"
  }
}

run "missing_key" {
  command         = plan
  expect_failures = [var.kms_key_arn]


  variables {
    kms_key_arn = null
  }
}

run "bad_old_key" {
  command         = plan
  expect_failures = [var.old_kms_key_arns]

  variables {
    old_kms_key_arns = ["alias/settings"]
  }
}

run "bad_environment_name" {
  command         = plan
  expect_failures = [var.environments]


  variables {
    environments = { "a b" = {} }
  }
}

run "too_many_alarms" {
  command         = plan
  expect_failures = [var.environments]


  variables {
    environments = { web = { rollback_alarm_arns = [for number in range(6) : "arn:aws:cloudwatch:us-east-1:111122223333:alarm:a${number}"] } }
  }
}

run "bad_alarm" {
  command         = plan
  expect_failures = [var.environments]


  variables {
    environments = { web = { rollback_alarm_arns = ["errors"] } }
  }
}

run "longest_profile_name" {
  command = plan

  variables {
    name         = "a234567890123456789012345678901234567890123456789012345"
    environments = { (join("", [for number in range(64) : "e"])) = {} }
    profiles = {
      (join("", [for number in range(128) : "p"])) = {
        hosted             = { content = "{}" }
        validator_function = { arn = "arn:aws:lambda:us-east-1:111122223333:function:check" }
        deploy_to          = { (join("", [for number in range(64) : "e"])) = {} }
      }
    }
  }

  assert {
    condition     = length(one(values(aws_appconfig_configuration_profile.this)).name) == 128 && length(one(values(aws_lambda_permission.validator)).statement_id) == 100 && length(one(values(aws_appconfig_deployment.this)).tags["Name"]) == 256
    error_message = "AWS takes 128 characters for a profile, 100 for the permission and 256 for a tag."
  }
}

run "bad_profile_type" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { hosted = { content = "{}" }, type = "AWS.Freeform" } }
  }
}

run "bad_profile_name" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    profiles = { "a/b" = { hosted = { content = "{}" } } }
  }
}

run "long_profile_name" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    profiles = { (join("", [for number in range(129) : "p"])) = { hosted = { content = "{}" } } }
  }
}

run "no_source" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { description = "x" } }
  }
}

run "two_sources" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { hosted = { content = "{}" }, parameter = { arn = "arn:aws:ssm:us-east-1:111122223333:parameter/a" } } }
  }
}

run "content_is_not_json" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { hosted = { content = "a: 1" } } }
  }
}

run "bad_content_type" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { hosted = { content = "a", content_type = "yaml" } } }
  }
}

run "version_label_is_a_number" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { hosted = { content = "{}", version_label = "12" } } }
  }
}

run "flags_without_version" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { hosted = { content = "{}" }, type = "feature_flags" } }
  }
}

run "flags_with_schema" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { hosted = { content = "{\"version\":\"1\"}" }, type = "feature_flags", json_schema = "{}" } }
  }
}

run "flags_from_s3" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { s3 = { bucket_arn = "arn:aws:s3:::b-1", key = "f.json" }, type = "feature_flags" } }
  }
}

run "bad_bucket" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { s3 = { bucket_arn = "shop", key = "f.json" } } }
  }
}

run "bad_file" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { s3 = { bucket_arn = "arn:aws:s3:::shop", key = "folder/*" } } }
  }
}

run "bad_parameter" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { parameter = { arn = "/shop/hours" } } }
  }
}

run "secret_without_ending" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { secret = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login" } } }
  }
}

run "bad_schema" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { hosted = { content = "{}" }, json_schema = "object" } }
  }
}

run "bad_validator" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { hosted = { content = "{}" }, validator_function = { arn = "check" } } }
  }
}

run "unknown_environment" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { hosted = { content = "{}" }, deploy_to = { mobile = {} } } }
  }
}

run "unknown_strategy" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { hosted = { content = "{}" }, deploy_to = { web = { strategy = "careful" } } } }
  }
}

run "version_with_hosted" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { hosted = { content = "{}" }, deploy_to = { web = { version = "3" } } } }
  }
}

run "parameter_without_version" {
  command         = plan
  expect_failures = [var.profiles]


  variables {
    environments = { web = {} }
    profiles     = { p = { parameter = { arn = "arn:aws:ssm:us-east-1:111122223333:parameter/a" }, deploy_to = { web = {} } } }
  }
}

run "bad_strategy_name" {
  command         = plan
  expect_failures = [var.strategies]


  variables {
    strategies = { Slow = { duration_minutes = 1, growth_percent = 10 } }
  }
}

run "bad_strategy_duration" {
  command         = plan
  expect_failures = [var.strategies]


  variables {
    strategies = { slow = { duration_minutes = 1441, growth_percent = 10 } }
  }
}

run "bad_strategy_growth" {
  command         = plan
  expect_failures = [var.strategies]


  variables {
    strategies = { slow = { duration_minutes = 1, growth_percent = 0 } }
  }
}

run "bad_strategy_growth_type" {
  command         = plan
  expect_failures = [var.strategies]


  variables {
    strategies = { slow = { duration_minutes = 1, growth_percent = 10, growth_type = "FAST" } }
  }
}

run "bad_extension_label" {
  command         = plan
  expect_failures = [var.extensions]


  variables {
    extensions = { Check = { notify = { ON_DEPLOYMENT_START = "arn:aws:sns:us-east-1:111122223333:t" } } }
  }
}

run "empty_extension" {
  command         = plan
  expect_failures = [var.extensions]


  variables {
    extensions = { check = {} }
  }
}

run "extension_arn_and_functions" {
  command         = plan
  expect_failures = [var.extensions]


  variables {
    extensions = { check = { arn = "arn:aws:appconfig:us-east-1::extension/AWS.AppConfig.DeploymentNotificationsToSns/1", notify = { ON_DEPLOYMENT_START = "arn:aws:sns:us-east-1:111122223333:t" } } }
  }
}

run "bad_action_point" {
  command         = plan
  expect_failures = [var.extensions]


  variables {
    extensions = { check = { notify = { PRE_START_DEPLOYMENT = "arn:aws:sns:us-east-1:111122223333:t" } } }
  }
}

run "action_point_twice" {
  command         = plan
  expect_failures = [var.extensions]


  variables {
    extensions = { check = { functions = { ON_DEPLOYMENT_START = "arn:aws:lambda:us-east-1:111122223333:function:f" }, notify = { ON_DEPLOYMENT_START = "arn:aws:sns:us-east-1:111122223333:t" } } }
  }
}

run "bad_extension_target" {
  command         = plan
  expect_failures = [var.extensions]


  variables {
    extensions = { check = { notify = { ON_DEPLOYMENT_START = "arn:aws:events:us-east-1:111122223333:event-bus/own" } } }
  }
}

run "bad_extension_parameter" {
  command         = plan
  expect_failures = [var.extensions]


  variables {
    extensions = { check = { notify = { ON_DEPLOYMENT_START = "arn:aws:sns:us-east-1:111122223333:t" }, parameters = { "a/b" = "x" } } }
  }
}

run "unknown_attachment" {
  command         = plan
  expect_failures = [var.extensions]


  variables {
    extensions = { check = { notify = { ON_DEPLOYMENT_START = "arn:aws:sns:us-east-1:111122223333:t" }, attach_to = ["profile/limits"] } }
  }
}

run "bad_role" {
  command         = plan
  expect_failures = [var.roles]


  variables {
    roles = { monitor = { role = { arn = "mine" } } }
  }
}

run "role_with_boundary" {
  command         = plan
  expect_failures = [var.roles]


  variables {
    roles = { monitor = { role = { arn = "arn:aws:iam::111122223333:role/mine" }, permissions_boundary_arn = "arn:aws:iam::111122223333:policy/b" } }
  }
}

run "bad_managed_policy" {
  command         = plan
  expect_failures = [var.roles]


  variables {
    roles = { extension = { managed_policy_arns = ["ReadOnly"] } }
  }
}

run "bad_source_key" {
  command         = plan
  expect_failures = [var.roles]


  variables {
    roles = { retrieval = { kms_key_arns = ["alias/source"] } }
  }
}

run "source_key_with_aws_key" {
  command         = plan
  expect_failures = [var.roles]


  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    roles       = { retrieval = { kms_key_arns = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"] } }
  }
}

run "bad_alert_label" {
  command         = plan
  expect_failures = [var.alerts]


  variables {
    alerts = { "On Call" = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }
}

run "bad_alert_topic" {
  command         = plan
  expect_failures = [var.alerts]


  variables {
    alerts = { problems = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" } }
  }
}

run "bad_alert_event" {
  command         = plan
  expect_failures = [var.alerts]


  variables {
    alerts = { problems = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["failed"] } }
  }
}

run "unknown_alert_environment" {
  command         = plan
  expect_failures = [var.alerts]


  variables {
    alerts = { problems = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", environments = ["web"] } }
  }
}

run "secret_of_another_account" {
  command         = plan
  expect_failures = [aws_appconfig_configuration_profile.this]


  variables {
    environments = { web = {} }
    profiles     = { p = { secret = { arn = "arn:aws:secretsmanager:us-east-1:444455556666:secret:login-AbC123" } } }
  }
}

run "function_of_another_region" {
  command         = plan
  expect_failures = [aws_lambda_permission.validator]


  variables {
    environments = { web = {} }
    profiles     = { p = { hosted = { content = "{}" }, validator_function = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:check" } } }
  }
}

run "key_of_another_region" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]


  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }
}

run "disabled_key" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
}

run "key_of_aws" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
}

run "asymmetric_key" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
}

run "signing_key" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }
}

run "key_of_another_account" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "444455556666"
    }
  }
}
