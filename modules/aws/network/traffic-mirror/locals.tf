locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Rules flattened to one map, keyed filter:direction:rule key. inbound_rules map to ingress,
  # outbound_rules to egress (the provider's traffic_direction values).
  ingress_rules = merge([
    for fkey, filter in var.filters : {
      for rkey, rule in filter.inbound_rules : "${fkey}:ingress:${rkey}" => { filter = fkey, direction = "ingress", rule = rule }
    }
  ]...)

  egress_rules = merge([
    for fkey, filter in var.filters : {
      for rkey, rule in filter.outbound_rules : "${fkey}:egress:${rkey}" => { filter = fkey, direction = "egress", rule = rule }
    }
  ]...)

  rules = merge(local.ingress_rules, local.egress_rules)
}
