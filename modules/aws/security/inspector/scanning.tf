resource "aws_inspector2_enabler" "this" {
  count = length(var.scan_types) > 0 ? 1 : 0

  account_ids    = [data.aws_caller_identity.current.account_id]
  resource_types = var.scan_types
}
