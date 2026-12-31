module "retrieval_role" {
  source = "../../security/iam/role"
  count  = local.retrieval_needed && var.roles.retrieval.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-appconfig-retrieval-${terraform_data.region.output}"
  description              = "Lets AppConfig read the sources of ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["appconfig.amazonaws.com"]
  managed_policy_arns      = var.roles.retrieval.managed_policy_arns
  permissions_boundary_arn = var.roles.retrieval.permissions_boundary_arn

  inline_policies = {
    read-sources = { statements = local.retrieval_statements }
  }
}

module "monitor_role" {
  source = "../../security/iam/role"
  count  = local.monitors_needed && var.roles.monitor.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-appconfig-monitor-${terraform_data.region.output}"
  description              = "Lets AppConfig look at the alarms that roll back a deployment of ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["appconfig.amazonaws.com"]
  managed_policy_arns      = var.roles.monitor.managed_policy_arns
  permissions_boundary_arn = var.roles.monitor.permissions_boundary_arn

  inline_policies = {
    read-alarms = {
      statements = {
        ReadAlarms = {
          actions   = ["cloudwatch:DescribeAlarms"]
          resources = ["*"]
        }
      }
    }
  }
}

module "extension_role" {
  source = "../../security/iam/role"
  count  = local.extension_needed && var.roles.extension.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-appconfig-extension-${terraform_data.region.output}"
  description              = "Lets AppConfig call the functions of the extensions of ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["appconfig.amazonaws.com"]
  managed_policy_arns      = var.roles.extension.managed_policy_arns
  permissions_boundary_arn = var.roles.extension.permissions_boundary_arn

  inline_policies = {
    call-functions = {
      statements = {
        CallFunctions = {
          actions   = ["lambda:InvokeAsync", "lambda:InvokeFunction"]
          resources = distinct(flatten([for extension in values(var.extensions) : values(extension.functions)]))
        }
      }
    }
  }
}
