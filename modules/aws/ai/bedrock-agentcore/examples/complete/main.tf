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

locals {
  application = "shop"
  environment = "prod"

  # Placeholder: the key comes from security/kms at the root of the stack.
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
}

# Guardrail, knowledge base and inference profile. The role, vector collection and bucket are placeholders.
module "bedrock" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/bedrock?ref=<version>"

  application = local.application
  environment = local.environment
  name        = "assistant"
  kms_key_arn = local.kms_key_arn

  guardrail = {
    content_filters = {
      HATE          = { input_strength = "HIGH", output_strength = "HIGH" }
      PROMPT_ATTACK = { input_strength = "HIGH", output_strength = "NONE" }
    }
    pii_entities        = { CREDIT_DEBIT_CARD_NUMBER = "BLOCK" }
    create_version      = true
    version_description = "First version."
  }

  knowledge_base = {
    create              = true
    embedding_model_arn = "arn:aws:bedrock:us-east-1::foundation-model/amazon.titan-embed-text-v2:0"
    role_arn            = "arn:aws:iam::111122223333:role/bedrock-kb"
    vector_store = {
      collection_arn = "arn:aws:aoss:us-east-1:111122223333:collection/abc123"
      index_name     = "shop-kb-index"
    }
    s3 = { bucket_arn = "arn:aws:s3:::shop-prod-kb-docs" }
  }

  inference_profiles = {
    chat = { model_arn = "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-pro-v1:0" }
  }
}

# Queries the knowledge base. Zip src/query_knowledge_base.py and upload it to the artifact bucket.
module "query_knowledge_base" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = local.application
  environment = local.environment
  name        = "query-knowledge-base"
  kms_key_arn = local.kms_key_arn

  package = {
    s3_bucket = "shop-artifacts"
    s3_key    = "query-knowledge-base/1.0.0.zip"
    runtime   = "python3.13"
    handler   = "query_knowledge_base.handler"
  }

  function = {
    timeout               = 30
    environment_variables = { KNOWLEDGE_BASE_ID = module.bedrock.knowledge_base_id }
  }

  role = {
    inline_policies = {
      retrieve = jsonencode({
        Version = "2012-10-17"
        Statement = [
          {
            Effect   = "Allow"
            Action   = "bedrock:Retrieve"
            Resource = module.bedrock.knowledge_base_arn
          },
        ]
      })
    }
  }
}

module "agent" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/bedrock-agentcore?ref=<version>"

  application = local.application
  environment = local.environment
  name        = "assistant"
  kms_key_arn = local.kms_key_arn

  model = {
    id          = module.bedrock.inference_profile_arns["chat"]
    invoke_arns = module.bedrock.inference_profile_invoke_arns["chat"]
    max_tokens  = 2048
    temperature = 0.2
  }

  guardrail = {
    arn         = module.bedrock.arn
    version     = module.bedrock.guardrail_version
    kms_key_arn = module.bedrock.kms_key_arn
  }

  system_prompt = "You are the shop assistant. Answer from the handbook and name the source document."

  gateway = {
    create      = true
    description = "Tools of the shop assistant."
    lambda_targets = {
      handbook = {
        lambda_arn  = module.query_knowledge_base.arn
        description = "Company handbook."
        tools = {
          search = {
            description = "Search the company handbook. Use it for every question about policies, returns or delivery."
            properties = {
              query       = { description = "What to look for, as a full question.", required = true }
              max_results = { description = "How many passages to return, 1 to 10.", type = "integer" }
            }
          }
        }
      }
    }
  }

  # Only the handbook search; no built-in tool.
  allowed_tools = ["@gateway/handbook___search"]

  limits = {
    max_iterations  = 10
    timeout_seconds = 300
  }

  memory = {
    event_expiry_days = 30
  }

  network = {
    subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    security_group_ids = ["sg-0123456789abcdef0"]
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
  }

  tags = {
    Team = "customer-platform"
  }
}

# The same kind of agent on an outside provider. The API key is stored in an AgentCore Identity API key
# credential provider; only its ARN appears here.
module "openai_agent" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/bedrock-agentcore?ref=<version>"

  application = local.application
  environment = local.environment
  name        = "drafts"
  kms_key_arn = local.kms_key_arn

  model = {
    provider    = "openai"
    id          = "gpt-5"
    api_key_arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default/apikeycredentialprovider/shop-openai"
  }

  system_prompt = "You write first drafts of product descriptions."

  memory = {
    mode = "disabled"
  }
}

output "agent_arn" {
  value = module.agent.arn
}

output "invoke_policy_json" {
  value = module.agent.invoke_policy_json
}
