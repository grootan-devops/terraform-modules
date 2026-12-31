variables {
  application = "shop"
  environment = "prod"
  name        = "assistant"
  kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-central-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_state      = "Enabled"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_resource "aws_bedrock_guardrail" {
    defaults = {
      guardrail_id  = "a1b2c3d4e5f6"
      guardrail_arn = "arn:aws:bedrock:eu-central-1:111122223333:guardrail/a1b2c3d4e5f6"
      version       = "DRAFT"
    }
  }

  mock_resource "aws_bedrock_guardrail_version" {
    defaults = { version = "7" }
  }

  mock_resource "aws_bedrock_inference_profile" {
    defaults = {
      arn    = "arn:aws:bedrock:eu-central-1:111122223333:application-inference-profile/a1b2c3d4e5f6"
      models = [{ model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.nova-2-lite-v1:0" }, { model_arn = "arn:aws:bedrock:eu-west-1::foundation-model/amazon.nova-2-lite-v1:0" }]
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-central-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "govcloud"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-us-gov" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-gov-west-1" }
  }

  mock_resource "aws_bedrock_guardrail" {
    defaults = {
      guardrail_id  = "a1b2c3d4e5f6"
      guardrail_arn = "arn:aws-us-gov:bedrock:us-gov-west-1:111122223333:guardrail/a1b2c3d4e5f6"
    }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_bedrock_guardrail.this[0].name == "shop-prod-assistant" && aws_bedrock_guardrail.this[0].description == "Guardrail shop-prod-assistant" && aws_bedrock_guardrail.this[0].kms_key_arn == var.kms_key_arn
    error_message = "The guardrail has the base name, a description and your key."
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].blocked_input_messaging == "This request was blocked by a safety rule." && aws_bedrock_guardrail.this[0].blocked_outputs_messaging == "This answer was blocked by a safety rule."
    error_message = "Both messages have a default."
  }

  assert {
    condition     = toset([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f.type]) == toset(["HATE", "INSULTS", "MISCONDUCT", "PROMPT_ATTACK", "SEXUAL", "VIOLENCE"])
    error_message = "All six content filters are on."
  }

  assert {
    condition     = alltrue([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f.input_enabled && f.input_action == "BLOCK" && f.input_strength == "HIGH" && f.input_modalities == toset(["TEXT"])])
    error_message = "Every filter blocks the input with the highest strength."
  }

  assert {
    condition     = alltrue([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f.output_enabled && f.output_action == "BLOCK" && f.output_strength == "HIGH" && f.output_modalities == toset(["TEXT"]) if f.type != "PROMPT_ATTACK"])
    error_message = "Every filter for harmful content blocks the output too."
  }

  assert {
    condition     = one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "PROMPT_ATTACK"]).output_strength == "NONE" && !one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "PROMPT_ATTACK"]).output_enabled && one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "PROMPT_ATTACK"]).output_modalities == toset(["TEXT"])
    error_message = "AWS accepts prompt attacks only for the input."
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].content_policy_config[0].tier_config[0].tier_name == "CLASSIC" && length(aws_bedrock_guardrail.this[0].cross_region_config) == 0
    error_message = "The tier is always sent, and no text leaves the Region."
  }

  assert {
    condition     = length(aws_bedrock_guardrail.this[0].topic_policy_config) + length(aws_bedrock_guardrail.this[0].word_policy_config) + length(aws_bedrock_guardrail.this[0].sensitive_information_policy_config) + length(aws_bedrock_guardrail.this[0].contextual_grounding_policy_config) == 0
    error_message = "No other rules by default."
  }

  assert {
    condition     = aws_bedrock_guardrail_version.this[0].skip_destroy && can(regex("^Published by Terraform \\(rules [0-9a-f]{8}\\)$", aws_bedrock_guardrail_version.this[0].description))
    error_message = "A version is published, and the old one stays when a new one comes."
  }

  assert {
    condition     = length(aws_bedrock_guardrail_resource_policy.guardrail) + length(aws_bedrock_guardrail_resource_policy.profile) + length(aws_bedrock_inference_profile.this) + length(output.alarm_arns) == 0
    error_message = "No other account, no model profile and no alarm by default."
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].tags == tomap({ Application = "shop", Environment = "prod", ManagedBy = "Terraform", Name = "shop-prod-assistant" })
    error_message = "The four governance tags."
  }

  assert {
    condition     = output.id == "a1b2c3d4e5f6" && output.arn == "arn:aws:bedrock:eu-central-1:111122223333:guardrail/a1b2c3d4e5f6" && output.guardrail_version == "7"
    error_message = "ID, ARN and the published version."
  }

  assert {
    condition     = jsondecode(output.guardrail_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "ApplyGuardrail", Effect = "Allow", Action = ["bedrock:ApplyGuardrail"], Resource = [output.arn] }, { Sid = "DecryptGuardrail", Effect = "Allow", Action = ["kms:Decrypt"], Resource = [var.kms_key_arn] }] }
    error_message = "An app may use this guardrail and its key, nothing else."
  }

  assert {
    condition     = length(output.model_arns) + length(output.model_invoke_arns) == 0
    error_message = "No models."
  }
}

run "null_inputs" {
  command = apply

  variables {
    guardrail = {
      name          = null, description = null, blocked_input_message = null, blocked_output_message = null, tier = null, cross_region = null, content_filters = null
      denied_topics = null, blocked_words = null, profanity = null, personal_data = null, patterns = null, grounding_check = null, publish_version = null, version_description = null
    }
    tags                     = null
    encryption               = null
    models                   = null
    shared_with              = null
    share_guardrail_profiles = null
    alarms                   = null
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].name == "shop-prod-assistant" && aws_bedrock_guardrail.this[0].description == "Guardrail shop-prod-assistant" && aws_bedrock_guardrail.this[0].kms_key_arn == var.kms_key_arn
    error_message = "The guardrail has the base name, a description and your key."
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].blocked_input_messaging == "This request was blocked by a safety rule." && aws_bedrock_guardrail.this[0].blocked_outputs_messaging == "This answer was blocked by a safety rule."
    error_message = "Both messages have a default."
  }

  assert {
    condition     = toset([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f.type]) == toset(["HATE", "INSULTS", "MISCONDUCT", "PROMPT_ATTACK", "SEXUAL", "VIOLENCE"])
    error_message = "All six content filters are on."
  }

  assert {
    condition     = alltrue([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f.input_enabled && f.input_action == "BLOCK" && f.input_strength == "HIGH" && f.input_modalities == toset(["TEXT"])])
    error_message = "Every filter blocks the input with the highest strength."
  }

  assert {
    condition     = alltrue([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f.output_enabled && f.output_action == "BLOCK" && f.output_strength == "HIGH" && f.output_modalities == toset(["TEXT"]) if f.type != "PROMPT_ATTACK"])
    error_message = "Every filter for harmful content blocks the output too."
  }

  assert {
    condition     = one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "PROMPT_ATTACK"]).output_strength == "NONE" && !one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "PROMPT_ATTACK"]).output_enabled && one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "PROMPT_ATTACK"]).output_modalities == toset(["TEXT"])
    error_message = "AWS accepts prompt attacks only for the input."
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].content_policy_config[0].tier_config[0].tier_name == "CLASSIC" && length(aws_bedrock_guardrail.this[0].cross_region_config) == 0
    error_message = "The tier is always sent, and no text leaves the Region."
  }

  assert {
    condition     = length(aws_bedrock_guardrail.this[0].topic_policy_config) + length(aws_bedrock_guardrail.this[0].word_policy_config) + length(aws_bedrock_guardrail.this[0].sensitive_information_policy_config) + length(aws_bedrock_guardrail.this[0].contextual_grounding_policy_config) == 0
    error_message = "No other rules by default."
  }

  assert {
    condition     = aws_bedrock_guardrail_version.this[0].skip_destroy && can(regex("^Published by Terraform \\(rules [0-9a-f]{8}\\)$", aws_bedrock_guardrail_version.this[0].description))
    error_message = "A version is published, and the old one stays when a new one comes."
  }

  assert {
    condition     = length(aws_bedrock_guardrail_resource_policy.guardrail) + length(aws_bedrock_guardrail_resource_policy.profile) + length(aws_bedrock_inference_profile.this) + length(output.alarm_arns) == 0
    error_message = "No other account, no model profile and no alarm by default."
  }
}

run "every_rule" {
  command = apply

  variables {
    tags = { Team = "chat", ManagedBy = "me" }
    guardrail = {
      name                   = "chat_Rules"
      description            = "Rules of the chat"
      blocked_input_message  = "No input"
      blocked_output_message = "No output"
      content_filters = {
        INSULTS       = { input = "detect", strength = "LOW", output_strength = "MEDIUM" }
        MISCONDUCT    = { input = "off", output = "off" }
        PROMPT_ATTACK = { input = "detect", strength = "MEDIUM", content = ["IMAGE"] }
        SEXUAL        = { input = "off", strength = "MEDIUM", content = ["TEXT", "IMAGE"] }
        VIOLENCE      = { output = "off" }
      }
      denied_topics = {
        zoo    = { definition = "Animals", examples = ["Where is the lion?", "A bear", "Can I feed the ape?"] }
        Advice = { definition = "Legal advice", examples = ["Can I sue?"] }
      }
      blocked_words = { words = ["zebra", "apple pie", "Mango"], input = "detect", output = "off" }
      profanity     = { input = "off", output = "detect" }
      personal_data = {
        PHONE = { input = "off", output = "mask" }
        EMAIL = {}
        NAME  = { input = "detect", output = "mask" }
        AGE   = { input = "off", output = "detect" }
        PIN   = { input = "mask", output = "block" }
      }
      patterns = {
        order = { regex = "\\bO-[0-9]{6}\\b", input = "mask", output = "off" }
        code  = { regex = "[A-Z]{3}", description = "Code" }
      }
      grounding_check     = { grounding = 0.7, relevance = 0 }
      version_description = "Reviewed"
    }
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].name == "chat_Rules" && aws_bedrock_guardrail.this[0].description == "Rules of the chat" && aws_bedrock_guardrail.this[0].blocked_input_messaging == "No input" && aws_bedrock_guardrail.this[0].blocked_outputs_messaging == "No output" && aws_bedrock_guardrail.this[0].tags["Name"] == "chat_Rules" && aws_bedrock_guardrail.this[0].tags["Team"] == "chat" && aws_bedrock_guardrail.this[0].tags["ManagedBy"] == "Terraform"
    error_message = "Name, texts and tags."
  }

  assert {
    condition     = toset([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f.type]) == toset(["HATE", "INSULTS", "PROMPT_ATTACK", "SEXUAL", "VIOLENCE"]) && one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "HATE"]).input_strength == "HIGH"
    error_message = "A filter with both sides off is not there, one that is left out stays on."
  }

  assert {
    condition     = one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "INSULTS"]).input_action == "NONE" && one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "INSULTS"]).input_enabled && one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "INSULTS"]).input_strength == "LOW" && one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "INSULTS"]).output_action == "BLOCK" && one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "INSULTS"]).output_strength == "MEDIUM"
    error_message = "detect only reports, and each side has its strength."
  }

  assert {
    condition     = one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "PROMPT_ATTACK"]).input_action == "NONE" && one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "PROMPT_ATTACK"]).input_strength == "MEDIUM" && one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "PROMPT_ATTACK"]).input_modalities == toset(["IMAGE"])
    error_message = "Prompt attacks take an action, a strength and images."
  }

  assert {
    condition     = !one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "SEXUAL"]).input_enabled && one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "SEXUAL"]).input_strength == "NONE" && one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "SEXUAL"]).input_modalities == toset(["IMAGE", "TEXT"]) && one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "SEXUAL"]).output_strength == "MEDIUM" && one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "SEXUAL"]).output_modalities == toset(["IMAGE", "TEXT"])
    error_message = "off checks nothing. output_strength follows strength, images reach the filter."
  }

  assert {
    condition     = !one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "VIOLENCE"]).output_enabled && one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "VIOLENCE"]).output_strength == "NONE" && one([for f in aws_bedrock_guardrail.this[0].content_policy_config[0].filters_config : f if f.type == "VIOLENCE"]).input_enabled
    error_message = "The output of a filter can be off alone."
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].topic_policy_config[0].topics_config[*].name == tolist(["Advice", "zoo"]) && aws_bedrock_guardrail.this[0].topic_policy_config[0].topics_config[1].examples == tolist(["A bear", "Can I feed the ape?", "Where is the lion?"]) && aws_bedrock_guardrail.this[0].topic_policy_config[0].topics_config[0].definition == "Legal advice" && aws_bedrock_guardrail.this[0].topic_policy_config[0].topics_config[0].type == "DENY" && aws_bedrock_guardrail.this[0].topic_policy_config[0].tier_config[0].tier_name == "CLASSIC"
    error_message = "Topics and examples are sorted, with the tier."
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].word_policy_config[0].words_config[*].text == tolist(["Mango", "apple pie", "zebra"]) && alltrue([for w in aws_bedrock_guardrail.this[0].word_policy_config[0].words_config : w.input_action == "NONE" && w.input_enabled && w.output_action == "NONE" && !w.output_enabled])
    error_message = "Words are sorted and take one action."
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].word_policy_config[0].managed_word_lists_config[0].type == "PROFANITY" && !aws_bedrock_guardrail.this[0].word_policy_config[0].managed_word_lists_config[0].input_enabled && aws_bedrock_guardrail.this[0].word_policy_config[0].managed_word_lists_config[0].input_action == "NONE" && aws_bedrock_guardrail.this[0].word_policy_config[0].managed_word_lists_config[0].output_enabled && aws_bedrock_guardrail.this[0].word_policy_config[0].managed_word_lists_config[0].output_action == "NONE"
    error_message = "The list of AWS has its own actions."
  }

  assert {
    condition     = [for e in aws_bedrock_guardrail.this[0].sensitive_information_policy_config[0].pii_entities_config : "${e.type} ${e.action} ${e.input_action} ${e.input_enabled} ${e.output_action} ${e.output_enabled}"] == ["AGE NONE NONE false NONE true", "EMAIL BLOCK BLOCK true BLOCK true", "NAME ANONYMIZE NONE true ANONYMIZE true", "PHONE ANONYMIZE NONE false ANONYMIZE true", "PIN BLOCK ANONYMIZE true BLOCK true"]
    error_message = "Personal data is sorted, every field is set, and action is the stronger side."
  }

  assert {
    condition     = [for e in aws_bedrock_guardrail.this[0].sensitive_information_policy_config[0].regexes_config : "${e.name} ${e.pattern} ${e.description} ${e.action} ${e.input_action} ${e.input_enabled} ${e.output_action} ${e.output_enabled}"] == ["code [A-Z]{3} Code BLOCK BLOCK true BLOCK true", "order \\bO-[0-9]{6}\\b Pattern order ANONYMIZE ANONYMIZE true NONE false"]
    error_message = "Patterns are sorted, and the description is never left to the provider."
  }

  assert {
    condition     = { for f in aws_bedrock_guardrail.this[0].contextual_grounding_policy_config[0].filters_config : f.type => f.threshold } == { GROUNDING = 0.7, RELEVANCE = 0 }
    error_message = "Both thresholds, also 0."
  }

  assert {
    condition     = startswith(aws_bedrock_guardrail_version.this[0].description, "Reviewed (rules ")
    error_message = "Your text is in the version."
  }
}

run "single_parts" {
  command = apply

  variables {
    guardrail = {
      content_filters = { for type in ["HATE", "INSULTS", "MISCONDUCT", "PROMPT_ATTACK", "SEXUAL", "VIOLENCE"] : type => { input = "off", output = "off" } }
      profanity       = {}
      grounding_check = { relevance = 0.5 }
    }
  }

  assert {
    condition     = length(aws_bedrock_guardrail.this[0].content_policy_config) == 0 && length(aws_bedrock_guardrail.this[0].topic_policy_config) == 0 && length(aws_bedrock_guardrail.this[0].sensitive_information_policy_config) == 0
    error_message = "All content filters can be off."
  }

  assert {
    condition     = length(aws_bedrock_guardrail.this[0].word_policy_config[0].words_config) == 0 && aws_bedrock_guardrail.this[0].word_policy_config[0].managed_word_lists_config[0].input_action == "BLOCK" && aws_bedrock_guardrail.this[0].word_policy_config[0].managed_word_lists_config[0].output_action == "BLOCK"
    error_message = "The list of AWS works without own words."
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].contextual_grounding_policy_config[0].filters_config[*].type == tolist(["RELEVANCE"])
    error_message = "One threshold is enough."
  }
}

run "highest_values" {
  command = plan

  variables {
    guardrail = {
      name                   = "a1234567890123456789012345678901234567890123456789"
      description            = join("", [for i in range(200) : "d"])
      blocked_input_message  = join("", [for i in range(500) : "i"])
      blocked_output_message = join("", [for i in range(500) : "o"])
      denied_topics          = { for i in range(30) : "topic ${i}" => { definition = join("", [for j in range(200) : "x"]), examples = [for j in range(5) : join("", [for k in range(100) : j])] } }
      blocked_words          = { words = [for pair in setproduct(range(100), range(100)) : "one two w${pair[0]}x${pair[1]}"] }
      patterns               = { for i in range(30) : "p${i}" => { regex = join("", [for j in range(500) : "x"]), description = join("", [for j in range(1000) : "x"]) } }
      grounding_check        = { grounding = 0.99, relevance = 0.99 }
      version_description    = join("", [for i in range(180) : "v"])
    }
  }

  assert {
    condition     = length(aws_bedrock_guardrail.this[0].topic_policy_config[0].topics_config) == 30 && length(aws_bedrock_guardrail.this[0].word_policy_config[0].words_config) == 10000 && length(aws_bedrock_guardrail.this[0].sensitive_information_policy_config[0].regexes_config) == 30 && length(aws_bedrock_guardrail_version.this[0].description) <= 200
    error_message = "Every limit of AWS can be reached."
  }
}

run "version_first" {
  command = apply

  state_key = "versions"

  variables {
    guardrail = { denied_topics = { a = { definition = "A", examples = ["a", "b"] } } }
  }

  assert {
    condition     = aws_bedrock_guardrail_version.this[0].description == "Published by Terraform (rules 003a3d30)"
    error_message = "The code of these rules is fixed. If this fails after a change of the module, every caller gets a new version: say it in the changelog."
  }
}

run "version_stays_when_the_rules_stay" {
  command = apply

  state_key = "versions"

  variables {
    tags      = { Team = "chat" }
    guardrail = { name = "other", description = "New text", denied_topics = { a = { definition = "A", examples = ["b", "a"] } } }
    alarms    = { create = true }
  }

  assert {
    condition     = aws_bedrock_guardrail_version.this[0].description == "Published by Terraform (rules 003a3d30)"
    error_message = "Name, description, tags, alarms and the order of examples make no new version."
  }
}

run "new_version_for_a_new_topic" {
  command = apply

  state_key = "versions"

  variables {
    guardrail = { denied_topics = { a = { definition = "B", examples = ["a", "b"] } } }
  }

  assert {
    condition     = startswith(aws_bedrock_guardrail_version.this[0].description, "Published by Terraform (rules ") && aws_bedrock_guardrail_version.this[0].description != "Published by Terraform (rules 003a3d30)" && aws_bedrock_guardrail_version.this[0].skip_destroy
    error_message = "A changed rule makes a new version, and the old one stays."
  }
}

run "new_version_for_a_new_filter" {
  command = apply

  state_key = "versions"

  variables {
    guardrail = { denied_topics = { a = { definition = "A", examples = ["a", "b"] } }, content_filters = { HATE = { strength = "LOW" } } }
  }

  assert {
    condition     = startswith(aws_bedrock_guardrail_version.this[0].description, "Published by Terraform (rules ") && aws_bedrock_guardrail_version.this[0].description != "Published by Terraform (rules 003a3d30)" && aws_bedrock_guardrail_version.this[0].skip_destroy
    error_message = "A changed rule makes a new version, and the old one stays."
  }
}

run "new_version_for_a_new_message" {
  command = apply

  state_key = "versions"

  variables {
    guardrail = { denied_topics = { a = { definition = "A", examples = ["a", "b"] } }, blocked_output_message = "No" }
  }

  assert {
    condition     = startswith(aws_bedrock_guardrail_version.this[0].description, "Published by Terraform (rules ") && aws_bedrock_guardrail_version.this[0].description != "Published by Terraform (rules 003a3d30)" && aws_bedrock_guardrail_version.this[0].skip_destroy
    error_message = "A changed rule makes a new version, and the old one stays."
  }
}

run "new_version_for_a_new_word" {
  command = apply

  state_key = "versions"

  variables {
    guardrail = { denied_topics = { a = { definition = "A", examples = ["a", "b"] } }, blocked_words = { words = ["a"] } }
  }

  assert {
    condition     = startswith(aws_bedrock_guardrail_version.this[0].description, "Published by Terraform (rules ") && aws_bedrock_guardrail_version.this[0].description != "Published by Terraform (rules 003a3d30)" && aws_bedrock_guardrail_version.this[0].skip_destroy
    error_message = "A changed rule makes a new version, and the old one stays."
  }
}

run "new_version_for_a_new_word_action" {
  command = apply

  state_key = "versions"

  variables {
    guardrail = { denied_topics = { a = { definition = "A", examples = ["a", "b"] } }, profanity = {} }
  }

  assert {
    condition     = startswith(aws_bedrock_guardrail_version.this[0].description, "Published by Terraform (rules ") && aws_bedrock_guardrail_version.this[0].description != "Published by Terraform (rules 003a3d30)" && aws_bedrock_guardrail_version.this[0].skip_destroy
    error_message = "A changed rule makes a new version, and the old one stays."
  }
}

run "new_version_for_a_new_personal_data" {
  command = apply

  state_key = "versions"

  variables {
    guardrail = { denied_topics = { a = { definition = "A", examples = ["a", "b"] } }, personal_data = { EMAIL = {} } }
  }

  assert {
    condition     = startswith(aws_bedrock_guardrail_version.this[0].description, "Published by Terraform (rules ") && aws_bedrock_guardrail_version.this[0].description != "Published by Terraform (rules 003a3d30)" && aws_bedrock_guardrail_version.this[0].skip_destroy
    error_message = "A changed rule makes a new version, and the old one stays."
  }
}

run "new_version_for_a_new_pattern" {
  command = apply

  state_key = "versions"

  variables {
    guardrail = { denied_topics = { a = { definition = "A", examples = ["a", "b"] } }, patterns = { a = { regex = "a" } } }
  }

  assert {
    condition     = startswith(aws_bedrock_guardrail_version.this[0].description, "Published by Terraform (rules ") && aws_bedrock_guardrail_version.this[0].description != "Published by Terraform (rules 003a3d30)" && aws_bedrock_guardrail_version.this[0].skip_destroy
    error_message = "A changed rule makes a new version, and the old one stays."
  }
}

run "new_version_for_a_new_grounding" {
  command = apply

  state_key = "versions"

  variables {
    guardrail = { denied_topics = { a = { definition = "A", examples = ["a", "b"] } }, grounding_check = { grounding = 0 } }
  }

  assert {
    condition     = startswith(aws_bedrock_guardrail_version.this[0].description, "Published by Terraform (rules ") && aws_bedrock_guardrail_version.this[0].description != "Published by Terraform (rules 003a3d30)" && aws_bedrock_guardrail_version.this[0].skip_destroy
    error_message = "A changed rule makes a new version, and the old one stays."
  }
}

run "new_version_for_a_new_tier" {
  command = apply

  state_key = "versions"

  variables {
    guardrail = { denied_topics = { a = { definition = "A", examples = ["a", "b"] } }, tier = "STANDARD" }
  }

  assert {
    condition     = startswith(aws_bedrock_guardrail_version.this[0].description, "Published by Terraform (rules ") && aws_bedrock_guardrail_version.this[0].description != "Published by Terraform (rules 003a3d30)" && aws_bedrock_guardrail_version.this[0].skip_destroy
    error_message = "A changed rule makes a new version, and the old one stays."
  }
}

run "new_version_for_a_new_key" {
  command = apply

  state_key = "versions"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    guardrail   = { denied_topics = { a = { definition = "A", examples = ["a", "b"] } } }
  }

  assert {
    condition     = startswith(aws_bedrock_guardrail_version.this[0].description, "Published by Terraform (rules ") && aws_bedrock_guardrail_version.this[0].description != "Published by Terraform (rules 003a3d30)" && aws_bedrock_guardrail_version.this[0].skip_destroy
    error_message = "A changed rule makes a new version, and the old one stays."
  }
}

run "version_off" {
  command = apply

  state_key = "versions"

  variables {
    guardrail = { publish_version = false }
  }

  assert {
    condition     = length(aws_bedrock_guardrail_version.this) == 0 && output.guardrail_version == "DRAFT"
    error_message = "Without a version, callers use DRAFT."
  }
}

run "standard_tier" {
  command = apply

  state_key = "tier"

  variables {
    guardrail = {
      tier          = "STANDARD"
      denied_topics = { a = { definition = join("", [for i in range(1000) : "x"]), examples = ["a"] } }
    }
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].cross_region_config[0].guardrail_profile_identifier == "arn:aws:bedrock:eu-central-1:111122223333:guardrail-profile/eu.guardrail.v1:0" && aws_bedrock_guardrail.this[0].content_policy_config[0].tier_config[0].tier_name == "STANDARD" && aws_bedrock_guardrail.this[0].topic_policy_config[0].tier_config[0].tier_name == "STANDARD"
    error_message = "The Standard tier gets the profile of the Region, for filters and topics."
  }

  assert {
    condition     = toset(jsondecode(output.guardrail_policy_json).Statement[0].Resource) == toset(["arn:aws:bedrock:eu-central-1:111122223333:guardrail/a1b2c3d4e5f6", "arn:aws:bedrock:eu-central-1:111122223333:guardrail-profile/eu.guardrail.v1:0", "arn:aws:bedrock:eu-north-1:111122223333:guardrail-profile/eu.guardrail.v1:0", "arn:aws:bedrock:eu-west-1:111122223333:guardrail-profile/eu.guardrail.v1:0", "arn:aws:bedrock:eu-west-3:111122223333:guardrail-profile/eu.guardrail.v1:0"])
    error_message = "An app needs the guardrail and the profile in each Region."
  }

  assert {
    condition     = length(aws_bedrock_guardrail_resource_policy.profile) == 0
    error_message = "Nobody else gets the profiles."
  }
}

run "back_to_classic" {
  command = apply

  state_key = "tier"

  assert {
    condition     = aws_bedrock_guardrail.this[0].content_policy_config[0].tier_config[0].tier_name == "CLASSIC" && length(aws_bedrock_guardrail.this[0].cross_region_config) == 0
    error_message = "Going back to Classic works."
  }

  assert {
    condition     = jsondecode(output.guardrail_policy_json).Statement[0].Resource == ["arn:aws:bedrock:eu-central-1:111122223333:guardrail/a1b2c3d4e5f6"]
    error_message = "The rights on the profiles are gone."
  }
}

run "other_profile" {
  command = apply

  variables {
    guardrail = { tier = "STANDARD", cross_region = { profile = "xx.guardrail.v2:0", regions = ["eu-west-9", "eu-central-1"] } }
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].cross_region_config[0].guardrail_profile_identifier == "arn:aws:bedrock:eu-central-1:111122223333:guardrail-profile/xx.guardrail.v2:0" && keys(local.profile_arns) == ["eu-central-1", "eu-west-9"]
    error_message = "A profile that the module does not know works with its Regions."
  }
}

run "standard_tier_in_ap_southeast_2" {
  command = apply

  override_data {
    target = data.aws_region.current
    values = { region = "ap-southeast-2" }
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    guardrail   = { tier = "STANDARD" }
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].cross_region_config[0].guardrail_profile_identifier == "arn:aws:bedrock:ap-southeast-2:111122223333:guardrail-profile/au.guardrail.v1:0" && length(local.profile_regions) == 1 && contains(local.profile_regions, "ap-southeast-2")
    error_message = "The profile and its Regions must be as in the AWS table for ap-southeast-2."
  }
}

run "standard_tier_in_ap_southeast_1" {
  command = apply

  override_data {
    target = data.aws_region.current
    values = { region = "ap-southeast-1" }
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    guardrail   = { tier = "STANDARD" }
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].cross_region_config[0].guardrail_profile_identifier == "arn:aws:bedrock:ap-southeast-1:111122223333:guardrail-profile/apac.guardrail.v1:0" && length(local.profile_regions) == 6 && contains(local.profile_regions, "ap-southeast-1")
    error_message = "The profile and its Regions must be as in the AWS table for ap-southeast-1."
  }
}

run "standard_tier_in_ap_southeast_3" {
  command = apply

  override_data {
    target = data.aws_region.current
    values = { region = "ap-southeast-3" }
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    guardrail   = { tier = "STANDARD" }
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].cross_region_config[0].guardrail_profile_identifier == "arn:aws:bedrock:ap-southeast-3:111122223333:guardrail-profile/apac.guardrail.v1:0" && length(local.profile_regions) == 9 && contains(local.profile_regions, "ap-southeast-3")
    error_message = "The profile and its Regions must be as in the AWS table for ap-southeast-3."
  }
}

run "standard_tier_in_il_central_1" {
  command = apply

  override_data {
    target = data.aws_region.current
    values = { region = "il-central-1" }
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    guardrail   = { tier = "STANDARD" }
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].cross_region_config[0].guardrail_profile_identifier == "arn:aws:bedrock:il-central-1:111122223333:guardrail-profile/eu.guardrail.v1:0" && length(local.profile_regions) == 6 && contains(local.profile_regions, "il-central-1")
    error_message = "The profile and its Regions must be as in the AWS table for il-central-1."
  }
}

run "standard_tier_in_eu_west_2" {
  command = apply

  override_data {
    target = data.aws_region.current
    values = { region = "eu-west-2" }
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    guardrail   = { tier = "STANDARD" }
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].cross_region_config[0].guardrail_profile_identifier == "arn:aws:bedrock:eu-west-2:111122223333:guardrail-profile/uk.guardrail.v1:0" && length(local.profile_regions) == 1 && contains(local.profile_regions, "eu-west-2")
    error_message = "The profile and its Regions must be as in the AWS table for eu-west-2."
  }
}

run "standard_tier_in_us_west_1" {
  command = apply

  override_data {
    target = data.aws_region.current
    values = { region = "us-west-1" }
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    guardrail   = { tier = "STANDARD" }
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].cross_region_config[0].guardrail_profile_identifier == "arn:aws:bedrock:us-west-1:111122223333:guardrail-profile/us.guardrail.v1:0" && length(local.profile_regions) == 4 && contains(local.profile_regions, "us-west-1")
    error_message = "The profile and its Regions must be as in the AWS table for us-west-1."
  }
}

run "standard_tier_in_ca_central_1" {
  command = apply

  override_data {
    target = data.aws_region.current
    values = { region = "ca-central-1" }
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    guardrail   = { tier = "STANDARD" }
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].cross_region_config[0].guardrail_profile_identifier == "arn:aws:bedrock:ca-central-1:111122223333:guardrail-profile/ca.guardrail.v1:0" && length(local.profile_regions) == 2 && contains(local.profile_regions, "ca-central-1")
    error_message = "The profile and its Regions must be as in the AWS table for ca-central-1."
  }
}

run "apac_profile_by_choice" {
  command = apply

  override_data {
    target = data.aws_region.current
    values = { region = "ap-southeast-2" }
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    guardrail   = { tier = "STANDARD", cross_region = { profile = "apac.guardrail.v1:0" } }
  }

  assert {
    condition     = length(local.profile_regions) == 6 && local.profile == "apac.guardrail.v1:0"
    error_message = "A known profile needs no Regions."
  }
}

run "govcloud" {
  command = apply

  state_key = "govcloud"

  providers = {
    aws = aws.govcloud
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    guardrail   = { tier = "STANDARD" }
    models      = { chat = { model_arn = "arn:aws-us-gov:bedrock:us-gov-west-1::foundation-model/amazon.titan-embed-text-v2:0" } }
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].cross_region_config[0].guardrail_profile_identifier == "arn:aws-us-gov:bedrock:us-gov-west-1:111122223333:guardrail-profile/us-gov.guardrail.v1:0" && tolist(values(local.profile_arns)) == tolist(["arn:aws-us-gov:bedrock:us-gov-east-1:111122223333:guardrail-profile/us-gov.guardrail.v1:0", "arn:aws-us-gov:bedrock:us-gov-west-1:111122223333:guardrail-profile/us-gov.guardrail.v1:0"])
    error_message = "Every ARN has the partition."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = aws_bedrock_guardrail.this[0].kms_key_arn == null && length(data.aws_kms_key.this) == 0
    error_message = "No key is sent."
  }

  assert {
    condition     = length(jsondecode(output.guardrail_policy_json).Statement) == 1
    error_message = "No right on a key."
  }
}

run "shared_with_organization" {
  command = apply

  state_key = "shared"

  variables {
    shared_with = { organization_id = "o-a1b2c3d4e5" }
  }

  assert {
    condition     = jsondecode(aws_bedrock_guardrail_resource_policy.guardrail[0].policy) == { Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = "*", Action = ["bedrock:ApplyGuardrail"], Resource = output.arn, Condition = { StringEquals = { "aws:PrincipalOrgID" = "o-a1b2c3d4e5" } } }] } && aws_bedrock_guardrail_resource_policy.guardrail[0].resource_arn == output.arn
    error_message = "The form of AWS for an organization, on exactly this guardrail."
  }

  assert {
    condition     = length(aws_bedrock_guardrail_resource_policy.profile) == 0
    error_message = "The Classic tier has no profiles."
  }
}

run "shared_with_units" {
  command = apply

  state_key = "shared"

  variables {
    shared_with = { organization_id = "o-a1b2c3d4e5", unit_ids = ["ou-ab12-bbbbbbbb", "ou-ab12-aaaaaaaa"] }
  }

  assert {
    condition     = jsondecode(aws_bedrock_guardrail_resource_policy.guardrail[0].policy) == { Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = "*", Action = ["bedrock:ApplyGuardrail"], Resource = output.arn, Condition = { StringEquals = { "aws:PrincipalOrgID" = "o-a1b2c3d4e5" }, "ForAnyValue:StringLike" = { "aws:PrincipalOrgPaths" = ["o-a1b2c3d4e5/*/ou-ab12-aaaaaaaa/*", "o-a1b2c3d4e5/*/ou-ab12-bbbbbbbb/*"] } } }] }
    error_message = "The form of AWS for units: both conditions in one statement."
  }
}

run "shared_with_organization_and_standard_tier" {
  command = apply

  state_key = "shared"

  variables {
    shared_with = { organization_id = "o-a1b2c3d4e5" }
    guardrail   = { tier = "STANDARD" }
  }

  assert {
    condition     = keys(aws_bedrock_guardrail_resource_policy.profile) == ["eu-central-1", "eu-north-1", "eu-west-1", "eu-west-3"]
    error_message = "One policy for the profile in each Region."
  }

  assert {
    condition     = alltrue([for region, p in aws_bedrock_guardrail_resource_policy.profile : p.resource_arn == "arn:aws:bedrock:${region}:111122223333:guardrail-profile/eu.guardrail.v1:0" && jsondecode(p.policy) == { Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = "*", Action = ["bedrock:ApplyGuardrail"], Resource = p.resource_arn, Condition = { StringEquals = { "aws:PrincipalOrgID" = "o-a1b2c3d4e5" } } }] }])
    error_message = "The same organization, and only this profile."
  }
}

run "shared_with_units_and_standard_tier" {
  command = apply

  state_key = "shared"

  variables {
    shared_with = { organization_id = "o-a1b2c3d4e5", unit_ids = ["ou-ab12-bbbbbbbb", "ou-ab12-aaaaaaaa"] }
    guardrail   = { tier = "STANDARD" }
  }

  assert {
    condition     = length(aws_bedrock_guardrail_resource_policy.profile) == 4 && alltrue([for region, p in aws_bedrock_guardrail_resource_policy.profile : p.resource_arn == "arn:aws:bedrock:${region}:111122223333:guardrail-profile/eu.guardrail.v1:0" && jsondecode(p.policy) == { Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = "*", Action = ["bedrock:ApplyGuardrail"], Resource = p.resource_arn, Condition = { StringEquals = { "aws:PrincipalOrgID" = "o-a1b2c3d4e5" }, "ForAnyValue:StringLike" = { "aws:PrincipalOrgPaths" = ["o-a1b2c3d4e5/*/ou-ab12-aaaaaaaa/*", "o-a1b2c3d4e5/*/ou-ab12-bbbbbbbb/*"] } } }] }])
    error_message = "The same units on the profile in each Region."
  }
}

run "shared_without_profiles" {
  command = apply

  state_key = "shared"

  variables {
    shared_with              = { organization_id = "o-a1b2c3d4e5" }
    guardrail                = { tier = "STANDARD" }
    share_guardrail_profiles = false
  }

  assert {
    condition     = length(aws_bedrock_guardrail_resource_policy.profile) == 0 && length(aws_bedrock_guardrail_resource_policy.guardrail) == 1
    error_message = "Another call owns the policies of the profiles."
  }
}

run "no_longer_shared" {
  command = apply

  state_key = "shared"

  assert {
    condition     = length(aws_bedrock_guardrail_resource_policy.profile) + length(aws_bedrock_guardrail_resource_policy.guardrail) == 0 && output.id != null
    error_message = "The policies go, the guardrail stays."
  }
}

run "models" {
  command = apply

  state_key = "models"

  variables {
    tags = { Team = "chat", CostCenter = "1" }
    models = {
      chat   = { model_arn = "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0", description = "Chat", tags = { CostCenter = "2", Name = "mine" } }
      search = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
      world  = { model_arn = "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/global.amazon.nova-2-lite-v1:0" }
    }
  }

  assert {
    condition     = aws_bedrock_inference_profile.this["chat"].model_source[0].copy_from == "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0" && aws_bedrock_inference_profile.this["chat"].description == "Chat" && aws_bedrock_inference_profile.this["search"].description == null
    error_message = "Source and description."
  }

  assert {
    condition     = can(regex("^shop-prod-assistant-chat-[0-9a-f]{6}$", aws_bedrock_inference_profile.this["chat"].name)) && length(distinct([for p in aws_bedrock_inference_profile.this : p.name])) == 3
    error_message = "The name ends with a code of the model, so a new profile can be there before the old one goes."
  }

  assert {
    condition     = aws_bedrock_inference_profile.this["chat"].tags == tomap({ Application = "shop", CostCenter = "2", Environment = "prod", ManagedBy = "Terraform", Name = "shop-prod-assistant-chat", Team = "chat" }) && aws_bedrock_inference_profile.this["search"].tags["CostCenter"] == "1"
    error_message = "Tags of the model win over tags, the governance tags win over both."
  }

  assert {
    condition     = keys(output.model_arns) == tolist(["chat", "search", "world"]) && output.model_arns["chat"] == "arn:aws:bedrock:eu-central-1:111122223333:application-inference-profile/a1b2c3d4e5f6"
    error_message = "The ARN by label."
  }

  assert {
    condition     = output.model_invoke_arns["chat"] == tolist([output.model_arns["chat"], "arn:aws:bedrock:eu-central-1::foundation-model/amazon.nova-2-lite-v1:0", "arn:aws:bedrock:eu-west-1::foundation-model/amazon.nova-2-lite-v1:0"])
    error_message = "The profile, and the model in each Region."
  }

  assert {
    condition     = contains(output.model_invoke_arns["world"], "arn:aws:bedrock:::foundation-model/amazon.nova-2-lite-v1:0") && length(output.model_invoke_arns["world"]) == 4
    error_message = "A global profile also needs the model without a Region."
  }
}

run "model_only" {
  command = apply

  state_key = "models"

  variables {
    guardrail   = null
    kms_key_arn = null
    models      = { chat = { model_arn = "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0" } }
  }

  assert {
    condition     = length(aws_bedrock_guardrail.this) + length(aws_bedrock_guardrail_version.this) + length(data.aws_kms_key.this) == 0 && keys(aws_bedrock_inference_profile.this) == ["chat"]
    error_message = "guardrail = null leaves only the model profiles."
  }

  assert {
    condition     = output.id == null && output.arn == null && output.guardrail_version == null && output.guardrail_policy_json == null
    error_message = "No guardrail, no values."
  }
}

run "models_off" {
  command = apply

  state_key = "models"

  assert {
    condition     = length(aws_bedrock_inference_profile.this) == 0 && output.id != null
    error_message = "Without models only the guardrail is left."
  }
}

run "alarms" {
  command = apply

  state_key = "alarms"

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:eu-central-1:111122223333:alerts"
      disabled      = ["server_errors"]
      thresholds    = { interventions = 50, latency = 1500, text_units = 0, client_errors = 9, server_errors = 1 }
    }
  }

  assert {
    condition     = keys(output.alarm_arns) == tolist(["client_errors", "interventions", "latency", "text_units", "throttled"])
    error_message = "disabled wins, and thresholds turn on the other alarms."
  }

  assert {
    condition     = local.alarms["client_errors"].threshold == 9 && local.alarms["throttled"].threshold == 0 && local.alarms["text_units"].threshold == 0 && local.alarms["latency"].threshold == 1500
    error_message = "Your thresholds, and the default for the rest."
  }

  assert {
    condition     = local.alarms["latency"].metric_queries.q1.expression == "SELECT AVG(InvocationLatency) FROM \"AWS/Bedrock/Guardrails\" WHERE GuardrailArn = '${output.arn}'" && local.alarms["interventions"].metric_queries.q1.expression == "SELECT SUM(InvocationsIntervened) FROM \"AWS/Bedrock/Guardrails\" WHERE GuardrailArn = '${output.arn}'"
    error_message = "An alarm watches all versions of only this guardrail."
  }
}

run "alarm_defaults" {
  command = apply

  state_key = "alarms"

  variables {
    alarms = { create = true }
  }

  assert {
    condition     = keys(output.alarm_arns) == tolist(["client_errors", "server_errors", "throttled"]) && local.alarms["client_errors"].threshold == 5 && local.alarms["server_errors"].threshold == 5
    error_message = "Only alarms with a good default."
  }
}

run "alarms_off" {
  command = apply

  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0 && output.id != null
    error_message = "The alarms go, the guardrail stays."
  }
}

run "highest_name" {
  command = plan

  variables {
    application = "a23456789012345678901234567890"
    name        = "a23456789"
    models      = { abcdefghijk = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", description = join("", [for i in range(200) : "d"]) } }
  }

  assert {
    condition     = length(aws_bedrock_guardrail.this[0].name) == 45 && length(aws_bedrock_inference_profile.this["abcdefghijk"].name) <= 64
    error_message = "Long names work."
  }
}

run "refuses_application" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "refuses_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "refuses_name" {
  command = plan

  variables {
    name = "chat-"
  }

  expect_failures = [var.name]
}

run "refuses_many_tags" {
  command = plan

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "refuses_aws_tags" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "refuses_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "refuses_key_id" {
  command = plan

  variables {
    kms_key_arn = "11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_missing_key" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_key_without_guardrail" {
  command = plan

  variables {
    guardrail = null
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_long_name" {
  command = plan

  variables {
    application = "a2345678901234567890123456789012345678901234567890"
  }

  expect_failures = [var.guardrail]
}

run "refuses_guardrail_name" {
  command = plan

  variables {
    guardrail = { name = "my chat" }
  }

  expect_failures = [var.guardrail]
}

run "refuses_empty_description" {
  command = plan

  variables {
    guardrail = { description = "" }
  }

  expect_failures = [var.guardrail]
}

run "refuses_long_description" {
  command = plan

  variables {
    guardrail = { description = join("", [for i in range(201) : "d"]) }
  }

  expect_failures = [var.guardrail]
}

run "refuses_empty_message" {
  command = plan

  variables {
    guardrail = { blocked_input_message = "" }
  }

  expect_failures = [var.guardrail]
}

run "refuses_long_message" {
  command = plan

  variables {
    guardrail = { blocked_output_message = join("", [for i in range(501) : "d"]) }
  }

  expect_failures = [var.guardrail]
}

run "refuses_tier" {
  command = plan

  variables {
    guardrail = { tier = "classic" }
  }

  expect_failures = [var.guardrail]
}

run "refuses_cross_region_with_classic" {
  command = plan

  variables {
    guardrail = { cross_region = { profile = "eu.guardrail.v1:0" } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_profile_arn" {
  command = plan

  variables {
    guardrail = { tier = "STANDARD", cross_region = { profile = "arn:aws:bedrock:eu-central-1:111122223333:guardrail-profile/eu.guardrail.v1:0" } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_profile_regions" {
  command = plan

  variables {
    guardrail = { tier = "STANDARD", cross_region = { profile = "eu.guardrail.v1:0", regions = ["Frankfurt"] } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_unknown_filter" {
  command = plan

  variables {
    guardrail = { content_filters = { HAET = {} } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_null_filter" {
  command = plan

  variables {
    guardrail = { content_filters = { HATE = null } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_strength" {
  command = plan

  variables {
    guardrail = { content_filters = { HATE = { strength = "NONE" } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_output_strength" {
  command = plan

  variables {
    guardrail = { content_filters = { HATE = { output_strength = "high" } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_content" {
  command = plan

  variables {
    guardrail = { content_filters = { HATE = { content = ["VIDEO"] } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_no_content" {
  command = plan

  variables {
    guardrail = { content_filters = { HATE = { content = [] } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_prompt_attack_output" {
  command = plan

  variables {
    guardrail = { content_filters = { PROMPT_ATTACK = { output = "block" } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_prompt_attack_output_strength" {
  command = plan

  variables {
    guardrail = { content_filters = { PROMPT_ATTACK = { output_strength = "LOW" } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_mask_in_filter" {
  command = plan

  variables {
    guardrail = { content_filters = { HATE = { input = "mask" } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_mask_in_filter_output" {
  command = plan

  variables {
    guardrail = { content_filters = { HATE = { output = "mask" } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_mask_in_words" {
  command = plan

  variables {
    guardrail = { blocked_words = { words = ["a"], output = "mask" } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_mask_in_profanity" {
  command = plan

  variables {
    guardrail = { profanity = { input = "mask" } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_personal_data_action" {
  command = plan

  variables {
    guardrail = { personal_data = { EMAIL = { input = "ANONYMIZE" } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_pattern_action" {
  command = plan

  variables {
    guardrail = { patterns = { a = { regex = "a", output = "hide" } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_personal_data_off" {
  command = plan

  variables {
    guardrail = { personal_data = { EMAIL = { input = "off", output = "off" } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_null_personal_data" {
  command = plan

  variables {
    guardrail = { personal_data = { EMAIL = null } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_words_off" {
  command = plan

  variables {
    guardrail = { blocked_words = { words = ["a"], input = "off", output = "off" } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_profanity_off" {
  command = plan

  variables {
    guardrail = { profanity = { input = "off", output = "off" } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_many_topics" {
  command = plan

  variables {
    guardrail = { denied_topics = { for i in range(31) : "t${i}" => { definition = "a", examples = ["a"] } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_topic_name" {
  command = plan

  variables {
    guardrail = { denied_topics = { "a/b" = { definition = "a", examples = ["a"] } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_long_definition_in_classic" {
  command = plan

  variables {
    guardrail = { denied_topics = { a = { definition = join("", [for i in range(201) : "x"]), examples = ["a"] } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_long_definition_in_standard" {
  command = plan

  variables {
    guardrail = { tier = "STANDARD", denied_topics = { a = { definition = join("", [for i in range(1001) : "x"]), examples = ["a"] } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_no_examples" {
  command = plan

  variables {
    guardrail = { denied_topics = { a = { definition = "a", examples = [] } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_many_examples" {
  command = plan

  variables {
    guardrail = { denied_topics = { a = { definition = "a", examples = ["1", "2", "3", "4", "5", "6"] } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_long_example" {
  command = plan

  variables {
    guardrail = { denied_topics = { a = { definition = "a", examples = [join("", [for i in range(101) : "x"])] } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_no_words" {
  command = plan

  variables {
    guardrail = { blocked_words = { words = [] } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_same_words" {
  command = plan

  variables {
    guardrail = { blocked_words = { words = ["Falcon", "falcon"] } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_many_words" {
  command = plan

  variables {
    guardrail = { blocked_words = { words = concat(["one"], [for pair in setproduct(range(100), range(100)) : "w${pair[0]}x${pair[1]}"]) } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_four_words" {
  command = plan

  variables {
    guardrail = { blocked_words = { words = ["one two three four"] } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_long_word" {
  command = plan

  variables {
    guardrail = { blocked_words = { words = [join("", [for i in range(101) : "x"])] } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_personal_data_type" {
  command = plan

  variables {
    guardrail = { personal_data = { BIRTHDAY = {} } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_many_patterns" {
  command = plan

  variables {
    guardrail = { patterns = { for i in range(31) : "p${i}" => { regex = "a" } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_long_pattern" {
  command = plan

  variables {
    guardrail = { patterns = { a = { regex = join("", [for i in range(501) : "x"]) } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_empty_pattern" {
  command = plan

  variables {
    guardrail = { patterns = { a = { regex = "" } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_pattern_that_looks_ahead" {
  command = plan

  variables {
    guardrail = { patterns = { a = { regex = "a(?=b)" } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_pattern_that_looks_back" {
  command = plan

  variables {
    guardrail = { patterns = { a = { regex = "(?<!a)b" } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_empty_grounding_check" {
  command = plan

  variables {
    guardrail = { grounding_check = {} }
  }

  expect_failures = [var.guardrail]
}

run "refuses_grounding_threshold" {
  command = plan

  variables {
    guardrail = { grounding_check = { grounding = 1 } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_negative_relevance" {
  command = plan

  variables {
    guardrail = { grounding_check = { relevance = -0.1 } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_no_rules" {
  command = plan

  variables {
    guardrail = { content_filters = { for type in ["HATE", "INSULTS", "MISCONDUCT", "PROMPT_ATTACK", "SEXUAL", "VIOLENCE"] : type => { input = "off", output = type == "PROMPT_ATTACK" ? null : "off" } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_standard_tier_without_use" {
  command = plan

  variables {
    guardrail = { tier = "STANDARD", profanity = {}, content_filters = { for type in ["HATE", "INSULTS", "MISCONDUCT", "PROMPT_ATTACK", "SEXUAL", "VIOLENCE"] : type => { input = "off", output = "off" } } }
  }

  expect_failures = [var.guardrail]
}

run "refuses_version_description" {
  command = plan

  variables {
    guardrail = { version_description = join("", [for i in range(181) : "d"]) }
  }

  expect_failures = [var.guardrail]
}

run "refuses_model_label" {
  command = plan

  variables {
    models = { my_chat = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" } }
  }

  expect_failures = [var.models]
}

run "refuses_null_model" {
  command = plan

  variables {
    models = { chat = null }
  }

  expect_failures = [var.models]
}

run "refuses_long_model_name" {
  command = plan

  variables {
    models = { "a23456789012345678901234567890123456789" = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" } }
  }

  expect_failures = [var.models]
}

run "refuses_double_hyphen" {
  command = plan

  variables {
    name   = "a--b"
    models = { chat = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" } }
  }

  expect_failures = [var.models]
}

run "refuses_model_id" {
  command = plan

  variables {
    models = { chat = { model_arn = "eu.amazon.nova-2-lite-v1:0" } }
  }

  expect_failures = [var.models]
}

run "refuses_own_profile_as_model" {
  command = plan

  variables {
    models = { chat = { model_arn = "arn:aws:bedrock:eu-central-1:111122223333:application-inference-profile/a1b2c3d4e5f6" } }
  }

  expect_failures = [var.models]
}

run "refuses_model_description" {
  command = plan

  variables {
    models = { chat = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", description = "" } }
  }

  expect_failures = [var.models]
}

run "refuses_model_description_with_comma" {
  command = plan

  variables {
    models = { chat = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", description = "Answers (chat), and reports" } }
  }

  expect_failures = [var.models]
}

run "refuses_model_tag_value" {
  command = plan

  variables {
    models = { chat = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", tags = { Team = "a,b" } } }
  }

  expect_failures = [var.models]
}

run "refuses_tag_value" {
  command = plan

  variables {
    tags = { Team = "a,b (c)" }
  }

  expect_failures = [var.tags]
}

run "refuses_model_tags" {
  command = plan

  variables {
    models = { chat = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", tags = { "aws:x" = "a" } } }
  }

  expect_failures = [var.models]
}

run "refuses_many_model_tags" {
  command = plan

  variables {
    models = { chat = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", tags = { for i in range(47) : "k${i}" => "v" } } }
  }

  expect_failures = [var.models]
}

run "refuses_account_in_sharing" {
  command = plan

  variables {
    shared_with = { organization_id = "444455556666" }
  }

  expect_failures = [var.shared_with]
}

run "refuses_role_in_sharing" {
  command = plan

  variables {
    shared_with = { organization_id = "arn:aws:iam::444455556666:role/chat" }
  }

  expect_failures = [var.shared_with]
}

run "refuses_everybody" {
  command = plan

  variables {
    shared_with = { organization_id = "*" }
  }

  expect_failures = [var.shared_with]
}

run "refuses_any_organization" {
  command = plan

  variables {
    shared_with = { organization_id = "o-*" }
  }

  expect_failures = [var.shared_with]
}

run "refuses_missing_organization" {
  command = plan

  variables {
    shared_with = { organization_id = null }
  }

  expect_failures = [var.shared_with]
}

run "refuses_root_as_unit" {
  command = plan

  variables {
    shared_with = { organization_id = "o-a1b2c3d4e5", unit_ids = ["r-ab12"] }
  }

  expect_failures = [var.shared_with]
}

run "refuses_any_unit" {
  command = plan

  variables {
    shared_with = { organization_id = "o-a1b2c3d4e5", unit_ids = ["ou-ab12-*"] }
  }

  expect_failures = [var.shared_with]
}

run "refuses_sharing_without_guardrail" {
  command = plan

  variables {
    guardrail   = null
    kms_key_arn = null
    shared_with = { organization_id = "o-a1b2c3d4e5" }
  }

  expect_failures = [var.shared_with]
}

run "refuses_too_many_units" {
  command = plan

  variables {
    shared_with = { organization_id = "o-a1b2c3d4e5", unit_ids = [for i in range(700) : format("ou-ab12-%08d", i)] }
  }

  expect_failures = [aws_bedrock_guardrail_resource_policy.guardrail]
}

run "refuses_alarms_without_guardrail" {
  command = plan

  variables {
    guardrail   = null
    kms_key_arn = null
    alarms      = { create = true }
  }

  expect_failures = [var.alarms]
}

run "refuses_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

run "refuses_alarm_key" {
  command = plan

  variables {
    alarms = { disabled = ["errors"] }
  }

  expect_failures = [var.alarms]
}

run "refuses_alarm_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { latency = -1 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_standard_tier_in_an_unknown_region" {
  command = plan

  override_data {
    target = data.aws_region.current
    values = { region = "sa-east-1" }
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    guardrail   = { tier = "STANDARD" }
  }

  expect_failures = [aws_bedrock_guardrail.this[0]]
}

run "refuses_profile_of_another_region" {
  command = plan

  variables {
    guardrail = { tier = "STANDARD", cross_region = { profile = "us.guardrail.v1:0" } }
  }

  expect_failures = [aws_bedrock_guardrail.this[0]]
}

run "refuses_disabled_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Disabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_aws_managed_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_asymmetric_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_for_signing" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "SIGN_VERIFY" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_of_another_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "444455556666", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}
