module "logs" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-trail"
  tags              = var.tags
  log_group_name    = "/aws/cloudtrail/${local.rendered_name}"
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.logs.retention_in_days
}

module "role" {
  source = "../iam/role"
  count  = var.logs.create && var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-trail-${terraform_data.region.output}"
  description              = "Lets CloudTrail write the events of ${local.rendered_name} to CloudWatch Logs."
  tags                     = var.tags
  trusted_services         = ["cloudtrail.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  # A trail of the organization belongs to the management account, also when the delegated administrator makes it.
  trust_conditions = { "cloudtrail.amazonaws.com" = local.log_role_trust }

  inline_policies = {
    write = {
      statements = {
        WriteEvents = {
          actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
          resources = ["${module.logs[0].arn}:log-stream:*"]
        }
      }
    }
  }
}
