# Destroying this resource disables Security Hub V2 in the account and Region.
resource "aws_securityhub_account_v2" "this" {
  count = var.account.create ? 1 : 0

  tags = local.tags
}
