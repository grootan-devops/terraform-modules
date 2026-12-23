mock_provider "aws" {
  mock_resource "aws_bedrock_guardrail" {
    defaults = {
      guardrail_id  = "gr-abc123def456"
      guardrail_arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/gr-abc123def456"
      version       = "DRAFT"
    }
  }

  mock_resource "aws_bedrock_guardrail_version" {
    defaults = {
      version = "1"
    }
  }

  mock_resource "aws_bedrockagent_knowledge_base" {
    defaults = {
      id  = "KB12345678"
      arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KB12345678"
    }
  }

  mock_resource "aws_bedrockagent_data_source" {
    defaults = {
      data_source_id = "DS12345678"
    }
  }

  mock_resource "aws_bedrock_inference_profile" {
    defaults = {
      arn = "arn:aws:bedrock:us-east-1:111122223333:application-inference-profile/abc123def456"
      models = [
        { model_arn = "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0" },
        { model_arn = "arn:aws:bedrock:us-west-2::foundation-model/amazon.nova-pro-v1:0" }
      ]
    }
  }

  # Read by the key check inside the log-group child.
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

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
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
  name        = "assistant"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  guardrail = {
    content_filters = {
      HATE          = { input_strength = "HIGH", output_strength = "HIGH" }
      PROMPT_ATTACK = { input_strength = "HIGH", output_strength = "NONE" }
    }
    pii_entities = {
      EMAIL = "ANONYMIZE"
      PHONE = "BLOCK"
    }
    denied_topics = {
      investment_advice = {
        definition = "Recommendations to buy or sell securities."
        examples   = ["Which stock should I buy?"]
      }
    }
  }
}

run "guardrail_defaults" {
  command = plan

  assert {
    condition     = aws_bedrock_guardrail.this.name == "shop-dev-assistant"
    error_message = "The guardrail name must be the rendered name."
  }

  assert {
    condition     = aws_bedrock_guardrail.this.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "The guardrail must be encrypted with the caller's key."
  }

  assert {
    condition     = length(aws_bedrock_guardrail_version.this) == 0 && output.guardrail_version == null
    error_message = "No guardrail version may be published by default."
  }

  assert {
    condition     = length(aws_bedrockagent_knowledge_base.this) == 0 && length(aws_bedrock_model_invocation_logging_configuration.this) == 0
    error_message = "Knowledge base and invocation logging are off by default."
  }
}

run "knowledge_base_and_logging" {
  command = plan

  variables {
    knowledge_base = {
      create              = true
      embedding_model_arn = "arn:aws:bedrock:us-east-1::foundation-model/amazon.titan-embed-text-v2:0"
      role_arn            = "arn:aws:iam::111122223333:role/bedrock-kb"
      vector_store = {
        collection_arn = "arn:aws:aoss:us-east-1:111122223333:collection/abc123"
        index_name     = "shop-kb-index"
      }
      s3 = {
        bucket_arn         = "arn:aws:s3:::shop-dev-kb-docs"
        inclusion_prefixes = ["handbook/"]
      }
    }
    invocation_logging = {
      create   = true
      role_arn = "arn:aws:iam::111122223333:role/bedrock-logging"
    }
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this["this"].storage_configuration[0].opensearch_serverless_configuration[0].vector_index_name == "shop-kb-index"
    error_message = "The knowledge base must use the caller's vector index."
  }

  assert {
    condition     = aws_bedrockagent_data_source.this["this"].server_side_encryption_configuration[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "Data source ingestion must use the caller's key."
  }

  assert {
    condition     = module.invocation_log_group["this"].name == "/aws/bedrock/shop-dev-assistant"
    error_message = "The invocation log group must be named /aws/bedrock/<rendered name>."
  }
}

run "rejects_prompt_attack_output" {
  command = plan

  variables {
    guardrail = {
      content_filters = {
        PROMPT_ATTACK = { input_strength = "HIGH", output_strength = "LOW" }
      }
    }
  }

  expect_failures = [var.guardrail]
}

run "rejects_unknown_pii_type" {
  command = plan

  variables {
    guardrail = {
      pii_entities = { SSN_ISH = "BLOCK" }
    }
  }

  expect_failures = [var.guardrail]
}

run "rejects_knowledge_base_without_role" {
  command = plan

  variables {
    knowledge_base = {
      create              = true
      embedding_model_arn = "arn:aws:bedrock:us-east-1::foundation-model/amazon.titan-embed-text-v2:0"
      vector_store = {
        collection_arn = "arn:aws:aoss:us-east-1:111122223333:collection/abc123"
        index_name     = "shop-kb-index"
      }
      s3 = {
        bucket_arn = "arn:aws:s3:::shop-dev-kb-docs"
      }
    }
  }

  expect_failures = [var.knowledge_base]
}

run "rejects_alias_kms_key" {
  command = plan

  variables {
    kms_key_arn = "alias/assistant"
  }

  expect_failures = [var.kms_key_arn]
}

run "no_inference_profile_by_default" {
  command = plan

  assert {
    condition     = length(aws_bedrock_inference_profile.this) == 0 && length(output.inference_profile_arns) == 0
    error_message = "No inference profile may be created by default."
  }
}

run "inference_profiles" {
  command = apply

  variables {
    inference_profiles = {
      chat = {
        model_arn   = "arn:aws:bedrock:us-east-1:111122223333:inference-profile/us.amazon.nova-pro-v1:0"
        description = "Chat model."
      }
      embed = {
        model_arn = "arn:aws:bedrock:us-east-1::foundation-model/amazon.titan-embed-text-v2:0"
      }
    }
    tags = { Team = "platform", ManagedBy = "someone" }
  }

  assert {
    condition     = aws_bedrock_inference_profile.this["chat"].name == "shop-dev-assistant-chat" && aws_bedrock_inference_profile.this["embed"].name == "shop-dev-assistant-embed"
    error_message = "Each profile must be named <rendered>-<key>."
  }

  assert {
    condition     = aws_bedrock_inference_profile.this["chat"].model_source[0].copy_from == "arn:aws:bedrock:us-east-1:111122223333:inference-profile/us.amazon.nova-pro-v1:0"
    error_message = "The profile must copy from model_arn."
  }

  assert {
    condition     = aws_bedrock_inference_profile.this["chat"].tags["Team"] == "platform" && aws_bedrock_inference_profile.this["chat"].tags["ManagedBy"] == "Terraform"
    error_message = "Caller tags must be kept and the mandatory tags must win."
  }

  assert {
    condition     = length(output.inference_profile_invoke_arns["chat"]) == 3 && output.inference_profile_invoke_arns["chat"][0] == output.inference_profile_arns["chat"]
    error_message = "invoke_arns must hold the profile and each underlying model."
  }
}

run "rejects_inference_profile_key" {
  command = plan

  variables {
    inference_profiles = {
      "Chat_Model" = { model_arn = "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0" }
    }
  }

  expect_failures = [var.inference_profiles]
}

run "rejects_long_inference_profile_name" {
  command = plan

  variables {
    inference_profiles = {
      "a-key-that-makes-the-whole-profile-name-longer-than-64" = { model_arn = "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0" }
    }
  }

  expect_failures = [var.inference_profiles]
}

run "rejects_application_profile_as_source" {
  command = plan

  variables {
    inference_profiles = {
      chat = { model_arn = "arn:aws:bedrock:us-east-1:111122223333:application-inference-profile/abc123def456" }
    }
  }

  expect_failures = [var.inference_profiles]
}

run "rejects_empty_inference_profile_description" {
  command = plan

  variables {
    inference_profiles = {
      chat = {
        model_arn   = "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"
        description = ""
      }
    }
  }

  expect_failures = [var.inference_profiles]
}
