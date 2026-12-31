locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  profile_id = var.existing_profile == null ? one(aws_route53profiles_profile.this[*].id) : var.existing_profile.id

  resources = merge(
    { for label, arn in var.private_zones : "zone/${label}" => arn },
    { for label, arn in var.resolver_rules : "rule/${label}" => arn },
    { for label, arn in var.vpc_endpoints : "endpoint/${label}" => arn },
    { for label, arn in var.query_log_configs : "logs/${label}" => arn },
  )

  long_names = {
    for key in concat(keys(local.resources), [for label in keys(var.firewall_rule_groups) : "firewall/${label}"], [for label in keys(var.vpcs) : "vpc/${label}"]) :
    key => "${local.rendered_name}-${replace(key, "/[^A-Za-z0-9_-]/", "-")}"
  }

  names = { for key, name in local.long_names : key => length(name) <= 64 ? name : "${substr(name, 0, 58)}-${substr(md5("${local.rendered_name}/${key}"), 0, 5)}" }
}
