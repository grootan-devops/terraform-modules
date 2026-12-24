resource "aws_cloudwatch_event_api_destination" "this" {
  for_each = var.api_destinations

  name                             = "${local.rendered_name}-${each.key}"
  description                      = coalesce(each.value.description, "HTTPS address ${each.key} of ${local.rendered_name}.")
  connection_arn                   = each.value.connection_arn
  invocation_endpoint              = each.value.url
  http_method                      = each.value.method
  invocation_rate_limit_per_second = each.value.calls_per_second

  lifecycle {
    precondition {
      condition     = split(":", each.value.connection_arn)[3] == data.aws_region.current.region && split(":", each.value.connection_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "api_destinations[\"${each.key}\"].connection_arn must be in account ${data.aws_caller_identity.current.account_id} and Region ${data.aws_region.current.region}. Got ${each.value.connection_arn}."
    }
  }
}
