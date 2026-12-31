provider "aws" {
  region = "us-east-1"
}

variables {
  application = "bedrock-sbx"
  environment = "dev"
  name        = "it"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "setup_organization" {
  state_key = "organization"

  module {
    source = "./tests/sandbox/organization"
  }
}

run "defaults" {
  variables {
    kms_key_arn = run.setup_kms.arn
  }

  assert {
    condition     = can(regex("^arn:aws:bedrock:us-east-1:[0-9]{12}:guardrail/[a-z0-9]+$", output.arn)) && output.guardrail_version == "1"
    error_message = "AWS must create the guardrail and publish version 1."
  }
}

run "defaults_no_change" {
  command = plan

  variables {
    kms_key_arn = run.setup_kms.arn
  }

  assert {
    condition     = output.arn == run.defaults.arn && output.guardrail_version == run.defaults.guardrail_version && aws_bedrock_guardrail.this[0].updated_at != null
    error_message = "A second plan must not change anything."
  }
}

run "every_rule" {
  variables {
    kms_key_arn = run.setup_kms.arn
    guardrail = {
      tier = "STANDARD"
      content_filters = {
        INSULTS  = { input = "detect", output = "off", strength = "LOW" }
        SEXUAL   = { content = ["TEXT", "IMAGE"] }
        VIOLENCE = { input = "off", content = ["IMAGE"] }
      }
      denied_topics = {
        "Legal advice" = { definition = "Opinions about a contract or a dispute.", examples = ["Is this contract valid?", "Can I sue the shop?"] }
        Investment     = { definition = "Advice about money and shares.", examples = ["Should I buy gold?"] }
      }
      blocked_words = { words = ["zebra", "Falcon", "apple pie"], input = "detect", output = "block" }
      profanity     = { input = "off" }
      personal_data = {
        PHONE = { input = "off", output = "mask" }
        EMAIL = { input = "mask", output = "mask" }
        AGE   = { input = "detect", output = "detect" }
      }
      patterns = {
        order    = { regex = "\\bO-[0-9]{6}\\b", input = "off", output = "mask" }
        customer = { regex = "\\bC-[0-9]{6}\\b" }
      }
      grounding_check = { grounding = 0.7, relevance = 0.7 }
    }
    models = {
      chat  = { model_arn = "arn:aws:bedrock:us-east-1:${split(":", run.setup_kms.arn)[4]}:inference-profile/us.amazon.nova-2-lite-v1:0", description = "Sandbox" }
      world = { model_arn = "arn:aws:bedrock:us-east-1:${split(":", run.setup_kms.arn)[4]}:inference-profile/global.amazon.nova-2-lite-v1:0" }
      embed = { model_arn = "arn:aws:bedrock:us-east-1::foundation-model/amazon.titan-embed-text-v2:0" }
    }
    shared_with = { organization_id = run.setup_organization.id }
    alarms      = { create = true, thresholds = { interventions = 10, latency = 1000, text_units = 1000 } }
  }

  assert {
    condition     = output.arn == run.defaults.arn && output.guardrail_version == "2"
    error_message = "AWS must change the guardrail in place and publish version 2."
  }

  assert {
    condition     = length(output.model_invoke_arns["chat"]) == 4 && contains(output.model_invoke_arns["world"], "arn:aws:bedrock:::foundation-model/amazon.nova-2-lite-v1:0") && length(output.alarm_arns) == 6
    error_message = "AWS must create the model profiles with a model in each Region, and the alarms."
  }

  assert {
    condition     = length(aws_bedrock_guardrail_resource_policy.profile) == 3
    error_message = "AWS must accept a policy for the organization on the guardrail and on each guardrail profile."
  }
}

run "every_rule_no_change" {
  command = plan

  variables {
    kms_key_arn = run.setup_kms.arn
    guardrail = {
      tier = "STANDARD"
      content_filters = {
        INSULTS  = { input = "detect", output = "off", strength = "LOW" }
        SEXUAL   = { content = ["TEXT", "IMAGE"] }
        VIOLENCE = { input = "off", content = ["IMAGE"] }
      }
      denied_topics = {
        "Legal advice" = { definition = "Opinions about a contract or a dispute.", examples = ["Is this contract valid?", "Can I sue the shop?"] }
        Investment     = { definition = "Advice about money and shares.", examples = ["Should I buy gold?"] }
      }
      blocked_words = { words = ["zebra", "Falcon", "apple pie"], input = "detect", output = "block" }
      profanity     = { input = "off" }
      personal_data = {
        PHONE = { input = "off", output = "mask" }
        EMAIL = { input = "mask", output = "mask" }
        AGE   = { input = "detect", output = "detect" }
      }
      patterns = {
        order    = { regex = "\\bO-[0-9]{6}\\b", input = "off", output = "mask" }
        customer = { regex = "\\bC-[0-9]{6}\\b" }
      }
      grounding_check = { grounding = 0.7, relevance = 0.7 }
    }
    models = {
      chat  = { model_arn = "arn:aws:bedrock:us-east-1:${split(":", run.setup_kms.arn)[4]}:inference-profile/us.amazon.nova-2-lite-v1:0", description = "Sandbox" }
      world = { model_arn = "arn:aws:bedrock:us-east-1:${split(":", run.setup_kms.arn)[4]}:inference-profile/global.amazon.nova-2-lite-v1:0" }
      embed = { model_arn = "arn:aws:bedrock:us-east-1::foundation-model/amazon.titan-embed-text-v2:0" }
    }
    shared_with = { organization_id = run.setup_organization.id }
    alarms      = { create = true, thresholds = { interventions = 10, latency = 1000, text_units = 1000 } }
  }

  assert {
    condition     = output.guardrail_version == run.every_rule.guardrail_version && output.model_arns == run.every_rule.model_arns && aws_bedrock_guardrail.this[0].updated_at != null
    error_message = "AWS must return every list in the order that the module sends, so that a second plan is empty."
  }
}

run "only_patterns" {
  variables {
    kms_key_arn = run.setup_kms.arn
    guardrail = {
      content_filters = { for type in ["HATE", "INSULTS", "MISCONDUCT", "PROMPT_ATTACK", "SEXUAL", "VIOLENCE"] : type => { input = "off", output = "off" } }
      patterns        = { customer = { regex = "\\bC-[0-9]{6}\\b" } }
    }
  }

  assert {
    condition     = output.arn == run.defaults.arn && output.guardrail_version == "3"
    error_message = "AWS must remove the other rules, the profile and the policies."
  }
}

run "aws_key" {
  variables {
    encryption = "aws_key"
  }

  assert {
    condition     = output.arn == run.defaults.arn && aws_bedrock_guardrail.this[0].kms_key_arn == null && output.guardrail_version == "4"
    error_message = "AWS must take the key away in place."
  }
}
