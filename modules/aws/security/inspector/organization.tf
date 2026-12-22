resource "aws_inspector2_delegated_admin_account" "this" {
  count = var.organization.delegated_admin_account_id != null ? 1 : 0

  account_id = var.organization.delegated_admin_account_id
}

resource "aws_inspector2_organization_configuration" "this" {
  count = var.organization.auto_enable != null ? 1 : 0

  auto_enable {
    ec2             = var.organization.auto_enable.ec2
    ecr             = var.organization.auto_enable.ecr
    code_repository = var.organization.auto_enable.code_repository
    lambda          = var.organization.auto_enable.lambda
    lambda_code     = var.organization.auto_enable.lambda_code
  }
}

resource "aws_inspector2_member_association" "this" {
  for_each = var.organization.member_account_ids

  account_id = each.key

  lifecycle {
    precondition {
      condition     = each.key != data.aws_caller_identity.current.account_id
      error_message = "organization.member_account_ids includes ${each.key}, the calling account. The delegated administrator cannot be its own member; remove it from member_account_ids."
    }
  }
}
