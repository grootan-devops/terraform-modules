resource "terraform_data" "region" {
  input = local.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "role" {
  source   = "../../security/iam/role"
  for_each = { for label, item in var.services : label => item if item.role == null }

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-${each.key}-ecs-app-${terraform_data.region.output}"
  description              = "Rights of the code in the service ${local.service[each.key].name}."
  tags                     = merge(var.tags, each.value.tags)
  trusted_services         = ["ecs-tasks.amazonaws.com"]
  trust_conditions         = local.task_trust
  managed_policy_arns      = each.value.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = merge(
    { for name, policy in each.value.inline_policies : name => { json = policy } },
    { for name, statements in { module = local.task_statements[each.key] } : name => { json = jsonencode({ Version = "2012-10-17", Statement = statements }) } if each.value.shell_access || anytrue([for volume in values(each.value.volumes) : volume.efs != null || volume.s3_files != null]) },
  )
}

module "execution_role" {
  source   = "../../security/iam/role"
  for_each = { for label, item in var.services : label => item if item.execution_role == null }

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-${each.key}-ecs-start-${terraform_data.region.output}"
  description              = "Starts the containers of the service ${local.service[each.key].name}."
  tags                     = merge(var.tags, each.value.tags)
  trusted_services         = ["ecs-tasks.amazonaws.com"]
  trust_conditions         = local.task_trust
  managed_policy_arns      = each.value.execution_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = { start-containers = { json = jsonencode({ Version = "2012-10-17", Statement = local.execution_statements[each.key] }) } }
}

module "service_infrastructure_role" {
  source   = "../../security/iam/role"
  for_each = { for label, item in var.services : label => item if item.infrastructure_role == null && local.service[label].needs_infrastructure }

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-${each.key}-ecs-release-${terraform_data.region.output}"
  description              = "Lets ECS move requests, make volumes and call hooks for ${local.service[each.key].name}."
  tags                     = merge(var.tags, each.value.tags)
  trusted_services         = ["ecs.amazonaws.com"]
  managed_policy_arns      = concat([for volume in local.service[each.key].ebs : "arn:${local.partition}:iam::aws:policy/service-role/AmazonECSInfrastructureRolePolicyForVolumes"], each.value.infrastructure_policy_arns)
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = {
    for name, statements in { ecs = local.infrastructure_statements[each.key] } : name => { json = jsonencode({ Version = "2012-10-17", Statement = statements }) } if length(statements) > 0
  }
}

module "deployer_role" {
  source   = "../../security/iam/role"
  for_each = { for label, item in var.services : label => item.deployer if item.deployer != null }

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-${each.key}-ecs-deployer-${terraform_data.region.output}"
  description              = "Releases new versions of the service ${local.service[each.key].name}."
  tags                     = merge(var.tags, var.services[each.key].tags)
  trusted_principals       = { for label, arn in each.value.principal_arns : label => { arns = [arn] } }
  managed_policy_arns      = each.value.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn
  inline_policies          = { release = { json = jsonencode({ Version = "2012-10-17", Statement = local.deployer_statements[each.key] }) } }
}
