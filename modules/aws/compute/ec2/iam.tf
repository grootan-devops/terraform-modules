resource "terraform_data" "region" {
  input = local.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "role" {
  source = "../../security/iam/role"
  count  = var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-ec2-${terraform_data.region.output}"
  description              = "Rights of the servers ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["ec2.amazonaws.com"]
  managed_policy_arns      = local.managed_policy_arns
  inline_policies          = { for name, policy in var.inline_policies : name => { json = policy } if policy != null }
  permissions_boundary_arn = var.permissions_boundary_arn
}

resource "aws_iam_instance_profile" "this" {
  name = "${local.short_name}-ec2-${terraform_data.region.output}"
  role = local.role_name
  tags = local.tags
}
