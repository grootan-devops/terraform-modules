locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    ManagedBy   = "Terraform"
  }

  tags = {
    for key in setunion(keys(var.oidc_providers), keys(var.saml_providers)) : key => merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-${key}" })
  }

  saml_full_names = { for key in keys(var.saml_providers) : key => "${local.rendered_name}-${key}" }
  saml_names      = { for key, full in local.saml_full_names : key => length(full) > 128 ? "${substr(full, 0, 122)}-${substr(md5(full), 0, 5)}" : full }
}
