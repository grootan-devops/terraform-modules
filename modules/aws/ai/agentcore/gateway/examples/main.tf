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
  region = local.region
}

provider "aws" {
  alias  = "partner"
  region = local.region

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  account_id   = "111122223333"
  region       = "us-east-1"
  topic_arn    = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-agent-alarms"
  partner_role = "arn:aws:iam::444455556666:role/partner-prod-support-agent"
  agent_arn    = "arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:runtime/reports-AbCdEfGhIj"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "agents"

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
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "agent-alarms"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }
}

module "parts_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "parts-api-key"
  description = "JSON with the field api_key. Write the value by hand."
  kms_key_arn = module.kms.arn
}

module "crm_client" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "crm-client"
  description = "JSON with the field client_secret. Write the value by hand."
  kms_key_arn = module.kms.arn
}

module "tools" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/gateway?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "tools"
  description   = "Tools for the agents of the shop"
  tags          = { Team = "agents" }
  kms_key_arn   = module.kms.arn
  error_details = false

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/shop-prod-agent-tools"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/workload-boundary"

  mcp = {
    instructions            = "Look into the handbook first. Search the web only for prices of other shops."
    tool_search             = true
    versions                = ["2025-06-18", "2025-11-25"]
    streaming               = true
    session_timeout_seconds = 3600
  }

  api_keys = {
    parts = { secret_arn = module.parts_key.arn, json_key = "api_key", kms_key_arn = module.kms.arn }
  }

  oauth_clients = {
    crm = {
      client_id             = "shop-gateway"
      secret_arn            = module.crm_client.arn
      kms_key_arn           = module.kms.arn
      client_authentication = "CLIENT_SECRET_BASIC"
      discovery_url         = "https://login.example.com/.well-known/openid-configuration"
    }
  }

  targets = {
    orders = {
      description = "Orders of the shop"

      lambda = {
        arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:shop-prod-orders"

        tools = {
          get_order = {
            description = "Gets one order with its lines."
            input_schema = jsonencode({
              type       = "object"
              properties = { order_id = { type = "string", description = "Number of the order, such as 1042" } }
              required   = ["order_id"]
            })
          }

          refund_order = {
            description = "Pays money back for an order."
            input_schema = jsonencode({
              type = "object"
              properties = {
                order_id = { type = "string", description = "Number of the order" }
                amount   = { type = "integer", description = "Whole euros" }
              }
              required = ["order_id", "amount"]
            })
          }
        }
      }
    }

    parts = {
      description = "Parts of the supplier, over his API"
      openapi     = { s3 = { uri = "s3://shop-prod-schemas/parts.json", bucket_owner = local.account_id, kms_key_arn = module.kms.arn } }
      login       = { type = "api_key", label = "parts", header = "x-api-key" }
      forward     = { request_headers = ["x-correlation-id"] }
    }

    crm = {
      description = "Customers, from the MCP server of the CRM"
      mcp_server  = { url = "https://crm.example.com/mcp" }
      login       = { type = "oauth", label = "crm", scopes = ["customers/read"] }
    }

    reports = {
      description = "The reports agent, an MCP server on AgentCore Runtime"
      mcp_server  = { url = "https://bedrock-agentcore.${local.region}.amazonaws.com/runtimes/${urlencode(local.agent_arn)}/invocations?qualifier=DEFAULT" }
      login       = { service = "bedrock-agentcore", resource_arns = [local.agent_arn] }
    }

    warehouse = {
      description = "Server in the VPC"
      mcp_server  = { url = "https://warehouse.internal.example.com/mcp" }
      login       = { type = "none" }

      private_network = {
        vpc_id             = "vpc-0a1b2c3d4e5f60001"
        subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
        security_group_ids = ["sg-0a1b2c3d4e5f60001"]
      }
    }

    stock = {
      description = "Stock, from API Gateway"

      api_gateway = {
        rest_api_id = "a1b2c3d4e5"
        stage       = "prod"
        methods     = { "/items/{id}" = ["GET"] }
        tool_names  = { get_item = { path = "/items/{id}", method = "GET", description = "Gets the stock of one item." } }
      }
    }

    jobs = {
      description = "Nightly jobs of the shop, in EventBridge Scheduler"

      smithy = {
        s3        = { uri = "s3://shop-prod-schemas/scheduler-2021-06-30.json", kms_key_arn = module.kms.arn }
        actions   = ["scheduler:GetSchedule"]
        resources = ["arn:aws:scheduler:${local.region}:${local.account_id}:schedule/shop-prod/*"]
      }
    }

    handbook = {
      knowledge_base = {
        arn         = "arn:aws:bedrock:${local.region}:${local.account_id}:knowledge-base/ABCDEFGHIJ"
        description = "Handbook and rules of the shop"
        results     = 5
        agentic     = { max_steps = 3 }
      }
    }

    web = {
      web_search = { exclude_domains = ["example.net"] }
    }
  }

  policy_mode   = "LOG_ONLY"
  policy_checks = "schema"

  policies = {
    read_everything = <<-EOT
      permit(
        principal is AgentCore::IamEntity,
        action in [
          AgentCore::Action::"orders",
          AgentCore::Action::"parts",
          AgentCore::Action::"crm",
          AgentCore::Action::"handbook",
          AgentCore::Action::"web"
        ],
        resource == AgentCore::Gateway::"{gateway_arn}"
      );
    EOT

    no_large_refunds = <<-EOT
      forbid(
        principal,
        action == AgentCore::Action::"orders___refund_order",
        resource == AgentCore::Gateway::"{gateway_arn}"
      )
      when { context.input.amount > 100 };
    EOT

    no_other_address = <<-EOT
      forbid(
        principal,
        action in AgentCore::Action::"jobs",
        resource == AgentCore::Gateway::"{gateway_arn}"
      )
      when { context.input has Endpoint };
    EOT
  }

  interceptors = {
    request  = { function_arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:shop-prod-check-request", pass_headers = true }
    response = { function_arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:shop-prod-hide-names" }
  }

  rate_limits = {
    per-target = {
      description = "Protects the systems behind the tools"
      by          = ["target"]
      limits = [
        { match = { target = "crm" }, requests_per_second = 5, connections = 10 },
        { requests_per_second = 50 },
      ]
    }

    per-caller = {
      by     = ["caller", "tool"]
      limits = [{ requests_per_minute = 120 }]
    }
  }

  shared_with = {
    partner = { role_arn = local.partner_role }
  }

  logs   = { create = true, retention_in_days = 7 }
  traces = true

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = ["throttled"]
    thresholds    = { user_errors = 50, latency = 5000, denied = 10 }
  }
}

module "support_agent_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "support-agent"
  trusted_services = ["bedrock-agentcore.amazonaws.com"]
  trust_conditions = { "bedrock-agentcore.amazonaws.com" = { source_accounts = [local.account_id] } }
  inline_policies  = { call-tools = { json = module.tools.invoke_policy_json } }
}

module "partner_agent_role" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"
  providers = { aws = aws.partner }

  application      = "partner"
  environment      = "prod"
  name             = "support-agent"
  trusted_services = ["bedrock-agentcore.amazonaws.com"]
  trust_conditions = { "bedrock-agentcore.amazonaws.com" = { source_accounts = ["444455556666"] } }
  inline_policies  = { call-tools = { json = module.tools.invoke_policy_json } }
}

module "agents_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "agents-gateway"
  trusted_services = ["bedrock-agentcore.amazonaws.com"]
  trust_conditions = {
    "bedrock-agentcore.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = ["arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:gateway/shop-prod-agents-*"]
    }
  }

  inline_policies = {
    call-agents = {
      statements = {
        CallAgents = {
          actions   = ["bedrock-agentcore:InvokeAgentRuntime"]
          resources = [for name in ["support_v1-AbCdEfGhIj", "support_v2-AbCdEfGhIj"] : "arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:runtime/${name}*"]
        }
      }
    }
  }
}

module "agents" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/gateway?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "agents-for-the-customers-of-the-shop"
  gateway_name = "shop-prod-agents"
  description  = "One address for the support agents"
  protocol     = "http"
  encryption   = "aws_key"
  role         = { arn = module.agents_role.arn }

  authorizer = "jwt"
  jwt = {
    discovery_url = "https://login.example.com/.well-known/openid-configuration"
    audiences     = ["shop-agents"]
    clients       = ["shop-app"]
    scopes        = ["agents/use"]
    claims        = { groups = { any_of = ["customers", "staff"] } }
  }

  targets = {
    support-v1 = { runtime = { arn = "arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:runtime/support_v1-AbCdEfGhIj" } }
    support-v2 = { runtime = { arn = "arn:aws:bedrock-agentcore:${local.region}:${local.account_id}:runtime/support_v2-AbCdEfGhIj", endpoint = "DEFAULT" } }
  }

  rules = {
    try-v2 = {
      priority    = 100
      description = "One request in ten goes to the new version"
      paths       = ["support-v1"]
      split       = { support-v1 = 90, support-v2 = 10 }
    }
  }
}
