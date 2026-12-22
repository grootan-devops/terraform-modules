resource "aws_organizations_account" "this" {
  name              = local.rendered_name
  email             = var.email
  parent_id         = var.parent_id
  role_name         = var.role_name
  close_on_deletion = var.close_on_deletion
  tags              = local.tags

  # Billing and payment settings (iam_user_access_to_billing and the payment method) are not
  # managed here. Set them in the management account, outside this module.

  lifecycle {
    precondition {
      condition     = data.aws_organizations_organization.this.master_account_id == data.aws_caller_identity.current.account_id
      error_message = "Accounts are created only through AWS Organizations from the management account (${data.aws_organizations_organization.this.master_account_id}). The current caller is in account ${data.aws_caller_identity.current.account_id}."
    }

    precondition {
      condition     = local.email_normalised != local.management_email
      error_message = "email ${var.email} is the management account's root email. Use a new, unused address for the member account."
    }

    precondition {
      condition     = !contains(local.reserved_normalised, local.email_normalised)
      error_message = "email ${var.email} is listed in reserved_emails, so another account already uses it. Use a new, unused address."
    }
  }
}
