locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  oidc_set = var.oidc.create ? toset(["this"]) : toset([])
  saml_set = var.saml.create ? toset(["this"]) : toset([])
}
