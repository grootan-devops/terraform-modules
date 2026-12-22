resource "aws_glue_crawler" "this" {
  for_each = var.crawlers

  name          = local.crawler_names[each.key]
  role          = var.service_role_arn
  database_name = each.value.database_name
  table_prefix  = each.value.table_prefix
  schedule      = each.value.schedule

  security_configuration = aws_glue_security_configuration.this.name

  dynamic "s3_target" {
    for_each = each.value.s3_targets

    content {
      path        = s3_target.value.path
      exclusions  = s3_target.value.exclusions
      sample_size = s3_target.value.sample_size
    }
  }

  schema_change_policy {
    delete_behavior = each.value.delete_behavior
    update_behavior = each.value.update_behavior
  }

  recrawl_policy {
    recrawl_behavior = each.value.recrawl_behavior
  }

  tags = merge(local.tags, { Name = local.crawler_names[each.key] })
}
