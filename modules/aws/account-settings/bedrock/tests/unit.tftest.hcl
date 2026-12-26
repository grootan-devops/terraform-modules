mock_provider "aws" {
  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_bedrock_foundation_model_agreement_offers" {
    defaults = {
      offers = [{ offer_id = "offer-first", offer_token = "first", term_details = [] }]
    }
  }
}

mock_provider "aws" {
  alias = "china"

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws-cn:cloudwatch:cn-north-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-cn:iam::111122223333:role/mocked" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-cn" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_bedrock_foundation_model_agreement_offers" {
    defaults = {
      offers = [{ offer_id = "offer-first", offer_token = "first", term_details = [] }]
    }
  }
}

variables {
  application = "platform"
  environment = "prod"
  name        = "ai"
}

run "defaults_create_nothing" {
  command = apply

  assert {
    condition     = length(aws_bedrock_use_case_for_model_access.this) + length(aws_bedrock_foundation_model_agreement.this) + length(aws_bedrock_model_invocation_logging_configuration.this) + length(aws_bedrock_enforced_guardrail_configuration.this) + length(aws_bedrockagentcore_token_vault_cmk.this) + length(module.log_group) + length(module.role) == 0
    error_message = "Without optional inputs nothing may be created."
  }

  assert {
    condition     = length(data.aws_kms_key.this) + length(data.aws_bedrock_foundation_model_agreement_offers.this) == 0
    error_message = "Without optional inputs no key and no offer may be read."
  }

  assert {
    condition     = output.log_group_name == null && output.log_role_arn == null && length(output.alarm_arns) == 0
    error_message = "Outputs of things that are off must be empty."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                     = null
    encryption               = null
    kms_key_arn              = null
    use_case                 = null
    model_agreements         = null
    invocation_logs          = null
    role                     = null
    managed_policy_arns      = null
    permissions_boundary_arn = null
    enforced_guardrail       = null
    manage_token_vault_key   = null
    alarms                   = null
  }

  assert {
    condition     = length(aws_bedrock_use_case_for_model_access.this) + length(aws_bedrock_foundation_model_agreement.this) + length(aws_bedrock_model_invocation_logging_configuration.this) + length(aws_bedrock_enforced_guardrail_configuration.this) + length(aws_bedrockagentcore_token_vault_cmk.this) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command   = apply
  state_key = "null_fields"

  variables {
    encryption         = "aws_key"
    use_case           = { company_name = "Example", company_website = "https://example.com", intended_users = "internal", industry = "Retail", other_industry = null, description = "Answers for the help desk." }
    invocation_logs    = { create = true, types = null, cloudwatch = null, retention_in_days = null, large_data_bucket = null, s3_bucket = { name = "logs-example", prefix = null } }
    enforced_guardrail = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/a1b2c3d4e5", version = "1", system_prompts = null, messages = null, included_models = null, excluded_models = null }
    alarms             = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = jsondecode(aws_bedrock_use_case_for_model_access.this[0].form_data).otherIndustryOption == ""
    error_message = "A null other_industry must be sent as empty text."
  }

  assert {
    condition     = length(module.log_group) == 1 && aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].s3_config[0].key_prefix == null && length(aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].cloudwatch_config[0].large_data_delivery_s3_config) == 0
    error_message = "null fields of invocation_logs must be the same as not set."
  }

  assert {
    condition     = aws_bedrock_enforced_guardrail_configuration.this[0].selective_content_guarding[0].system == "COMPREHENSIVE" && aws_bedrock_enforced_guardrail_configuration.this[0].selective_content_guarding[0].messages == "COMPREHENSIVE" && length(aws_bedrock_enforced_guardrail_configuration.this[0].model_enforcement) == 0
    error_message = "By default the guardrail must check everything for all models."
  }
}

run "use_case_form" {
  command   = apply
  state_key = "form"

  variables {
    use_case = {
      company_name    = "Example"
      company_website = "https://example.com"
      intended_users  = "external"
      industry        = "Other"
      other_industry  = "Museums"
      description     = "Answers for visitors."
    }
  }

  assert {
    condition     = jsondecode(aws_bedrock_use_case_for_model_access.this[0].form_data) == { companyName = "Example", companyWebsite = "https://example.com", intendedUsers = "1", industryOption = "Other", otherIndustryOption = "Museums", useCases = "Answers for visitors." }
    error_message = "Every field must be in the form."
  }

  assert {
    condition     = issensitive(var.use_case)
    error_message = "The form must not be shown in the plan."
  }
}

run "use_case_form_same_again" {
  command   = plan
  state_key = "form"

  variables {
    use_case = {
      company_name    = "Example"
      company_website = "https://example.com"
      intended_users  = "external"
      industry        = "Other"
      other_industry  = "Museums"
      description     = "Answers for visitors."
    }
  }

  assert {
    condition     = length(aws_bedrock_use_case_for_model_access.this) == 1
    error_message = "The same form must pass."
  }
}

run "use_case_form_changed_is_refused" {
  command   = plan
  state_key = "form"

  variables {
    use_case = {
      company_name    = "Example"
      company_website = "https://example.com"
      intended_users  = "both"
      industry        = "Other"
      other_industry  = "Museums"
      description     = "Answers for visitors."
    }
  }

  expect_failures = [aws_bedrock_use_case_for_model_access.this[0]]
}

run "use_case_form_off" {
  command   = apply
  state_key = "form"

  assert {
    condition     = length(aws_bedrock_use_case_for_model_access.this) == 0
    error_message = "null must take the form out of the state."
  }
}

run "use_case_internal" {
  command   = plan
  state_key = "use_case_internal"

  variables {
    use_case = { company_name = "Example", company_website = "https://example.com", intended_users = "internal", industry = "Retail", description = "Help desk." }
  }

  assert {
    condition     = jsondecode(aws_bedrock_use_case_for_model_access.this[0].form_data).intendedUsers == "0"
    error_message = "internal must be sent as 0."
  }
}

run "use_case_both_and_longest_texts" {
  command   = plan
  state_key = "use_case_both_and_longest_texts"

  variables {
    use_case = { company_name = join("", [for i in range(128) : "a"]), company_website = join("", [for i in range(128) : "b"]), intended_users = "both", industry = join("", [for i in range(128) : "c"]), other_industry = join("", [for i in range(128) : "d"]), description = join("", [for i in range(1024) : "12345678"]) }
  }

  assert {
    condition     = jsondecode(aws_bedrock_use_case_for_model_access.this[0].form_data).intendedUsers == "2" && length(jsondecode(aws_bedrock_use_case_for_model_access.this[0].form_data).useCases) == 8192
    error_message = "both must be sent as 2, and the longest texts must pass."
  }
}

run "agreements_on" {
  command   = apply
  state_key = "agreements"

  variables {
    model_agreements = {
      "anthropic.claude-haiku-4-5-20251001-v1:0" = { accept_terms = true }
      "cohere.command-r-v1:0"                    = { accept_terms = true }
    }
  }

  assert {
    condition     = aws_bedrock_foundation_model_agreement.this["anthropic.claude-haiku-4-5-20251001-v1:0"].model_id == "anthropic.claude-haiku-4-5-20251001-v1:0" && aws_bedrock_foundation_model_agreement.this["cohere.command-r-v1:0"].offer_token == "first"
    error_message = "Each model must be accepted with its public offer."
  }

  assert {
    condition     = alltrue([for offers in data.aws_bedrock_foundation_model_agreement_offers.this : offers.offer_type == "PUBLIC"])
    error_message = "Only the public offer may be accepted."
  }
}

run "agreements_stay_with_a_new_offer" {
  command   = apply
  state_key = "agreements"

  variables {
    model_agreements = {
      "anthropic.claude-haiku-4-5-20251001-v1:0" = { accept_terms = true }
    }
  }

  override_data {
    target = data.aws_bedrock_foundation_model_agreement_offers.this
    values = { offers = [{ offer_id = "a", offer_token = "second", term_details = [] }, { offer_id = "b", offer_token = "third", term_details = [] }] }
  }

  assert {
    condition     = keys(aws_bedrock_foundation_model_agreement.this) == ["anthropic.claude-haiku-4-5-20251001-v1:0"] && aws_bedrock_foundation_model_agreement.this["anthropic.claude-haiku-4-5-20251001-v1:0"].offer_token == "first"
    error_message = "New offers of AWS must not touch a running agreement, and a removed model must go."
  }
}

run "agreements_off" {
  command   = apply
  state_key = "agreements"

  assert {
    condition     = length(aws_bedrock_foundation_model_agreement.this) == 0
    error_message = "No agreement may stay."
  }
}

run "agreement_without_an_offer" {
  command = plan

  variables {
    model_agreements = { "amazon.nova-lite-v1:0" = { accept_terms = true } }
  }

  override_data {
    target = data.aws_bedrock_foundation_model_agreement_offers.this
    values = { offers = [] }
  }

  expect_failures = [aws_bedrock_foundation_model_agreement.this["amazon.nova-lite-v1:0"]]
}

run "agreement_with_two_offers" {
  command = plan

  variables {
    model_agreements = { "cohere.command-r-v1:0" = { accept_terms = true } }
  }

  override_data {
    target = data.aws_bedrock_foundation_model_agreement_offers.this
    values = { offers = [{ offer_id = "a", offer_token = "second", term_details = [] }, { offer_id = "b", offer_token = "third", term_details = [] }] }
  }

  expect_failures = [aws_bedrock_foundation_model_agreement.this["cohere.command-r-v1:0"]]
}

run "logs_to_cloudwatch" {
  command   = apply
  state_key = "logs"

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    tags            = { Team = "platform", Name = "mine" }
    invocation_logs = { create = true }
  }

  assert {
    condition     = module.log_group[0].name == "/aws/bedrock/platform-prod-ai/model-invocations" && module.log_group[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    error_message = "The log group must have its fixed name and the key of the module."
  }

  assert {
    condition     = module.role[0].name == "platform-prod-ai-bedrock-account-logs-us-east-1"
    error_message = "The role must have the Region in its name."
  }

  assert {
    condition     = aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].cloudwatch_config[0].log_group_name == "/aws/bedrock/platform-prod-ai/model-invocations" && aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].cloudwatch_config[0].role_arn == "arn:aws:iam::111122223333:role/mocked" && length(aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].s3_config) == 0
    error_message = "Bedrock must write to the log group with the role, and not to S3."
  }

  assert {
    condition     = aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].text_data_delivery_enabled && aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].image_data_delivery_enabled && aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].embedding_data_delivery_enabled && !aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].video_data_delivery_enabled
    error_message = "text, image and embedding must be on by default, and video off."
  }

  assert {
    condition     = output.log_group_name == "/aws/bedrock/platform-prod-ai/model-invocations" && output.log_role_arn == "arn:aws:iam::111122223333:role/mocked" && length(output.alarm_arns) == 0
    error_message = "The outputs must name the log group and the role, and no alarm may exist."
  }
}

run "logs_everywhere" {
  command   = apply
  state_key = "logs"

  variables {
    kms_key_arn              = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/more"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"

    invocation_logs = {
      create            = true
      types             = ["video"]
      retention_in_days = 30
      large_data_bucket = { name = "large-example", prefix = "large" }
      s3_bucket         = { name = "logs-example", prefix = "logs/bedrock" }
    }

    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts"
      thresholds    = { s3_delivery = 5 }
    }
  }

  assert {
    condition     = aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].cloudwatch_config[0].large_data_delivery_s3_config[0].bucket_name == "large-example" && aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].cloudwatch_config[0].large_data_delivery_s3_config[0].key_prefix == "large"
    error_message = "Large data must go to its bucket and prefix."
  }

  assert {
    condition     = aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].s3_config[0].bucket_name == "logs-example" && aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].s3_config[0].key_prefix == "logs/bedrock"
    error_message = "The files must go to their bucket and prefix."
  }

  assert {
    condition     = aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].video_data_delivery_enabled && !aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].text_data_delivery_enabled && !aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].image_data_delivery_enabled && !aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].embedding_data_delivery_enabled
    error_message = "Only the chosen types may be on."
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "cloudwatch_delivery,large_data_delivery,s3_delivery"
    error_message = "Each target must have its alarm."
  }

  assert {
    condition     = local.alarms["s3_delivery"].threshold == 5 && local.alarms["cloudwatch_delivery"].threshold == 1 && local.alarms["large_data_delivery"].metric_queries.q1.expression == "SELECT SUM(ModelInvocationLargeDataS3DeliveryFailure) FROM \"AWS/Bedrock\""
    error_message = "Thresholds and queries must reach the alarms."
  }
}

run "logs_off" {
  command   = apply
  state_key = "logs"

  assert {
    condition     = length(aws_bedrock_model_invocation_logging_configuration.this) + length(module.log_group) + length(module.role) + length(output.alarm_arns) == 0
    error_message = "Nothing may stay when the logs are off."
  }
}

run "logs_only_to_s3" {
  command   = apply
  state_key = "logs_only_to_s3"

  variables {
    invocation_logs = { create = true, cloudwatch = false, s3_bucket = { name = "logs-example" } }
    alarms          = { create = true, disabled = ["large_data_delivery"] }
  }

  assert {
    condition     = length(module.log_group) + length(module.role) + length(data.aws_kms_key.this) + length(aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].cloudwatch_config) == 0
    error_message = "Files in S3 need no log group, role and key."
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "s3_delivery"
    error_message = "A disabled alarm and an alarm without a target may not exist."
  }
}

run "aws_key_and_rights_of_the_role" {
  command = plan

  variables {
    encryption      = "aws_key"
    invocation_logs = { create = true, retention_in_days = 0 }
  }

  assert {
    condition     = local.log_group_name == "/aws/bedrock/platform-prod-ai/model-invocations" && length(data.aws_kms_key.this) == 0 && module.log_group[0].kms_key_arn == null
    error_message = "The AWS key must need no key of yours."
  }

  assert {
    condition     = local.log_role_source_arn == "arn:aws:bedrock:us-east-1:111122223333:*"
    error_message = "Only Bedrock of this account and Region may use the role."
  }

  assert {
    condition     = keys(local.log_role_statements) == ["WriteLogs"] && local.log_role_statements.WriteLogs.actions == ["logs:CreateLogStream", "logs:PutLogEvents"] && local.log_role_statements.WriteLogs.resources == ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/bedrock/platform-prod-ai/model-invocations:log-stream:aws/bedrock/modelinvocations"]
    error_message = "The role may write only to the stream of Bedrock in its log group."
  }
}

run "own_role" {
  command   = apply
  state_key = "own_role"

  variables {
    encryption      = "aws_key"
    invocation_logs = { create = true }
    role            = { arn = "arn:aws:iam::111122223333:role/own" }
  }

  assert {
    condition     = length(module.role) == 0 && aws_bedrock_model_invocation_logging_configuration.this[0].logging_config[0].cloudwatch_config[0].role_arn == "arn:aws:iam::111122223333:role/own" && output.log_role_arn == null
    error_message = "Your own role must be used, and none created."
  }
}

run "guardrail_on" {
  command   = apply
  state_key = "guardrail"

  variables {
    enforced_guardrail = {
      arn             = "arn:aws:bedrock:us-east-1:111122223333:guardrail/a1b2c3d4e5"
      version         = "99999999"
      system_prompts  = "SELECTIVE"
      messages        = "COMPREHENSIVE"
      excluded_models = ["cohere.embed-english-v3", "amazon.titan-embed-text-v2:0"]
    }
  }

  assert {
    condition     = aws_bedrock_enforced_guardrail_configuration.this[0].guardrail_arn == "arn:aws:bedrock:us-east-1:111122223333:guardrail/a1b2c3d4e5" && aws_bedrock_enforced_guardrail_configuration.this[0].guardrail_version == "99999999"
    error_message = "The guardrail and its version must be set."
  }

  assert {
    condition     = aws_bedrock_enforced_guardrail_configuration.this[0].selective_content_guarding[0].system == "SELECTIVE" && aws_bedrock_enforced_guardrail_configuration.this[0].selective_content_guarding[0].messages == "COMPREHENSIVE"
    error_message = "Both choices must reach the setting."
  }

  assert {
    condition     = tolist(aws_bedrock_enforced_guardrail_configuration.this[0].model_enforcement[0].included_models) == tolist(["ALL"]) && tolist(aws_bedrock_enforced_guardrail_configuration.this[0].model_enforcement[0].excluded_models) == tolist(["amazon.titan-embed-text-v2:0", "cohere.embed-english-v3"])
    error_message = "Exceptions must apply to all other models."
  }
}

run "guardrail_for_some_models" {
  command   = apply
  state_key = "guardrail"

  variables {
    enforced_guardrail = {
      arn             = "arn:aws:bedrock:us-east-1:111122223333:guardrail/a1b2c3d4e5"
      version         = "2"
      included_models = ["amazon.nova-lite-v1:0"]
    }
  }

  assert {
    condition     = tolist(aws_bedrock_enforced_guardrail_configuration.this[0].model_enforcement[0].included_models) == tolist(["amazon.nova-lite-v1:0"]) && length(aws_bedrock_enforced_guardrail_configuration.this[0].model_enforcement[0].excluded_models) == 0
    error_message = "Only the chosen model may be checked."
  }
}

run "guardrail_off" {
  command   = apply
  state_key = "guardrail"

  assert {
    condition     = length(aws_bedrock_enforced_guardrail_configuration.this) == 0
    error_message = "null must remove the enforcement."
  }
}

run "guardrail_of_another_region" {
  command = plan

  variables {
    enforced_guardrail = { arn = "arn:aws:bedrock:eu-west-1:111122223333:guardrail/a1b2c3d4e5", version = "1" }
  }

  expect_failures = [aws_bedrock_enforced_guardrail_configuration.this[0]]
}

run "token_vault_with_your_key" {
  command   = apply
  state_key = "vault"

  variables {
    kms_key_arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    manage_token_vault_key = true
  }

  assert {
    condition     = aws_bedrockagentcore_token_vault_cmk.this[0].token_vault_id == "default" && aws_bedrockagentcore_token_vault_cmk.this[0].kms_configuration[0].key_type == "CustomerManagedKey" && aws_bedrockagentcore_token_vault_cmk.this[0].kms_configuration[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    error_message = "The vault must use your key."
  }
}

run "token_vault_back_to_the_aws_key" {
  command   = apply
  state_key = "vault"

  variables {
    encryption             = "aws_key"
    manage_token_vault_key = true
  }

  assert {
    condition     = aws_bedrockagentcore_token_vault_cmk.this[0].kms_configuration[0].key_type == "ServiceManagedKey" && aws_bedrockagentcore_token_vault_cmk.this[0].kms_configuration[0].kms_key_arn == null
    error_message = "The vault must go back to the key of AWS."
  }
}

run "token_vault_off" {
  command   = apply
  state_key = "vault"

  assert {
    condition     = length(aws_bedrockagentcore_token_vault_cmk.this) == 0
    error_message = "false must leave the vault alone."
  }
}

run "partition_china" {
  command   = apply
  state_key = "partition_china"

  providers = { aws = aws.china }

  variables {
    kms_key_arn        = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    invocation_logs    = { create = true }
    enforced_guardrail = { arn = "arn:aws-cn:bedrock:cn-north-1:111122223333:guardrail/a1b2c3d4e5", version = "1" }
  }

  assert {
    condition     = length(aws_bedrock_model_invocation_logging_configuration.this) == 1 && length(aws_bedrock_enforced_guardrail_configuration.this) == 1
    error_message = "ARNs of another partition must pass."
  }

  assert {
    condition     = local.log_role_source_arn == "arn:aws-cn:bedrock:cn-north-1:111122223333:*" && startswith(local.log_role_statements.WriteLogs.resources[0], "arn:aws-cn:logs:cn-north-1:111122223333:")
    error_message = "The rights of the role must use the partition and Region of the account."
  }
}

run "wrong_application" {
  command = plan

  variables {
    application = "Platform"
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name" {
  command = plan

  variables {
    name = "ai-"
  }

  expect_failures = [var.name]
}

run "wrong_name_too_long" {
  command = plan

  variables {
    name = join("", [for i in range(80) : "a"])
  }

  expect_failures = [var.name]
}

run "wrong_tags_count" {
  command = plan

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_reserved" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "wrong_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "wrong_key_is_an_alias" {
  command = plan

  variables {
    kms_key_arn            = "alias/mine"
    manage_token_vault_key = true
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_missing_for_logs" {
  command = plan

  variables {
    invocation_logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_missing_for_vault" {
  command = plan

  variables {
    manage_token_vault_key = true
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_not_used" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_with_aws_key" {
  command = plan

  variables {
    encryption             = "aws_key"
    kms_key_arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    manage_token_vault_key = true
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_of_many_regions_for_vault" {
  command = plan

  variables {
    kms_key_arn            = "arn:aws:kms:us-east-1:111122223333:key/mrk-11111111111141118111111111111111"
    manage_token_vault_key = true
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_use_case_empty_company" {
  command = plan

  variables {
    use_case = { company_name = " ", company_website = "https://example.com", intended_users = "internal", industry = "Retail", description = "Help desk." }
  }

  expect_failures = [var.use_case]
}

run "wrong_use_case_long_industry" {
  command = plan

  variables {
    use_case = { company_name = "Example", company_website = "https://example.com", intended_users = "internal", industry = join("", [for i in range(129) : "a"]), description = "Help desk." }
  }

  expect_failures = [var.use_case]
}

run "wrong_use_case_long_other_industry" {
  command = plan

  variables {
    use_case = { company_name = "Example", company_website = "https://example.com", intended_users = "internal", industry = "Retail", description = "Help desk.", other_industry = join("", [for i in range(129) : "a"]) }
  }

  expect_failures = [var.use_case]
}

run "wrong_use_case_empty_description" {
  command = plan

  variables {
    use_case = { company_name = "Example", company_website = "https://example.com", intended_users = "internal", industry = "Retail", description = "" }
  }

  expect_failures = [var.use_case]
}

run "wrong_use_case_long_description" {
  command = plan

  variables {
    use_case = { company_name = "Example", company_website = "https://example.com", intended_users = "internal", industry = "Retail", description = join("", [for i in range(1024) : "123456789"]) }
  }

  expect_failures = [var.use_case]
}

run "wrong_use_case_users" {
  command = plan

  variables {
    use_case = { company_name = "Example", company_website = "https://example.com", intended_users = "everybody", industry = "Retail", description = "Help desk." }
  }

  expect_failures = [var.use_case]
}

run "wrong_agreement_not_accepted" {
  command = plan

  variables {
    model_agreements = { "cohere.command-r-v1:0" = { accept_terms = false } }
  }

  expect_failures = [var.model_agreements]
}

run "wrong_agreement_null" {
  command = plan

  variables {
    model_agreements = { "cohere.command-r-v1:0" = { accept_terms = null } }
  }

  expect_failures = [var.model_agreements]
}

run "wrong_agreement_model_id" {
  command = plan

  variables {
    model_agreements = { "Claude Haiku" = { accept_terms = true } }
  }

  expect_failures = [var.model_agreements]
}

run "wrong_logs_without_target" {
  command = plan

  variables {
    invocation_logs = { create = true, cloudwatch = false }
  }

  expect_failures = [var.invocation_logs]
}

run "wrong_logs_large_data_without_cloudwatch" {
  command = plan

  variables {
    invocation_logs = { create = true, cloudwatch = false, large_data_bucket = { name = "large-example" }, s3_bucket = { name = "logs-example" } }
  }

  expect_failures = [var.invocation_logs]
}

run "wrong_logs_no_types" {
  command = plan

  variables {
    encryption      = "aws_key"
    invocation_logs = { create = true, types = [] }
  }

  expect_failures = [var.invocation_logs]
}

run "wrong_logs_wrong_type" {
  command = plan

  variables {
    encryption      = "aws_key"
    invocation_logs = { create = true, types = ["audio"] }
  }

  expect_failures = [var.invocation_logs]
}

run "wrong_logs_retention" {
  command = plan

  variables {
    encryption      = "aws_key"
    invocation_logs = { create = true, retention_in_days = 2 }
  }

  expect_failures = [var.invocation_logs]
}

run "wrong_logs_bucket_arn" {
  command = plan

  variables {
    encryption      = "aws_key"
    invocation_logs = { create = true, s3_bucket = { name = "arn:aws:s3:::logs-example" } }
  }

  expect_failures = [var.invocation_logs]
}

run "wrong_logs_bucket_null" {
  command = plan

  variables {
    encryption      = "aws_key"
    invocation_logs = { create = true, s3_bucket = { name = null } }
  }

  expect_failures = [var.invocation_logs]
}

run "wrong_logs_large_bucket_arn" {
  command = plan

  variables {
    encryption      = "aws_key"
    invocation_logs = { create = true, large_data_bucket = { name = "arn:aws:s3:::logs-example" } }
  }

  expect_failures = [var.invocation_logs]
}

run "wrong_logs_prefix" {
  command = plan

  variables {
    encryption      = "aws_key"
    invocation_logs = { create = true, s3_bucket = { name = "logs-example", prefix = "/logs/" } }
  }

  expect_failures = [var.invocation_logs]
}

run "wrong_logs_large_prefix" {
  command = plan

  variables {
    encryption      = "aws_key"
    invocation_logs = { create = true, large_data_bucket = { name = "logs-example", prefix = "" } }
  }

  expect_failures = [var.invocation_logs]
}

run "wrong_role" {
  command = plan

  variables {
    role = { arn = "own" }
  }

  expect_failures = [var.role]
}

run "wrong_policy_with_own_role" {
  command = plan

  variables {
    role                = { arn = "arn:aws:iam::111122223333:role/own" }
    managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "wrong_policy_arn" {
  command = plan

  variables {
    managed_policy_arns = ["more"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "wrong_boundary_with_own_role" {
  command = plan

  variables {
    role                     = { arn = "arn:aws:iam::111122223333:role/own" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/more"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "wrong_boundary_arn" {
  command = plan

  variables {
    permissions_boundary_arn = "more"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "wrong_guardrail_id" {
  command = plan

  variables {
    enforced_guardrail = { arn = "a1b2c3d4e5", version = "1" }
  }

  expect_failures = [var.enforced_guardrail]
}

run "wrong_guardrail_null" {
  command = plan

  variables {
    enforced_guardrail = { arn = null, version = "1" }
  }

  expect_failures = [var.enforced_guardrail]
}

run "wrong_guardrail_draft" {
  command = plan

  variables {
    enforced_guardrail = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/a1b2c3d4e5", version = "DRAFT" }
  }

  expect_failures = [var.enforced_guardrail]
}

run "wrong_guardrail_version_null" {
  command = plan

  variables {
    enforced_guardrail = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/a1b2c3d4e5", version = null }
  }

  expect_failures = [var.enforced_guardrail]
}

run "wrong_guardrail_system_prompts" {
  command = plan

  variables {
    enforced_guardrail = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/a1b2c3d4e5", version = "1", system_prompts = "OFF" }
  }

  expect_failures = [var.enforced_guardrail]
}

run "wrong_guardrail_messages" {
  command = plan

  variables {
    enforced_guardrail = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/a1b2c3d4e5", version = "1", messages = "OFF" }
  }

  expect_failures = [var.enforced_guardrail]
}

run "wrong_guardrail_model_all" {
  command = plan

  variables {
    enforced_guardrail = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/a1b2c3d4e5", version = "1", included_models = ["ALL"] }
  }

  expect_failures = [var.enforced_guardrail]
}

run "wrong_guardrail_model_in_both" {
  command = plan

  variables {
    enforced_guardrail = { arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/a1b2c3d4e5", version = "1", included_models = ["amazon.nova-lite-v1:0"], excluded_models = ["amazon.nova-lite-v1:0"] }
  }

  expect_failures = [var.enforced_guardrail]
}

run "wrong_alarms_without_logs" {
  command = plan

  variables {
    alarms = { create = true }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_key" {
  command = plan

  variables {
    alarms = { disabled = ["errors"] }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { s3_delivery = 0 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

run "wrong_key_disabled" {
  command = plan

  variables {
    kms_key_arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    manage_token_vault_key = true
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Disabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "wrong_key_of_aws" {
  command = plan

  variables {
    kms_key_arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    manage_token_vault_key = true
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "wrong_key_spec" {
  command = plan

  variables {
    kms_key_arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    manage_token_vault_key = true
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "wrong_key_usage" {
  command = plan

  variables {
    kms_key_arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    manage_token_vault_key = true
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "wrong_key_other_account" {
  command = plan

  variables {
    kms_key_arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    manage_token_vault_key = true
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "444455556666"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "wrong_key_other_region" {
  command = plan

  variables {
    kms_key_arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    manage_token_vault_key = true
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}
