resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.short_name}-eks-${each.key}"
  description    = "Events of ${local.rendered_name}"
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = local.tags

  event_pattern = jsonencode({
    source      = ["aws.eks"]
    detail-type = [for event in sort(each.value.events) : local.event_names[event]]
    resources   = [local.cluster_arn]
  })
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn

  input_transformer {
    input_paths = {
      time = "$.time"
      type = "$.detail-type"
      what = "$.detail.updateType"
    }

    input_template = "\"${local.rendered_name}: <type> (<what>) at <time>. Look at the update history of the cluster in EKS.\""
  }
}
