module "replication_role" {
  source   = "../../security/iam/role"
  for_each = var.replication.create ? toset(["replication"]) : toset([])

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-replication"
  description              = "S3 replication role for bucket ${local.bucket_name}."
  trusted_services         = ["s3.amazonaws.com"]
  permissions_boundary_arn = var.permissions_boundary_arn
  tags                     = var.tags

  inline_policies = {
    replication = { json = local.replication_policy }
  }
}
