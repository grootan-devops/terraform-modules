module "alarms" {
  source = "../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = "${var.name}-redshift"
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarms
}

resource "aws_redshift_event_subscription" "alert" {
  for_each = var.alerts

  name             = "${local.rendered_name}-redshift-${each.key}"
  sns_topic_arn    = each.value.sns_topic_arn
  source_type      = "cluster"
  source_ids       = [aws_redshift_cluster.this[0].cluster_identifier]
  event_categories = each.value.events
  severity         = each.value.severity
  enabled          = each.value.enabled
  tags             = merge(local.tags, { Name = "${local.rendered_name}-redshift-${each.key}" })
}
