resource "aws_bedrockagentcore_api_key_credential_provider" "this" {
  for_each = local.api_keys

  name                  = "${local.rendered_name}-agent-${each.key}"
  api_key_secret_source = "EXTERNAL"
  tags                  = merge(local.tags, { Name = "${local.rendered_name}-agent-${each.key}" })

  api_key_secret_config {
    secret_id = each.value.secret_arn
    json_key  = each.value.json_key
  }
}

resource "aws_bedrockagentcore_browser" "this" {
  count = local.makes_browser ? 1 : 0

  name               = local.agent_name
  description        = "Browser of the agent ${local.rendered_name}"
  execution_role_arn = var.browser.recording == null ? null : var.browser.role == null ? module.browser_role[0].arn : var.browser.role.arn
  tags               = local.tags

  network_configuration {
    network_mode = var.browser.in_vpc ? "VPC" : "PUBLIC"

    dynamic "vpc_config" {
      for_each = var.browser.in_vpc ? [var.network] : []

      content {
        subnets         = vpc_config.value.subnet_ids
        security_groups = vpc_config.value.security_group_ids
      }
    }
  }

  dynamic "browser_signing" {
    for_each = var.browser.signing ? [true] : []

    content {
      enabled = true
    }
  }

  dynamic "recording" {
    for_each = var.browser.recording == null ? [] : [var.browser.recording]

    content {
      enabled = true

      s3_location {
        bucket = recording.value.bucket
        prefix = recording.value.prefix
      }
    }
  }

  depends_on = [module.browser_role]
}

module "browser_role" {
  source = "../../../security/iam/role"
  count  = local.recording == null ? 0 : var.browser.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-agent-browser-${terraform_data.region.output}"
  description              = "Lets the browser of the agent ${local.rendered_name} write its recordings."
  tags                     = var.tags
  trusted_services         = ["bedrock-agentcore.amazonaws.com"]
  trust_conditions         = local.agentcore_trust
  managed_policy_arns      = var.browser.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = {
    write-recordings = { json = jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [
          {
            Sid      = "WriteRecordings"
            Effect   = "Allow"
            Action   = ["s3:AbortMultipartUpload", "s3:GetObject", "s3:ListMultipartUploadParts", "s3:PutObject"]
            Resource = ["arn:${local.partition}:s3:::${var.browser.recording.bucket}/${var.browser.recording.prefix}/*"]
          },
          {
            Sid      = "FindRecordings"
            Effect   = "Allow"
            Action   = ["s3:ListBucket"]
            Resource = ["arn:${local.partition}:s3:::${var.browser.recording.bucket}"]
          },
          {
            Sid      = "WriteLogs"
            Effect   = "Allow"
            Action   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"]
            Resource = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/bedrock-agentcore/*"]
          },
        ],
        [for key in [var.browser.recording.kms_key_arn] : {
          Sid      = "EncryptRecordings"
          Effect   = "Allow"
          Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
          Resource = [key]
        } if key != null],
      )
    }) }
  }
}

resource "aws_bedrockagentcore_code_interpreter" "this" {
  count = local.makes_sandbox ? 1 : 0

  name               = local.agent_name
  description        = "Code interpreter of the agent ${local.rendered_name}"
  execution_role_arn = var.code_interpreter.role == null ? null : var.code_interpreter.role.arn
  tags               = local.tags

  network_configuration {
    network_mode = var.code_interpreter.in_vpc ? "VPC" : var.code_interpreter.internet ? "PUBLIC" : "SANDBOX"

    dynamic "vpc_config" {
      for_each = var.code_interpreter.in_vpc ? [var.network] : []

      content {
        subnets         = vpc_config.value.subnet_ids
        security_groups = vpc_config.value.security_group_ids
      }
    }
  }
}
