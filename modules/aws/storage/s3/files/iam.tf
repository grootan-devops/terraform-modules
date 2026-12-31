resource "terraform_data" "region" {
  input = local.region

  lifecycle {
    ignore_changes = [input]

    postcondition {
      condition     = self.output == data.aws_region.current.region
      error_message = "This call was made in ${self.output}, and the provider now works in ${data.aws_region.current.region}. Use the old provider, or make another module call."
    }
  }
}

module "sync_role" {
  source = "../../../security/iam/role"
  count  = var.sync_role.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-s3-files-sync-${terraform_data.region.output}"
  description              = "Lets S3 Files copy between the bucket and the file system ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["elasticfilesystem.amazonaws.com"]
  managed_policy_arns      = var.sync_role.managed_policy_arns
  permissions_boundary_arn = var.sync_role.permissions_boundary_arn

  trust_conditions = {
    "elasticfilesystem.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:s3files:${terraform_data.region.output}:${local.account_id}:file-system/*"]
    }
  }

  inline_policies = {
    sync-files = { statements = local.sync_statements }
  }
}
