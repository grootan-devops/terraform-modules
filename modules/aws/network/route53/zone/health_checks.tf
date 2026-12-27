resource "aws_route53_health_check" "this" {
  for_each = { for key, check in var.health_checks : key => check if check.calculated == null && !contains(keys(local.private_checks), key) }

  type                            = each.value.endpoint != null ? "${each.value.endpoint.protocol}${each.value.endpoint.search_string == null ? "" : "_STR_MATCH"}" : each.value.alarm != null ? "CLOUDWATCH_METRIC" : "RECOVERY_CONTROL"
  fqdn                            = try(each.value.endpoint.domain_name, null)
  ip_address                      = try(each.value.endpoint.ip_address, null)
  port                            = each.value.endpoint == null ? null : coalesce(each.value.endpoint.port, each.value.endpoint.protocol == "HTTP" ? 80 : 443)
  resource_path                   = try(each.value.endpoint.protocol != "TCP", false) ? each.value.endpoint.path : null
  search_string                   = try(each.value.endpoint.search_string, null)
  enable_sni                      = each.value.endpoint == null ? null : each.value.endpoint.protocol == "HTTPS" && each.value.endpoint.domain_name != null
  request_interval                = try(each.value.endpoint.interval_seconds, null)
  failure_threshold               = try(each.value.endpoint.failure_threshold, null)
  measure_latency                 = try(each.value.endpoint.measure_latency, null)
  regions                         = try(each.value.endpoint.regions, null)
  cloudwatch_alarm_name           = try(each.value.alarm.name, null)
  cloudwatch_alarm_region         = try(each.value.alarm.region, null)
  insufficient_data_health_status = try(each.value.alarm.when_no_data, null)
  triggers                        = try(each.value.alarm.triggers, null)
  routing_control_arn             = try(each.value.routing_control.arn, null)
  invert_healthcheck              = each.value.inverted
  disabled                        = each.value.disabled
  tags                            = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_route53_health_check" "calculated" {
  for_each = { for key, check in var.health_checks : key => check if check.calculated != null }

  type                   = "CALCULATED"
  child_healthchecks     = concat([for child in each.value.calculated.health_checks : aws_route53_health_check.this[child].id], tolist(each.value.calculated.health_check_ids))
  child_health_threshold = each.value.calculated.healthy_threshold
  invert_healthcheck     = each.value.inverted
  disabled               = each.value.disabled
  tags                   = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
