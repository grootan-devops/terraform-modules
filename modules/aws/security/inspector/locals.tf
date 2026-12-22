locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  # Inspector filter names are account-wide in the Region, so each one carries the rendered name.
  filter_names = { for key, filter in var.filters : key => "${local.rendered_name}-${key}" }

  # Caller tags (module-wide, then per filter) merge first; governance tags and the filter's own
  # Name merge last, so a caller cannot overwrite a mandatory tag.
  filter_tags = {
    for key, filter in var.filters : key => merge(
      var.tags,
      filter.tags,
      local.governance_tags,
      { Name = local.filter_names[key] },
    )
  }
}
