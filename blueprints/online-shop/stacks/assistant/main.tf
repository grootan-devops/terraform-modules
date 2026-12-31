data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "assistant"
  deletion_window_in_days = var.protect ? 30 : 7

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/*"]
      }]
    }
    log-delivery = {
      principals = { Service = ["delivery.logs.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:*"] }]
    }
  }
}

module "manuals" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "manuals"
  kms_key_arn   = module.key.arn
  force_destroy = !var.protect
  retention     = { delete_old_versions_after_days = var.old_file_versions_days }
}

module "knowledge" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/knowledge-base?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "manuals"
  description = "Manuals of the products."
  kms_key_arn = module.key.arn

  data_sources = {
    manuals = {
      s3   = { bucket_arn = module.manuals.arn, kms_key_arn = module.key.arn }
      sync = { every = "day" }
    }
  }

  logs    = { create = true, retention_in_days = var.log_retention_in_days }
  tracing = var.tracing
  alarms  = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "model" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/bedrock?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "assistant"
  kms_key_arn = module.key.arn
  guardrail   = { personal_data = { CREDIT_DEBIT_CARD_NUMBER = {} } }
  models      = { chat = { model_arn = "arn:${local.partition}:bedrock:${local.region}:${local.account_id}:inference-profile/${var.model}" } }
  alarms      = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "tools" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/gateway?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "tools"
  description = "What an assistant of the shop may use."
  kms_key_arn = module.key.arn

  targets = {
    manuals = {
      description    = "Finds passages in the manuals of the products."
      knowledge_base = { arn = module.knowledge.arn }
    }
    orders = {
      description = "Orders of the customer."
      lambda = {
        arn = var.order_status_arn
        tools = {
          order_status = {
            description = "Says where an order is. Ask the customer for the number of the order and the postcode of the delivery first."
            input_schema = jsonencode({
              type = "object"
              properties = {
                order_id = { type = "string", description = "Number of the order" }
                postcode = { type = "string", description = "Postcode of the delivery, as the customer wrote it" }
              }
              required = ["order_id", "postcode"]
            })
          }
        }
      }
    }
  }

  logs   = { create = true, retention_in_days = var.log_retention_in_days }
  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "assistant" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/agent?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "assistant"
  kms_key_arn = module.key.arn

  system_prompt = var.system_prompt

  model = {
    id          = module.model.model_arns["chat"]
    invoke_arns = module.model.model_invoke_arns["chat"]
    max_tokens  = 2048
  }
  guardrail = {
    arn         = module.model.arn
    version     = module.model.guardrail_version
    kms_key_arn = module.key.arn
  }

  gateways = { shop = { arn = module.tools.arn } }
  memory   = {}
  limits   = { max_iterations = var.assistant_limits.steps, max_tokens = var.assistant_limits.tokens }

  logs   = { create = true, retention_in_days = var.log_retention_in_days }
  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}
