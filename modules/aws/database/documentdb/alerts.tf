resource "aws_docdb_event_subscription" "alert" {
  for_each = local.alerts

  name             = "${local.rendered_name}-documentdb-${each.key}"
  sns_topic_arn    = each.value.sns_topic_arn
  source_type      = each.value.source_type
  source_ids       = each.value.source_type == "db-cluster" ? [aws_docdb_cluster.this.cluster_identifier] : [for instance in aws_docdb_cluster_instance.this : instance.identifier]
  event_categories = each.value.events
  enabled          = each.value.enabled
  tags             = merge(local.tags, { Name = "${local.rendered_name}-documentdb-${each.key}" })
}
