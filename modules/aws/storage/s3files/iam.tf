module "service_role" {
  source = "../../security/iam/role"

  application = var.application
  environment = var.environment
  name        = "${var.name}-s3files"
  tags        = var.tags
  description = "S3 Files service role for file system ${local.rendered_name}. Synchronizes the file system with its bucket. Do not modify."

  trusted_services = ["elasticfilesystem.amazonaws.com"]
  trust_conditions = local.service_role_trust_conditions

  inline_policies = {
    s3files-bucket-sync = { json = local.service_role_policy }
  }

  permissions_boundary_arn = var.permissions_boundary_arn
}
