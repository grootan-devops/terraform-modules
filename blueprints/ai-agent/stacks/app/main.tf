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
  name                    = "app"
  deletion_window_in_days = var.protect ? 30 : 7

  service_principals = {
    for service in ["cloudwatch"] : service => {
      service         = "${service}.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/*"]
      }]
    }
    log-delivery = {
      principals = { Service = ["delivery.logs.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:*"] }]
    }
  }
}

module "model" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/bedrock?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "agent"
  kms_key_arn = module.key.arn
  models      = { chat = { model_arn = "arn:${local.partition}:bedrock:${local.region}:${local.account_id}:inference-profile/${var.model}" } }
  alarms      = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "agent" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/agent?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "agent"
  kms_key_arn = module.key.arn

  system_prompt = var.system_prompt

  model = {
    id          = module.model.model_arns["chat"]
    invoke_arns = module.model.model_invoke_arns["chat"]
    max_tokens  = 4096
  }
  guardrail = {
    arn         = module.model.arn
    version     = module.model.guardrail_version
    kms_key_arn = module.key.arn
  }

  gateway = {
    targets = merge(
      { documents = { description = "Finds passages in the documents.", knowledge_base = { arn = var.knowledge.arn } } },
      { for label, tool in var.tools : label => { description = tool.description, lambda = { arn = tool.function_arn, tools = tool.tools } } },
    )
  }

  memory = {
    retention_days = var.memory_days
    strategies     = { facts = { type = "semantic" } }
  }
  limits = { max_iterations = var.limits.steps, max_tokens = var.limits.tokens }

  logs   = { create = true, retention_in_days = var.log_retention_in_days }
  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}
