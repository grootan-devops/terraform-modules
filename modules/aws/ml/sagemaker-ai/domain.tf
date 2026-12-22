resource "aws_sagemaker_domain" "this" {
  for_each = var.domain.create ? { this = true } : {}

  domain_name = local.rendered_name
  auth_mode   = var.domain.auth_mode

  # VpcOnly: user traffic and the domain's own calls stay in the VPC. There is no
  # PublicInternetOnly option in this module.
  app_network_access_type = "VpcOnly"
  vpc_id                  = var.network.vpc_id
  subnet_ids              = var.network.subnet_ids
  kms_key_id              = var.kms_key_arn

  default_user_settings {
    execution_role  = var.domain.execution_role_arn
    security_groups = var.network.security_group_ids
  }

  # Keep the home EFS file system when the domain is deleted, so user data is not lost by a
  # destroy. Delete it by hand after the data is gone.
  retention_policy {
    home_efs_file_system = "Retain"
  }

  tags = local.tags
}
