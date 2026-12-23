locals {
  account_alias = coalesce(var.account_alias.name, "${var.application}-${var.environment}-${var.name}")
}
