locals {
  agentcore_via_service = "bedrock-agentcore.${local.region}.amazonaws.com"

  gateway_statements = concat(
    [
      {
        Sid       = "UseKey"
        Effect    = "Allow"
        Action    = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
        Resource  = data.aws_kms_key.this.arn
        Condition = { StringEquals = { "kms:ViaService" = local.agentcore_via_service } }
      },
      {
        Sid      = "GrantKey"
        Effect   = "Allow"
        Action   = ["kms:CreateGrant"]
        Resource = data.aws_kms_key.this.arn
        Condition = {
          StringEquals                = { "kms:ViaService" = local.agentcore_via_service, "kms:GrantConstraintType" = "EncryptionContextSubset" }
          "ForAllValues:StringEquals" = { "kms:GrantOperations" = ["Decrypt", "GenerateDataKey"] }
        }
      },
    ],
    [for statement in [
      {
        Sid      = "InvokeTargets"
        Effect   = "Allow"
        Action   = ["lambda:InvokeFunction"]
        Resource = [for key in sort(keys(var.gateway.lambda_targets)) : var.gateway.lambda_targets[key].lambda_arn]
      },
    ] : statement if length(var.gateway.lambda_targets) > 0],
    [for statement in [
      {
        Sid      = "QueryKnowledgeBases"
        Effect   = "Allow"
        Action   = ["bedrock:GetKnowledgeBase", "bedrock:Retrieve"]
        Resource = [for key in sort(keys(var.gateway.knowledge_bases)) : var.gateway.knowledge_bases[key].arn]
      },
    ] : statement if length(var.gateway.knowledge_bases) > 0],
    [for statement in [
      {
        Sid      = "AgenticRetrieve"
        Effect   = "Allow"
        Action   = ["bedrock:AgenticRetrieveStream"]
        Resource = "*"
      },
    ] : statement if anytrue([for target in values(var.gateway.knowledge_bases) : contains(target.tools, "AgenticRetrieveStream")])],
  )
}

resource "aws_iam_role" "gateway" {
  for_each = var.gateway.create ? toset(["this"]) : toset([])

  name                 = "${local.id}-gateway"
  description          = "Service role of the AgentCore gateway ${local.id}."
  permissions_boundary = var.permissions_boundary_arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowAgentCoreGateway"
        Effect    = "Allow"
        Principal = { Service = "bedrock-agentcore.amazonaws.com" }
        Action    = "sts:AssumeRole"
        Condition = {
          StringEquals = { "aws:SourceAccount" = local.account }
          ArnLike      = { "aws:SourceArn" = "${local.agentcore_arn}:gateway/${local.id}-*" }
        }
      },
    ]
  })

  tags = merge(local.tags, { Name = "${local.rendered_name}-gateway" })
}

resource "aws_iam_role_policy" "gateway" {
  for_each = aws_iam_role.gateway

  name   = "gateway"
  role   = each.value.id
  policy = jsonencode({ Version = "2012-10-17", Statement = local.gateway_statements })
}
