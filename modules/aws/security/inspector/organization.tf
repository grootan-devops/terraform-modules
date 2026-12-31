resource "aws_inspector2_delegated_admin_account" "this" {
  count = var.delegated_admin_account_id != null ? 1 : 0

  account_id = var.delegated_admin_account_id
}

resource "aws_inspector2_member_association" "this" {
  for_each = var.members

  account_id = each.key

  lifecycle {
    precondition {
      condition     = each.key != data.aws_caller_identity.current.account_id
      error_message = "members must not contain this account (${data.aws_caller_identity.current.account_id}): the administrator is not its own member."
    }
  }

  depends_on = [aws_inspector2_enabler.this]
}

resource "aws_inspector2_enabler" "member" {
  for_each = { for account, types in var.members : account => types if length(types) > 0 }

  account_ids    = [aws_inspector2_member_association.this[each.key].account_id]
  resource_types = each.value
}

resource "aws_inspector2_organization_configuration" "this" {
  count = var.new_account_scan_types != null ? 1 : 0

  auto_enable {
    ec2             = contains(var.new_account_scan_types, "EC2")
    ecr             = contains(var.new_account_scan_types, "ECR")
    lambda          = contains(var.new_account_scan_types, "LAMBDA")
    lambda_code     = contains(var.new_account_scan_types, "LAMBDA_CODE")
    code_repository = contains(var.new_account_scan_types, "CODE_REPOSITORY")
  }

  depends_on = [aws_inspector2_enabler.this]
}
