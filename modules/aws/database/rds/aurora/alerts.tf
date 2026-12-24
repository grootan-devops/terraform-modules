resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-aurora-${each.key}"
  description    = "Events of the Aurora cluster ${local.cluster_name} to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(local.tags, { Name = "${local.rendered_name}-aurora-${each.key}" })

  event_pattern = jsonencode(merge(
    { for key in ["detail-type"] : key => ["RDS DB Cluster Event", "RDS DB Instance Event"] if var.limitless == null },
    {
      source = ["aws.rds"]
      detail = {
        SourceIdentifier = concat([local.cluster_name], [for label in keys(aws_rds_cluster_instance.this) : local.instance_names[label]])
        EventCategories  = flatten([for event in sort(each.value.events) : local.event_categories[event]])
      }
    },
  ))
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn
}
