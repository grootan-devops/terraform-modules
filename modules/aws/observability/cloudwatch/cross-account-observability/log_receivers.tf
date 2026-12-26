resource "aws_cloudwatch_log_destination" "this" {
  for_each = var.log_receivers

  name       = "${local.rendered_name}-${each.key}"
  target_arn = each.value.target_arn
  role_arn   = local.receiver_role_arn
  tags       = merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    precondition {
      condition     = split(":", each.value.target_arn)[3] == data.aws_region.current.region && split(":", each.value.target_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "log_receivers[\"${each.key}\"].target_arn must be a stream of this account ${data.aws_caller_identity.current.account_id} in ${data.aws_region.current.region}. Got ${each.value.target_arn}."
    }
  }
}

resource "aws_cloudwatch_log_destination_policy" "this" {
  for_each = var.log_receivers

  destination_name = aws_cloudwatch_log_destination.this[each.key].name
  access_policy    = local.receiver_policies[each.key]
  force_update     = length(each.value.organization_ids) > 0
}

resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "receiver_role" {
  source = "../../../security/iam/role"
  count  = local.makes_receiver_role ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-log-receivers-${terraform_data.region.output}"
  description              = "Lets CloudWatch Logs write logs of other accounts into the streams of this account."
  tags                     = var.tags
  trusted_services         = keys(local.receiver_trust)
  trust_conditions         = local.receiver_trust
  inline_policies          = { write = { statements = local.receiver_statements } }
  managed_policy_arns      = var.receiver_role.managed_policy_arns
  permissions_boundary_arn = var.receiver_role.permissions_boundary_arn
}
