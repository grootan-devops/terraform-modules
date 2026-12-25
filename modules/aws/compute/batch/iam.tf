resource "terraform_data" "region" {
  input = local.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "execution_role" {
  source = "../../security/iam/role"
  count  = length(local.ecs_jobs) > 0 && var.execution_role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-batch-execution-${terraform_data.region.output}"
  description              = "Starts the containers of the jobs ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["ecs-tasks.amazonaws.com"]
  trust_conditions         = local.task_trust
  managed_policy_arns      = var.execution_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = merge(
    { for name, policy in var.execution_inline_policies : name => { json = policy } },
    { start-containers = { json = jsonencode({ Version = "2012-10-17", Statement = local.execution_statements }) } },
  )
}

module "job_role" {
  source   = "../../security/iam/role"
  for_each = { for label, job in local.ecs_jobs : label => job if job.role == null }

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-batch-job-${each.key}-${terraform_data.region.output}"
  description              = "Rights of the code in the job ${local.rendered_name}-${each.key}."
  tags                     = var.tags
  trusted_services         = ["ecs-tasks.amazonaws.com"]
  trust_conditions         = local.task_trust
  managed_policy_arns      = each.value.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = merge(
    { for name, policy in each.value.inline_policies : name => { json = policy } },
    { for name, statements in { job = local.job_statements[each.key] } : name => { json = jsonencode({ Version = "2012-10-17", Statement = statements }) } if length(statements) > 0 },
  )
}

module "server_role" {
  source = "../../security/iam/role"
  count  = local.own_server_role ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-batch-servers-${terraform_data.region.output}"
  description              = "Lets the servers of ${local.rendered_name} join the cluster of Batch."
  tags                     = var.tags
  trusted_services         = ["ec2.amazonaws.com"]
  managed_policy_arns      = concat(local.server_policy_arns, var.server_policy_arns)
  permissions_boundary_arn = var.permissions_boundary_arn
}

resource "aws_iam_instance_profile" "this" {
  for_each = local.server_role_names

  name = "${local.short_name}-batch-${each.key}-${terraform_data.region.output}"
  role = each.value
  tags = local.tags
}

module "start_role" {
  source = "../../security/iam/role"
  count  = length(var.schedules) + length(var.events) > 0 ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-batch-start-${terraform_data.region.output}"
  description              = "Lets schedules and events start the jobs of ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = keys(local.start_trust)
  trust_conditions         = local.start_trust
  managed_policy_arns      = var.start_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = { start-jobs = { json = jsonencode({ Version = "2012-10-17", Statement = local.start_statements }) } }
}
