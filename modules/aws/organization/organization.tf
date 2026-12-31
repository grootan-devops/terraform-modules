resource "aws_organizations_organization" "this" {
  count = var.create_organization ? 1 : 0

  feature_set                   = "ALL"
  aws_service_access_principals = local.trusted_services
  enabled_policy_types          = local.policy_types
}

resource "aws_organizations_aws_service_access" "this" {
  for_each = var.create_organization ? toset([]) : local.trusted_services

  service_principal = each.value
}

resource "aws_organizations_delegated_administrator" "this" {
  for_each = local.delegations

  account_id        = contains(keys(var.accounts), each.value.account) ? aws_organizations_account.this[each.value.account].id : each.value.account
  service_principal = each.value.service

  depends_on = [aws_organizations_organization.this, aws_organizations_aws_service_access.this]
}

resource "aws_organizations_resource_policy" "this" {
  count = var.resource_policy_json != null ? 1 : 0

  content = var.resource_policy_json
  tags    = merge(local.tags, { Name = local.rendered_name })

  depends_on = [aws_organizations_organization.this]
}

resource "aws_organizations_tag" "root" {
  for_each = var.root_tags

  resource_id = local.root_id
  key         = each.key
  value       = each.value
}

resource "aws_iam_organizations_features" "this" {
  count = length(var.root_access_features) > 0 ? 1 : 0

  enabled_features = var.root_access_features

  depends_on = [aws_organizations_organization.this, aws_organizations_aws_service_access.this]
}
