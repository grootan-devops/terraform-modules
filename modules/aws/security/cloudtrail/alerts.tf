resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-trail-${each.key}"
  description    = "Events of the account to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-trail-${each.key}" })

  event_pattern = one([
    for patterns in [[for event in sort(each.value.events) : local.alert_patterns[event]]] : jsonencode(merge(concat(
      [for pattern in patterns : pattern if length(patterns) == 1],
      [for list in [patterns] : { "$or" = list } if length(list) != 1]
    )...))
  ])
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn
}

locals {
  # AWS records a sign-in as root in one of these three Regions, and every call of IAM in the first one. EventBridge sees only its own Region.
  alert_regions  = var.alert_regions != null ? var.alert_regions : data.aws_partition.current.partition == "aws" ? ["us-east-1", "us-east-2", "us-west-2"] : []
  relay_regions  = length(var.alerts) > 0 ? setsubtract(local.alert_regions, [data.aws_region.current.region]) : toset([])
  relay_name     = "${local.rendered_name}-trail-relay"
  relay_patterns = [for event in sort(distinct(flatten([for alert in values(var.alerts) : tolist(alert.events)]))) : local.alert_patterns[event]]
  home_bus_arn   = "arn:${data.aws_partition.current.partition}:events:${data.aws_region.current.region}:${local.account_id}:event-bus/default"
}

module "relay_role" {
  source = "../iam/role"
  count  = length(local.relay_regions) > 0 ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-trail-relay-${terraform_data.region.output}"
  description              = "Lets EventBridge send events of other Regions to the alerts of ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["events.amazonaws.com"]
  trust_conditions         = { "events.amazonaws.com" = { source_arns = ["arn:${data.aws_partition.current.partition}:events:*:${local.account_id}:rule/${local.relay_name}"] } }
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = {
    send = { statements = { SendHome = { actions = ["events:PutEvents"], resources = [local.home_bus_arn] } } }
  }
}

resource "aws_cloudwatch_event_rule" "relay" {
  for_each = local.relay_regions

  region         = each.key
  name           = local.relay_name
  description    = "Sends events of ${each.key} to the alerts in ${data.aws_region.current.region}."
  event_bus_name = "default"
  tags           = merge(local.tags, { Name = local.relay_name })

  event_pattern = one([
    for patterns in [local.relay_patterns] : jsonencode(merge(concat(
      [for pattern in patterns : pattern if length(patterns) == 1],
      [for list in [patterns] : { "$or" = list } if length(list) != 1]
    )...))
  ])
}

resource "aws_cloudwatch_event_target" "relay" {
  for_each = local.relay_regions

  region         = each.key
  rule           = aws_cloudwatch_event_rule.relay[each.key].name
  event_bus_name = "default"
  target_id      = "home"
  arn            = local.home_bus_arn
  role_arn       = module.relay_role[0].arn
}
