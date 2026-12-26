resource "aws_vpclattice_service" "this" {
  for_each = var.services

  name                 = "${local.rendered_name}-${each.key}"
  auth_type            = each.value.auth_type
  custom_domain_name   = try(each.value.custom_domain.name, null)
  certificate_arn      = try(each.value.custom_domain.certificate_arn, null)
  idle_timeout_seconds = each.value.idle_timeout_seconds
  tags                 = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_vpclattice_auth_policy" "service" {
  for_each = var.services

  resource_identifier = aws_vpclattice_service.this[each.key].arn
  policy              = local.service_policies_json[each.key]

  lifecycle {
    precondition {
      condition     = length(local.service_policies_json[each.key]) <= 10240
      error_message = "The auth policy of the service ${each.key} has ${length(local.service_policies_json[each.key])} characters. AWS allows 10 KB. Use access.organization_ids or access.account_ids instead of many roles."
    }
  }
}

resource "aws_route53_record" "service" {
  for_each = local.dns_records

  zone_id = each.value.zone_id
  name    = each.value.name
  type    = each.value.type

  alias {
    name                   = one(aws_vpclattice_service.this[each.value.service].dns_entry[*].domain_name)
    zone_id                = one(aws_vpclattice_service.this[each.value.service].dns_entry[*].hosted_zone_id)
    evaluate_target_health = true
  }
}
