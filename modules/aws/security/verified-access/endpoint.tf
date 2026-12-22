resource "aws_verifiedaccess_endpoint" "this" {
  for_each = var.endpoints

  verifiedaccess_group_id = try(aws_verifiedaccess_group.this[each.value.group].id, null)
  endpoint_type           = each.value.type
  attachment_type         = "vpc"
  application_domain      = each.value.application_domain
  domain_certificate_arn  = each.value.domain_certificate_arn
  endpoint_domain_prefix  = each.value.endpoint_domain_prefix
  description             = coalesce(each.value.description, "${local.rendered_name}-${each.key}")
  security_group_ids      = each.value.security_group_ids

  dynamic "load_balancer_options" {
    for_each = each.value.type == "load-balancer" ? [each.value] : []

    content {
      load_balancer_arn = load_balancer_options.value.load_balancer_arn
      port              = load_balancer_options.value.port
      protocol          = load_balancer_options.value.protocol
      subnet_ids        = load_balancer_options.value.subnet_ids
    }
  }

  dynamic "network_interface_options" {
    for_each = each.value.type == "network-interface" ? [each.value] : []

    content {
      network_interface_id = network_interface_options.value.network_interface_id
      port                 = network_interface_options.value.port
      protocol             = network_interface_options.value.protocol
    }
  }

  sse_specification {
    customer_managed_key_enabled = local.sse.customer_managed_key_enabled
    kms_key_arn                  = local.sse.kms_key_arn
  }

  tags = merge(local.tags, each.value.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    precondition {
      condition     = contains(keys(var.groups), each.value.group)
      error_message = "Endpoint ${each.key} names group \"${each.value.group}\", which is not a key of groups. Keys: ${join(", ", keys(var.groups))}."
    }
  }
}
