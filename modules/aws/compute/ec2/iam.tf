# The role module owns attachments exclusively: a policy attached to this role elsewhere is removed on
# the next apply. Pass every policy through instance_profile.
module "role" {
  source = "../../security/iam/role"
  count  = local.create_role ? 1 : 0

  application = var.application
  environment = var.environment
  name        = var.name
  tags        = var.tags
  description = "EC2 instance role of ${local.rendered_name}"
  path        = var.instance_profile.path

  trusted_services    = [local.instance_role_service]
  managed_policy_arns = local.managed_policy_arns
  inline_policies     = { for name, policy in var.instance_profile.inline_policies : name => { json = policy } }

  permissions_boundary_arn = local.role_permissions_boundary_arn
}
