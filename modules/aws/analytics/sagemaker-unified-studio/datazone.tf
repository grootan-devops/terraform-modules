resource "aws_datazone_domain" "this" {
  name        = local.rendered_name
  description = var.description

  # The current SageMaker Unified Studio domain version. It is fixed, not an input: V1 domains
  # are not created by this module.
  domain_version = "V2"

  domain_execution_role = var.domain_execution_role_arn
  service_role          = var.service_role_arn
  kms_key_identifier    = data.aws_kms_key.this.arn

  # Sign-in goes through the IAM Identity Center instance of this account and Region.
  single_sign_on {
    type            = "IAM_IDC"
    user_assignment = var.user_assignment
  }

  tags = local.tags
}
