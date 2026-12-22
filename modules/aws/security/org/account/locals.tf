locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Email comparison is case-insensitive: AWS treats root emails that differ only in case as the same.
  email_normalised    = lower(var.email)
  reserved_normalised = [for email in var.reserved_emails : lower(email)]
  management_email    = lower(data.aws_organizations_organization.this.master_account_email)
}
