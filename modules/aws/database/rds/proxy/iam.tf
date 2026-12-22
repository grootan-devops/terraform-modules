# RDS Proxy supports no global condition context keys, so the trust has no source conditions;
# the exact Resource lists in the inline policy are the limit.
module "role" {
  source = "../../../security/iam/role"

  application = var.application
  environment = var.environment
  name        = "${var.name}-proxy"
  tags        = var.tags
  description = "RDS Proxy ${local.rendered_name} reads its Secrets Manager secrets."

  trusted_services = ["rds.amazonaws.com"]

  inline_policies = {
    secrets = { json = local.role_policy_json }
  }

  permissions_boundary_arn = var.permissions_boundary_arn
}
