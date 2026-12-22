# Run from the organization management account.
resource "aws_securityhub_organization_admin_account" "this" {
  count = var.organization.delegated_admin_account_id != null ? 1 : 0

  admin_account_id = var.organization.delegated_admin_account_id

  depends_on = [aws_securityhub_account.this]
}

# The finding aggregator and organization configuration run from the delegated administrator
# account. CENTRAL configuration needs the aggregator to exist first.
resource "aws_securityhub_finding_aggregator" "this" {
  count = var.organization.finding_aggregator != null ? 1 : 0

  linking_mode      = var.organization.finding_aggregator.linking_mode
  specified_regions = length(var.organization.finding_aggregator.specified_regions) > 0 ? var.organization.finding_aggregator.specified_regions : null

  depends_on = [
    aws_securityhub_account.this,
    aws_securityhub_organization_admin_account.this,
  ]
}

resource "aws_securityhub_organization_configuration" "this" {
  count = var.organization.configuration != null ? 1 : 0

  auto_enable           = var.organization.configuration.auto_enable
  auto_enable_standards = var.organization.configuration.auto_enable_standards

  organization_configuration {
    configuration_type = var.organization.configuration.configuration_type
  }

  depends_on = [
    aws_securityhub_account.this,
    aws_securityhub_organization_admin_account.this,
    aws_securityhub_finding_aggregator.this,
  ]
}
