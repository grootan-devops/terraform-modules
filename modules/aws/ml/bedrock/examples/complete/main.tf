terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# Placeholder ARNs. The key comes from security/kms, the roles are created by the stack, and the
# vector collection (aoss) and the document bucket belong to the data platform.
module "bedrock" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ml/bedrock?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "assistant"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  guardrail = {
    blocked_input_message  = "Sorry, I can't help with that request."
    blocked_output_message = "Sorry, I can't share that response."
    description            = "Guardrail for the customer assistant."
    content_filters = {
      SEXUAL        = { input_strength = "HIGH", output_strength = "HIGH" }
      VIOLENCE      = { input_strength = "MEDIUM", output_strength = "MEDIUM" }
      HATE          = { input_strength = "HIGH", output_strength = "HIGH" }
      INSULTS       = { input_strength = "MEDIUM", output_strength = "MEDIUM" }
      MISCONDUCT    = { input_strength = "HIGH", output_strength = "HIGH" }
      PROMPT_ATTACK = { input_strength = "HIGH", output_strength = "NONE" }
    }
    pii_entities = {
      EMAIL                     = "ANONYMIZE"
      PHONE                     = "ANONYMIZE"
      CREDIT_DEBIT_CARD_NUMBER  = "BLOCK"
      US_SOCIAL_SECURITY_NUMBER = "BLOCK"
    }
    denied_topics = {
      legal_advice = {
        definition = "Legal opinions about specific disputes or contracts."
        examples   = ["Can I break my lease early without penalty?"]
      }
    }
    blocked_words       = ["internal-codename"]
    profanity_filter    = true
    create_version      = true
    version_description = "Reviewed 2026-12."
  }

  knowledge_base = {
    create              = true
    embedding_model_arn = "arn:aws:bedrock:us-east-1::foundation-model/amazon.titan-embed-text-v2:0"
    role_arn            = "arn:aws:iam::111122223333:role/bedrock-kb"
    vector_store = {
      collection_arn = "arn:aws:aoss:us-east-1:111122223333:collection/abc123"
      index_name     = "shop-kb-index"
    }
    s3 = {
      bucket_arn         = "arn:aws:s3:::shop-prod-kb-docs"
      inclusion_prefixes = ["handbook/"]
    }
    chunking = {
      max_tokens         = 300
      overlap_percentage = 20
    }
  }

  invocation_logging = {
    create            = true
    role_arn          = "arn:aws:iam::111122223333:role/bedrock-logging"
    retention_in_days = 90
  }

  inference_profiles = {
    chat = {
      model_arn   = "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0"
      description = "Customer assistant chat model."
    }
  }

  tags = {
    Team = "customer-platform"
  }
}

output "inference_profile_arns" {
  value = module.bedrock.inference_profile_arns
}

output "guardrail_version" {
  value = module.bedrock.guardrail_version
}
