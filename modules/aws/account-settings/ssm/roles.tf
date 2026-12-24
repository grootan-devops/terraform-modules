module "host_role" {
  source = "../../security/iam/role"
  count  = local.create_host_role ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-ssm-host-management-${terraform_data.region.output}"
  path                     = "/service-role/"
  description              = "Lets Systems Manager manage every EC2 instance of ${local.region} without an instance profile."
  tags                     = var.tags
  trusted_services         = ["ssm.amazonaws.com"]
  managed_policy_arns      = concat(["arn:${local.partition}:iam::aws:policy/AmazonSSMManagedEC2InstanceDefaultPolicy"], var.default_host_management.managed_policy_arns)
  permissions_boundary_arn = var.default_host_management.permissions_boundary_arn
  inline_policies          = local.node_policy_needed ? { sessions = { json = jsonencode({ Version = "2012-10-17", Statement = local.node_statements }) } } : {}
}
