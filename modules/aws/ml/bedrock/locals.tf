locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  invocation_log_group_name = "/aws/bedrock/${local.rendered_name}"

  knowledge_base = one(values(aws_bedrockagent_knowledge_base.this))
}
