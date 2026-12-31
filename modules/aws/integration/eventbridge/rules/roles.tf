module "target_role" {
  source = "../../../security/iam/role"
  count  = local.needs_target_role && var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-rules-targets-${terraform_data.region.output}"
  description              = "Lets EventBridge reach the targets of the rules ${local.rendered_name}-*."
  tags                     = var.tags
  trusted_services         = ["events.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  trust_conditions = {
    "events.amazonaws.com" = {
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = ["${local.rule_arn_prefix}/${local.rendered_name}-*"]
    }
  }

  inline_policies = {
    reach-targets = { statements = local.target_statements }
  }
}

module "replication_role" {
  source = "../../../security/iam/role"
  count  = var.global_endpoint == null ? 0 : local.replicates && var.global_endpoint.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-rules-replication-${terraform_data.region.output}"
  role_name                = local.replication_role_name
  description              = "Lets EventBridge copy events between the two buses ${local.bus_name}."
  tags                     = var.tags
  trusted_services         = ["events.amazonaws.com"]
  managed_policy_arns      = var.global_endpoint.managed_policy_arns
  permissions_boundary_arn = var.global_endpoint.permissions_boundary_arn

  inline_policies = {
    replicate-events = {
      statements = {
        ManageRules = {
          actions   = ["events:DeleteRule", "events:PutRule", "events:PutTargets", "events:RemoveTargets"]
          resources = ["arn:${local.partition}:events:*:${local.account_id}:rule/${local.bus_name == "default" ? "" : "${local.bus_name}/"}GlobalEndpointManagedRule-*"]
        }

        SendEvents = {
          actions   = ["events:PutEvents"]
          resources = ["arn:${local.partition}:events:*:${local.account_id}:event-bus/${local.bus_name}"]
        }

        PassThisRole = {
          actions    = ["iam:PassRole"]
          resources  = ["arn:${local.partition}:iam::${local.account_id}:role/${local.replication_role_name}"]
          conditions = [{ test = "StringEquals", variable = "iam:PassedToService", values = ["events.amazonaws.com"] }]
        }
      }
    }
  }
}
