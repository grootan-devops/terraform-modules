locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  share_names = { for key in keys(var.shares) : key => "${local.rendered_name}-${key}" }

  # Module tags, then the share's own tags, then the governance tags with the share's Name.
  share_tags = {
    for key, share in var.shares :
    key => merge(var.tags, share.tags, local.governance_tags, { Name = local.share_names[key] })
  }

  # Keyed by "<share key>/<resource ARN>" and "<share key>/<principal>". The ARNs and principals
  # must be known at plan time because they form the for_each keys.
  resource_associations = {
    for pair in flatten([
      for key, share in var.shares : [
        for arn in share.resource_arns : { share_key = key, resource_arn = arn }
      ]
    ]) : "${pair.share_key}/${pair.resource_arn}" => pair
  }

  principal_associations = {
    for pair in flatten([
      for key, share in var.shares : [
        for principal in share.principals : { share_key = key, principal = principal }
      ]
    ]) : "${pair.share_key}/${pair.principal}" => pair
  }
}
