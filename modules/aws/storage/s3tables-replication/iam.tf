module "role" {
  source = "../../security/iam/role"

  application = var.application
  environment = var.environment
  name        = "${var.name}-replication"
  description = "S3 Tables replication role for ${local.rendered_name}."
  tags        = var.tags

  # The AWS replication guide shows no confused-deputy condition for this principal.
  trusted_services = ["replication.s3tables.amazonaws.com"]

  inline_policies = {
    s3tables-replication = { json = local.replication_policy }
  }

  permissions_boundary_arn = var.role.permissions_boundary_arn
}
