variables {
  application = "shop"
  environment = "dev"
  name        = "api"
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
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_ssm_parameter" {
    defaults = { arn = "arn:aws:ssm:us-east-1:111122223333:parameter/shop/dev/api/mocked" }
  }

  mock_resource "aws_cloudcontrolapi_resource" {
    defaults = { id = "/shop/dev/api/port" }
  }
}

run "defaults" {
  command = apply

  variables {
    parameters = { log-level = { value = "info" } }
  }

  assert {
    condition     = aws_ssm_parameter.this["log-level"].name == "/shop/dev/api/log-level" && aws_ssm_parameter.this["log-level"].type == "String" && aws_ssm_parameter.this["log-level"].insecure_value == "info" && aws_ssm_parameter.this["log-level"].tier == "Standard" && aws_ssm_parameter.this["log-level"].data_type == "text" && aws_ssm_parameter.this["log-level"].description == null && aws_ssm_parameter.this["log-level"].allowed_pattern == null && aws_ssm_parameter.this["log-level"].overwrite == null
    error_message = "A setting must be a free String below the path, and must not replace a parameter that somebody else made."
  }

  assert {
    condition     = aws_ssm_parameter.this["log-level"].tags == tomap({ Application = "shop", Environment = "dev", Name = "/shop/dev/api/log-level", ManagedBy = "Terraform" })
    error_message = "The parameter must have the governance tags."
  }

  assert {
    condition     = length(aws_ssm_parameter.secret) == 0 && length(aws_cloudcontrolapi_resource.this) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(data.aws_kms_key.this) == 0
    error_message = "No secret, no key, no alert."
  }

  assert {
    condition     = output.ids == tomap({ log-level = "/shop/dev/api/log-level" }) && output.arns == tomap({ log-level = "arn:aws:ssm:us-east-1:111122223333:parameter/shop/dev/api/mocked" }) && output.secret_writer_policy_json == null
    error_message = "The outputs must name the parameter."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "ReadParameters", Effect = "Allow", Action = ["ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath"], Resource = ["arn:aws:ssm:us-east-1:111122223333:parameter/shop/dev/api", "arn:aws:ssm:us-east-1:111122223333:parameter/shop/dev/api/*"] }] }
    error_message = "The reader reads only below this path, and needs no key without secrets."
  }
}

run "nothing" {
  command = plan

  assert {
    condition     = length(aws_ssm_parameter.this) == 0 && length(output.ids) == 0
    error_message = "Without inputs there is no parameter."
  }
}

run "nulls" {
  command = apply

  variables {
    tags        = null
    parameters  = { a = { value = "1", values = null, description = null, data_type = null, allowed_pattern = null, tier = null, policies = null } }
    secrets     = null
    encryption  = null
    kms_key_arn = null
    alerts      = null
  }

  assert {
    condition     = aws_ssm_parameter.this["a"].tier == "Standard" && aws_ssm_parameter.this["a"].data_type == "text" && length(aws_ssm_parameter.secret) == 0
    error_message = "null must be the same as not set."
  }
}

run "nulls_secrets" {
  command = apply

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { a = { description = null, data_type = null, tier = null } }
    alerts      = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = null, keys = null, enabled = null } }
  }

  assert {
    condition     = aws_ssm_parameter.secret["a"].tier == "Standard" && aws_ssm_parameter.secret["a"].data_type == "text" && aws_cloudwatch_event_rule.alert["a"].state == "ENABLED"
    error_message = "null must be the same as not set."
  }
}

run "settings" {
  command = apply

  variables {
    tags = { Team = "orders", Environment = "wrong" }
    parameters = {
      "database/host" = { value = "db", description = "Host", allowed_pattern = "^[a-z]+$", tier = "Intelligent-Tiering" }
      methods         = { values = ["card", "invoice"], tier = "Advanced" }
      image           = { value = "ami-0123456789abcdef0", data_type = "aws:ec2:image" }
    }
  }

  assert {
    condition     = aws_ssm_parameter.this["database/host"].name == "/shop/dev/api/database/host" && aws_ssm_parameter.this["database/host"].description == "Host" && aws_ssm_parameter.this["database/host"].allowed_pattern == "^[a-z]+$" && aws_ssm_parameter.this["database/host"].tier == "Intelligent-Tiering"
    error_message = "Each field must reach the parameter."
  }

  assert {
    condition     = aws_ssm_parameter.this["methods"].type == "StringList" && aws_ssm_parameter.this["methods"].insecure_value == "card,invoice" && aws_ssm_parameter.this["methods"].tier == "Advanced"
    error_message = "values must make a StringList."
  }

  assert {
    condition     = aws_ssm_parameter.this["image"].data_type == "aws:ec2:image"
    error_message = "The data type must reach the parameter."
  }

  assert {
    condition     = aws_ssm_parameter.this["image"].tags["Team"] == "orders" && aws_ssm_parameter.this["image"].tags["Environment"] == "dev"
    error_message = "The governance tags must win."
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.this) == 0
    error_message = "What the provider can do stays with aws_ssm_parameter."
  }
}

run "data_type_of_cloud_control" {
  command   = apply
  state_key = "policies"

  variables {
    parameters = { port = { value = "443", data_type = "integer", description = "Port", allowed_pattern = "^[0-9]+$" } }
  }

  assert {
    condition     = length(aws_ssm_parameter.this) == 0 && aws_cloudcontrolapi_resource.this["port"].type_name == "AWS::SSM::Parameter" && jsondecode(aws_cloudcontrolapi_resource.this["port"].desired_state) == { Name = "/shop/dev/api/port", Type = "String", Value = "443", Tier = "Standard", DataType = "integer", Description = "Port", AllowedPattern = "^[0-9]+$", Tags = { Application = "shop", Environment = "dev", Name = "/shop/dev/api/port", ManagedBy = "Terraform" } }
    error_message = "A new data type must go to AWS with Cloud Control."
  }

  assert {
    condition     = output.arns == tomap({ port = "arn:aws:ssm:us-east-1:111122223333:parameter/shop/dev/api/port" }) && output.ids == tomap({ port = "/shop/dev/api/port" })
    error_message = "The outputs must name it like the others."
  }
}

run "policies" {
  command   = apply
  state_key = "policies"

  variables {
    parameters = {
      port = {
        values   = ["a", "b"]
        tier     = "Advanced"
        policies = { expires_at = "2099-01-31T00:00:00Z", notify_before_expiry = ["15 days", "12 hours"], notify_when_unchanged_for = ["60 days"] }
      }
    }
  }

  assert {
    condition     = jsondecode(jsondecode(aws_cloudcontrolapi_resource.this["port"].desired_state).Policies) == [{ Type = "Expiration", Version = "1.0", Attributes = { Timestamp = "2099-01-31T00:00:00Z" } }, { Type = "ExpirationNotification", Version = "1.0", Attributes = { Before = "15", Unit = "Days" } }, { Type = "ExpirationNotification", Version = "1.0", Attributes = { Before = "12", Unit = "Hours" } }, { Type = "NoChangeNotification", Version = "1.0", Attributes = { After = "60", Unit = "Days" } }]
    error_message = "The policies must have the form that AWS documents."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.this["port"].desired_state).Type == "StringList" && jsondecode(aws_cloudcontrolapi_resource.this["port"].desired_state).Value == "a,b" && jsondecode(aws_cloudcontrolapi_resource.this["port"].desired_state).Tier == "Advanced" && !contains(keys(jsondecode(aws_cloudcontrolapi_resource.this["port"].desired_state)), "Description")
    error_message = "The other fields must be the same as without policies."
  }
}

run "policies_off" {
  command   = apply
  state_key = "policies"

  variables {
    parameters = { port = { values = ["a", "b"], tier = "Advanced" } }
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.this) == 0 && aws_ssm_parameter.this["port"].insecure_value == "a,b"
    error_message = "Without policies the parameter is an aws_ssm_parameter again."
  }
}

run "one_policy" {
  command = plan

  variables {
    parameters = { a = { value = "1", tier = "Intelligent-Tiering", policies = { notify_when_unchanged_for = ["1 days"] } } }
  }

  assert {
    condition     = length(jsondecode(jsondecode(aws_cloudcontrolapi_resource.this["a"].desired_state).Policies)) == 1
    error_message = "One policy is enough, and Intelligent-Tiering accepts it."
  }
}

run "secrets" {
  command   = apply
  state_key = "secrets"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    parameters  = { level = { value = "info" } }
    secrets = {
      token   = { description = "Token" }
      licence = { tier = "Advanced" }
      chat    = { data_type = "aws:ssm:integration" }
    }
  }

  assert {
    condition     = aws_ssm_parameter.secret["token"].name == "/shop/dev/api/token" && aws_ssm_parameter.secret["token"].type == "SecureString" && aws_ssm_parameter.secret["token"].key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_ssm_parameter.secret["token"].description == "Token" && aws_ssm_parameter.secret["token"].value_wo_version == 1
    error_message = "A secret must use your key, and its placeholder must be write-only with a fixed version."
  }

  assert {
    condition     = aws_ssm_parameter.secret["licence"].tier == "Advanced" && aws_ssm_parameter.secret["licence"].description == null
    error_message = "The tier must reach the secret."
  }

  assert {
    condition     = aws_ssm_parameter.secret["chat"].name == "/d9d01087-4a3f-49e0-b0b4-d568d7826553/ssm/integrations/webhook/shop-dev-api-chat" && aws_ssm_parameter.secret["chat"].data_type == "aws:ssm:integration"
    error_message = "A webhook must have the name that Automation looks for."
  }

  assert {
    condition     = toset(keys(output.arns)) == toset(["chat", "level", "licence", "token"]) && output.ids["token"] == "/shop/dev/api/token"
    error_message = "The outputs must have parameters and secrets."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json).Statement[1] == { Sid = "KeyToRead", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], Condition = { StringLike = { "kms:EncryptionContext:PARAMETER_ARN" = ["arn:aws:ssm:us-east-1:111122223333:parameter/shop/dev/api/*"] } } }
    error_message = "The reader may use the key only for these parameters."
  }

  assert {
    condition     = jsondecode(output.secret_writer_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "StoreSecrets", Effect = "Allow", Action = ["ssm:PutParameter"], Resource = ["arn:aws:ssm:us-east-1:111122223333:parameter/d9d01087-4a3f-49e0-b0b4-d568d7826553/ssm/integrations/webhook/shop-dev-api-chat", "arn:aws:ssm:us-east-1:111122223333:parameter/shop/dev/api/licence", "arn:aws:ssm:us-east-1:111122223333:parameter/shop/dev/api/token"] }, { Sid = "KeyToStore", Effect = "Allow", Action = ["kms:Encrypt", "kms:GenerateDataKey"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], Condition = { StringEquals = { "kms:EncryptionContext:PARAMETER_ARN" = ["arn:aws:ssm:us-east-1:111122223333:parameter/d9d01087-4a3f-49e0-b0b4-d568d7826553/ssm/integrations/webhook/shop-dev-api-chat", "arn:aws:ssm:us-east-1:111122223333:parameter/shop/dev/api/licence", "arn:aws:ssm:us-east-1:111122223333:parameter/shop/dev/api/token"] } } }] }
    error_message = "The writer stores only the secrets, and cannot read them."
  }
}

run "secrets_off" {
  command   = apply
  state_key = "secrets"

  variables {
    parameters = { level = { value = "info" } }
  }

  assert {
    condition     = length(aws_ssm_parameter.secret) == 0 && length(data.aws_kms_key.this) == 0 && aws_ssm_parameter.this["level"].insecure_value == "info"
    error_message = "The secrets go, and the setting stays."
  }
}

run "secret_tier" {
  command   = apply
  state_key = "tier"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { token = {} }
  }

  assert {
    condition     = aws_ssm_parameter.secret["token"].tier == "Standard"
    error_message = "A secret is free by default."
  }
}

run "secret_tier_changed" {
  command   = apply
  state_key = "tier"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { token = { tier = "Advanced" } }
  }

  assert {
    condition     = aws_ssm_parameter.secret["token"].tier == "Standard"
    error_message = "A new tier in the code must never touch a secret that exists, because AWS would delete its value."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption = "aws_key"
    secrets    = { token = {} }
  }

  assert {
    condition     = aws_ssm_parameter.secret["token"].key_id == "alias/aws/ssm" && length(data.aws_kms_key.this) == 0
    error_message = "aws_key must use the key of AWS."
  }

  assert {
    condition     = length(jsondecode(output.reader_policy_json).Statement) == 1 && length(jsondecode(output.secret_writer_policy_json).Statement) == 1
    error_message = "Without a key of yours there is no key statement."
  }
}

run "key_without_secrets" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  assert {
    condition     = length(data.aws_kms_key.this) == 0 && length(jsondecode(output.reader_policy_json).Statement) == 1
    error_message = "A key without secrets changes nothing."
  }
}

run "alerts" {
  command   = apply
  state_key = "alerts"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    parameters  = { level = { value = "info" } }
    secrets     = { token = {}, chat = { data_type = "aws:ssm:integration" } }
    alerts = {
      team   = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
      one    = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", keys = ["token"], events = ["created", "changed", "labelled"], enabled = false }
      expiry = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["expires_soon"] }
    }
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["team"].name == "shop-dev-api-parameter-store-team" && aws_cloudwatch_event_rule.alert["team"].event_bus_name == "default" && aws_cloudwatch_event_rule.alert["team"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["one"].state == "DISABLED" && aws_cloudwatch_event_rule.alert["team"].tags["Name"] == "shop-dev-api-parameter-store-team"
    error_message = "The rule must have the name of the standard, on the default bus."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["team"].event_pattern) == { source = ["aws.ssm"], "$or" = [{ "detail-type" = ["Parameter Store Change"], detail = { name = [{ prefix = "/shop/dev/api/" }, "/d9d01087-4a3f-49e0-b0b4-d568d7826553/ssm/integrations/webhook/shop-dev-api-chat"], operation = ["Update", "Delete"] } }, { "detail-type" = ["Parameter Store Policy Action"], detail = { "parameter-name" = [{ prefix = "/shop/dev/api/" }, "/d9d01087-4a3f-49e0-b0b4-d568d7826553/ssm/integrations/webhook/shop-dev-api-chat"], "policy-type" = ["Expiration", "ExpirationNotification", "NoChangeNotification"] } }] }
    error_message = "The default must watch only the parameters of this module."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern) == { source = ["aws.ssm"], "$or" = [{ "detail-type" = ["Parameter Store Change"], detail = { name = ["/shop/dev/api/token"], operation = ["Update", "Create", "LabelParameterVersion"] } }] }
    error_message = "keys and events must limit the rule."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["expiry"].event_pattern)["$or"][0].detail["policy-type"] == ["ExpirationNotification"]
    error_message = "A rule can have only policy events."
  }

  assert {
    condition     = aws_cloudwatch_event_target.alert["team"].arn == "arn:aws:sns:us-east-1:111122223333:alerts" && aws_cloudwatch_event_target.alert["team"].rule == "shop-dev-api-parameter-store-team"
    error_message = "The message must go to your topic."
  }
}

run "alerts_off" {
  command   = apply
  state_key = "alerts"

  variables {
    parameters = { level = { value = "info" } }
  }

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) == 0 && length(aws_cloudwatch_event_target.alert) == 0 && aws_ssm_parameter.this["level"].insecure_value == "info"
    error_message = "The rules go, and the parameter stays."
  }
}

run "china" {
  command = apply

  variables {
    encryption = "aws_key"
    secrets    = { token = {} }
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  assert {
    condition     = jsondecode(output.reader_policy_json).Statement[0].Resource[0] == "arn:aws-cn:ssm:cn-north-1:111122223333:parameter/shop/dev/api"
    error_message = "ARNs must use the partition and Region of the provider."
  }
}

run "limits" {
  command = plan

  variables {
    application = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    name        = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    parameters = {
      "l/l/l/l/l/l/l/l/l/l/l/l" = { value = format("%04096d", 0) }
      big                       = { value = format("%08192d", 0), tier = "Advanced" }
      many                      = { value = "x", tier = "Advanced", policies = { expires_at = "2099-01-01T00:00:00+02:00", notify_before_expiry = ["1 days", "2 days", "3 days", "4 days"], notify_when_unchanged_for = ["1 hours", "2 hours", "3 hours", "4 hours", "5 hours"] } }
    }
    tags = { for number in range(46) : "key${number}" => "x" }
  }

  assert {
    condition     = length(aws_ssm_parameter.this) == 2 && length(jsondecode(jsondecode(aws_cloudcontrolapi_resource.this["many"].desired_state).Policies)) == 10
    error_message = "The highest accepted values must work."
  }
}

run "data_types" {
  command = plan

  variables {
    parameters = {
      region   = { value = "eu-west-1", data_type = "aws:region", tier = "Advanced" }
      account  = { value = "111122223333", data_type = "aws:account:id", tier = "Advanced" }
      boolean  = { value = "true", data_type = "boolean", tier = "Advanced" }
      float    = { value = "1.5", data_type = "float", tier = "Advanced" }
      binary   = { value = "101", data_type = "binary", tier = "Advanced" }
      hostname = { value = "www.example.com", data_type = "hostname", tier = "Advanced" }
      email    = { value = "a@example.com", data_type = "email", tier = "Advanced" }
      ipv6     = { value = "2001:db8::1", data_type = "ipv6-address", tier = "Advanced" }
      url      = { value = "https://example.com", data_type = "url", tier = "Advanced" }
      json     = { value = "{}", data_type = "json", tier = "Advanced" }
      jsonc    = { value = "{}", data_type = "jsonc", tier = "Advanced" }
      list     = { values = ["192.0.2.1", "192.0.2.2"], data_type = "ipv4-address" }
    }
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.this) == 12
    error_message = "Every data type of AWS must be accepted."
  }
}

run "wrong_application_0" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "wrong_application_1" {
  command = plan

  variables {
    application = "-shop"
  }

  expect_failures = [var.application]
}

run "wrong_application_2" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "wrong_application_3" {
  command = plan

  variables {
    application = "aws-shop"
  }

  expect_failures = [var.application]
}

run "wrong_application_4" {
  command = plan

  variables {
    application = "ssmshop"
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "test"
  }

  expect_failures = [var.environment]
}

run "wrong_name_0" {
  command = plan

  variables {
    name = "API"
  }

  expect_failures = [var.name]
}

run "wrong_name_1" {
  command = plan

  variables {
    name = "api-"
  }

  expect_failures = [var.name]
}

run "wrong_name_2" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "wrong_name_long" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "wrong_tags_many" {
  command = plan

  variables {
    tags = { for number in range(47) : "key${number}" => "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_key" {
  command = plan

  variables {
    tags = { "a#b" = "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_value" {
  command = plan

  variables {
    tags = { a = "x#" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_aws" {
  command = plan

  variables {
    tags = { "AWS:x" = "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_parameter_null" {
  command = plan

  variables {
    parameters = { "a" = null }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_key" {
  command = plan

  variables {
    parameters = { "a b" = { value = "x" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_slash" {
  command = plan

  variables {
    parameters = { "/a" = { value = "x" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_deep" {
  command = plan

  variables {
    parameters = { "a/a/a/a/a/a/a/a/a/a/a/a/a" = { value = "x" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_long" {
  command = plan

  variables {
    parameters = { "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" = { value = "x" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_no_value" {
  command = plan

  variables {
    parameters = { "a" = {} }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_both" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", values = ["y"] } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_empty" {
  command = plan

  variables {
    parameters = { "a" = { value = "" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_nested" {
  command = plan

  variables {
    parameters = { "a" = { value = "{{ssm:other}}" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_no_items" {
  command = plan

  variables {
    parameters = { "a" = { values = [] } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_comma" {
  command = plan

  variables {
    parameters = { "a" = { values = ["a,b"] } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_empty_item" {
  command = plan

  variables {
    parameters = { "a" = { values = ["a", ""] } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_nested_item" {
  command = plan

  variables {
    parameters = { "a" = { values = ["{{ssm:a}}"] } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_null_item" {
  command = plan

  variables {
    parameters = { "a" = { values = [null] } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_tier" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", tier = "Free" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_size" {
  command = plan

  variables {
    parameters = { "a" = { value = format("%04097d", 0) } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_size_bytes" {
  command = plan

  variables {
    parameters = { "a" = { value = replace(format("%02049d", 0), "0", "ü") } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_size_list" {
  command = plan

  variables {
    parameters = { "a" = { values = split("", format("%02049d", 0)) } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_size_advanced" {
  command = plan

  variables {
    parameters = { "a" = { value = format("%08193d", 0), tier = "Advanced" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_data_type" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", data_type = "yaml" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_integration" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", data_type = "aws:ssm:integration" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_list_type" {
  command = plan

  variables {
    parameters = { "a" = { values = ["1"], data_type = "integer" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_image" {
  command = plan

  variables {
    parameters = { "a" = { value = "ami-xyz", data_type = "aws:ec2:image" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_image_list" {
  command = plan

  variables {
    parameters = { "a" = { values = ["ami-0123456789abcdef0"], data_type = "aws:ec2:image" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_free_url" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", data_type = "url" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_free_json" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", data_type = "json" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_free_jsonc" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", data_type = "jsonc" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_free_policies" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", policies = { notify_when_unchanged_for = ["1 days"] } } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_description" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", description = format("%01025d", 0) } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_pattern" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", allowed_pattern = format("%01025d", 0) } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_expires_at" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", tier = "Advanced", policies = { expires_at = "tomorrow" } } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_notify_unit" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", tier = "Advanced", policies = { notify_when_unchanged_for = ["2 weeks"] } } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_notify_before_unit" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", tier = "Advanced", policies = { expires_at = "2099-01-01T00:00:00Z", notify_before_expiry = ["0 days"] } } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_notify_without_expiry" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", tier = "Advanced", policies = { notify_before_expiry = ["2 days"] } } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_no_policies" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", tier = "Advanced", policies = {} } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_many_policies" {
  command = plan

  variables {
    parameters = { "a" = { value = "x", tier = "Advanced", policies = { notify_when_unchanged_for = [for number in range(1, 12) : "${number} days"] } } }
  }

  expect_failures = [var.parameters]
}

run "wrong_expired" {
  command = plan

  variables {
    parameters = { a = { value = "x", tier = "Advanced", policies = { expires_at = "2020-01-01T00:00:00Z" } } }
  }

  expect_failures = [aws_cloudcontrolapi_resource.this]
}

run "wrong_secret_null" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { "a" = null }
  }

  expect_failures = [var.secrets]
}

run "wrong_secret_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { "a b" = {} }
  }

  expect_failures = [var.secrets]
}

run "wrong_secret_deep" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { "a/a/a/a/a/a/a/a/a/a/a/a/a" = {} }
  }

  expect_failures = [var.secrets]
}

run "wrong_secret_long" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" = {} }
  }

  expect_failures = [var.secrets]
}

run "wrong_secret_twice" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { "a" = {} }
    parameters  = { a = { value = "x" } }
  }

  expect_failures = [var.secrets]
}

run "wrong_secret_data_type" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { "a" = { data_type = "json" } }
  }

  expect_failures = [var.secrets]
}

run "wrong_secret_webhook_slash" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { "a/b" = { data_type = "aws:ssm:integration" } }
  }

  expect_failures = [var.secrets]
}

run "wrong_secret_tier" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { "a" = { tier = "Free" } }
  }

  expect_failures = [var.secrets]
}

run "wrong_secret_description" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { "a" = { description = format("%01025d", 0) } }
  }

  expect_failures = [var.secrets]
}

run "wrong_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "wrong_key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/shop"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_with_aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_missing" {
  command = plan

  variables {
    secrets = { a = {} }
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_alert_null" {
  command = plan

  variables {
    alerts = { a = null }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_label" {
  command = plan

  variables {
    alerts = { Team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_long" {
  command = plan

  variables {
    alerts = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_topic" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "alerts" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_fifo" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_event" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["read"] } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_no_events" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = [] } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_key" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", keys = ["b"] } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_no_keys" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", keys = [] } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_pattern" {
  command = plan

  variables {
    parameters = { for number in range(60) : "a-rather-long-name-of-a-setting-${number}" => { value = "x" } }
    alerts     = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", keys = [for number in range(60) : "a-rather-long-name-of-a-setting-${number}"] } }
  }

  expect_failures = [aws_cloudwatch_event_rule.alert]
}

run "wrong_key_state" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { a = {} }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Disabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_disabled" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { a = {} }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_manager" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { a = {} }
  }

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

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_spec" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { a = {} }
  }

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

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_usage" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { a = {} }
  }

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

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_account" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { a = {} }
  }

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

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    secrets     = { a = {} }
  }

  expect_failures = [data.aws_kms_key.this]
}
