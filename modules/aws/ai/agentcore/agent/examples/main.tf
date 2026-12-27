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
  region = "eu-central-1"
}

provider "aws" {
  alias  = "partner"
  region = "eu-central-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  account_id   = "111122223333"
  region       = "eu-central-1"
  partner_role = "arn:aws:iam::444455556666:role/partner-prod-portal"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "support"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${local.region}:${local.account_id}:*"] },
      ]
    }

    log-delivery = {
      principals = { Service = ["delivery.logs.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:aws:logs:${local.region}:${local.account_id}:*"] },
      ]
    }
  }

  service_principals = {
    evaluation = {
      service         = "bedrock-agentcore.amazonaws.com"
      actions         = ["kms:Decrypt"]
      source_accounts = [local.account_id]
      source_arns     = ["arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:evaluator/*"]
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "support-alarms"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }
}

module "docs_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "docs-api-key"
  description = "JSON with the field api_key: Bearer and the token. Write the value by hand."
  kms_key_arn = module.kms.arn
}

module "bedrock" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/bedrock?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "support"
  kms_key_arn = module.kms.arn

  models = {
    chat = { model_arn = "arn:aws:bedrock:${local.region}:${local.account_id}:inference-profile/eu.anthropic.claude-sonnet-5-5" }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"

  subnets = {
    public = { type = "public", cidr_blocks = { eu-central-1a = "10.20.0.0/24", eu-central-1b = "10.20.1.0/24" } }
    agents = { type = "private", cidr_blocks = { eu-central-1a = "10.20.16.0/20", eu-central-1b = "10.20.32.0/20" } }
  }

  nat               = { mode = "regional" }
  gateway_endpoints = { s3 = { enabled = true } }
}

#trivy:ignore:AWS-0104
module "agent_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "support-agent"
  description = "Agents of the shop"
  vpc_id      = module.vpc.id
  egress      = { https = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, description = "Model, tools and web pages" } }
}

module "support_agent" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/agent?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "support"
  tags        = { Team = "support" }
  kms_key_arn = module.kms.arn

  type          = "harness"
  system_prompt = "You answer questions about orders. Look up the order first. Ask for an approval before you pay money back."

  model = {
    id          = module.bedrock.model_arns["chat"]
    invoke_arns = module.bedrock.model_invoke_arns["chat"]
    max_tokens  = 4096
  }

  guardrail = {
    arn         = module.bedrock.arn
    version     = module.bedrock.guardrail_version
    kms_key_arn = module.kms.arn
  }

  tools = {
    builtin = ["read", "retrieve_context", "todo_write"]
    gateway = ["orders___*"]
  }

  gateway = {
    targets = {
      orders = {
        description = "Orders of the shop"

        lambda = {
          arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:shop-prod-orders:live"

          tools = {
            get_order = {
              description = "Gets one order with its lines."
              input_schema = jsonencode({
                type       = "object"
                properties = { order_id = { type = "string", description = "Number of the order, such as 1042" } }
                required   = ["order_id"]
              })
            }
          }
        }
      }
    }
  }

  gateways = {
    company = { arn = "arn:aws:bedrock-agentcore:${local.region}:777788889999:gateway/company-prod-tools-a1b2c3d4e5", tools = ["handbook___*"] }
  }

  api_keys = {
    docs = { secret_arn = module.docs_key.arn, kms_key_arn = module.kms.arn }
  }

  mcp_servers = {
    docs = { url = "https://docs.example.com/mcp", headers = { Authorization = "docs" }, tools = ["search"] }
  }

  functions = {
    approve_refund = {
      description = "Asks a person of the support team if a refund is fine."
      parameters = jsonencode({
        type       = "object"
        properties = { order_id = { type = "string" }, amount = { type = "number" } }
        required   = ["order_id", "amount"]
      })
    }
  }

  skills = {
    s3 = { tone = { bucket = "shop-prod-skills", prefix = "tone/", kms_key_arn = module.kms.arn } }
  }

  container             = { image_uri = "${local.account_id}.dkr.ecr.${local.region}.amazonaws.com/shop-agent:1.0.0" }
  environment_variables = { LOG_LEVEL = "info" }

  limits = {
    idle_seconds         = 600
    max_lifetime_seconds = 7200
    max_iterations       = 20
    timeout_seconds      = 300
    max_tokens           = 50000
  }

  network = {
    subnet_ids         = module.vpc.subnet_ids["agents"]
    security_group_ids = [module.agent_security_group.id]
  }

  memory = {
    retention_days = 90
    messages       = 20

    strategies = {
      facts    = { type = "semantic", top_k = 20, relevance_score = 0.4 }
      sessions = { type = "summary", search = false }

      orders = {
        type = "semantic"
        prompts = {
          extraction    = "Take only facts about orders and deliveries from the conversation. Leave out names, addresses and payment data."
          consolidation = "Compare new facts with the old ones. Use AddMemory for a new fact, UpdateMemory for a changed one, SkipMemory for the rest."
        }
      }
    }

    model  = { id = "eu.amazon.nova-2-lite-v1:0" }
    access = { actor_ids = ["customer-*"], namespaces = ["/strategies/*/actors/customer-*"] }

    shared_with = {
      reports = { role_arn = "arn:aws:iam::777788889999:role/reports-prod-reader", namespaces = ["/strategies/*/actors/customer-*"], actor_ids = ["customer-*"] }
    }
  }

  browser          = { recording = { bucket = "shop-prod-recordings", kms_key_arn = module.kms.arn }, signing = true, in_vpc = true }
  code_interpreter = { in_vpc = true }

  endpoints = {
    live = { version = 1, description = "Used by the shop" }
  }

  evaluation = {
    evaluators = {
      polite = {
        description  = "Is the answer friendly?"
        instructions = "Read the conversation: {context}. Was the assistant polite and helpful?"
        model        = { id = "eu.amazon.nova-2-lite-v1:0", max_tokens = 1000, temperature = 0 }
        ratings = {
          Polite = { value = 1, definition = "Friendly, and the question is answered." }
          Cold   = { value = 0.5, definition = "Correct, but short or unfriendly." }
          Rude   = { value = 0, definition = "Rude, or the question is ignored." }
        }
      }
    }

    online = { endpoint = "live", builtin = ["Builtin.Helpfulness"], sampling_percent = 5, filters = [{ key = "environment", text = "prod" }] }
  }

  shared_with = {
    partner = { role_arn = local.partner_role }
  }

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/shop-prod-read-products"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/workload-boundary"

  logs = { create = true, retention_in_days = 7 }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = ["throttles"]
    thresholds    = { latency = 60000, invocations = 1000 }
  }
}

module "sales_agent" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/agent?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "sales"
  system_prompt = "You help customers to find the right product. Use what you know about them."
  model         = { id = "eu.anthropic.claude-sonnet-5-5" }

  memory = {
    existing = { arn = module.support_agent.memory_arn, strategies = module.support_agent.memory_strategies }
    access   = { actor_ids = ["customer-*"], namespaces = ["/strategies/*/actors/customer-*"] }
  }
}

module "shop_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "web"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { ask-agent = { json = module.support_agent.invoke_policy_json } }
}

module "partner_role" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"
  providers = { aws = aws.partner }

  application      = "partner"
  environment      = "prod"
  name             = "portal"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    ask-agent = {
      statements = { AssumeCallerRole = { actions = ["sts:AssumeRole"], resources = [module.support_agent.caller_role_arn] } }
    }
  }
}

module "crm_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "crm-api-key"
  description = "JSON with the field api_key. Write the value by hand."
  kms_key_arn = module.kms.arn
}

module "reports_agent" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/agent?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  kms_key_arn = module.kms.arn
  type        = "runtime"

  inline_policies = {
    read-numbers = jsonencode({
      Version   = "2012-10-17"
      Statement = [{ Effect = "Allow", Action = ["dynamodb:GetItem", "dynamodb:Query"], Resource = ["arn:aws:dynamodb:${local.region}:${local.account_id}:table/shop-prod-numbers"] }]
    })
  }

  runtime = {
    image_uri       = "${local.account_id}.dkr.ecr.${local.region}.amazonaws.com/shop-reports:1.4.0"
    protocol        = "a2a"
    request_headers = ["X-Amzn-Bedrock-AgentCore-Runtime-Custom-Tenant"]
  }

  model            = { id = "eu.anthropic.claude-sonnet-5-5" }
  memory           = { strategies = { facts = { type = "semantic" } } }
  code_interpreter = {}

  memories = {
    customers = {
      arn        = module.support_agent.memory_arn
      strategies = module.support_agent.memory_strategies
      namespaces = ["/strategies/*/actors/customer-*"]
      actor_ids  = ["customer-*"]
    }

    company = {
      arn         = "arn:aws:bedrock-agentcore:${local.region}:777788889999:memory/company_prod_rules-a1b2c3d4e5"
      kms_key_arn = "arn:aws:kms:${local.region}:777788889999:key/22222222-2222-4222-8222-222222222222"
      write       = true
    }
  }

  gateways              = { tools = { arn = "arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:gateway/shop-prod-tools-a1b2c3d4e5" } }
  api_keys              = { crm = { secret_arn = module.crm_key.arn, kms_key_arn = module.kms.arn } }
  environment_variables = { LOG_LEVEL = "info" }
  endpoints             = { live = { version = 1 } }
  shared_with           = { portal = { role_arn = "arn:aws:iam::444455556666:role/partner-prod-portal" } }
}

module "scheduler_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "nightly-reports"
  trusted_services = ["lambda.amazonaws.com"]
  inline_policies  = { ask-agent = { json = module.reports_agent.invoke_policy_json } }
}

module "portal_agent" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/agent?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "customer-portal"
  agent_name    = "shop_portal"
  system_prompt = "You help customers of the shop with their account."
  model         = { id = "eu.anthropic.claude-sonnet-5-5" }
  memory        = {}
  encryption    = "aws_key"
  role          = { arn = "arn:aws:iam::${local.account_id}:role/shop-prod-portal-agent" }

  uncompared_settings = ["Model"]

  jwt = {
    discovery_url = "https://login.example.com/.well-known/openid-configuration"
    audiences     = ["shop-portal"]
    claims        = { plan = { value = "premium" } }
  }
}
