resource "aws_evidently_project" "this" {
  name        = local.rendered_name
  description = var.description
  tags        = local.tags

  dynamic "data_delivery" {
    for_each = var.data_delivery == null ? [] : [var.data_delivery]
    content {
      dynamic "cloudwatch_logs" {
        for_each = data_delivery.value.cloudwatch_logs_log_group == null ? [] : [data_delivery.value.cloudwatch_logs_log_group]
        content {
          log_group = cloudwatch_logs.value
        }
      }

      dynamic "s3_destination" {
        for_each = data_delivery.value.s3_bucket == null ? [] : [data_delivery.value]
        content {
          bucket = s3_destination.value.s3_bucket
          prefix = s3_destination.value.s3_prefix
        }
      }
    }
  }
}
