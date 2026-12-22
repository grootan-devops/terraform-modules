data "aws_caller_identity" "current" {
  count = var.create_organization ? 0 : 1
}

data "aws_organizations_organization" "existing" {
  count = var.create_organization ? 0 : 1

  lifecycle {
    postcondition {
      condition     = self.master_account_id == data.aws_caller_identity.current[0].account_id
      error_message = "The module works only in the management account ${self.master_account_id}. This is account ${data.aws_caller_identity.current[0].account_id}."
    }
  }
}
