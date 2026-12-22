resource "aws_cloudtrail" "this" {
  name                          = local.rendered_name
  s3_bucket_name                = var.s3_bucket_name
  s3_key_prefix                 = var.s3_key_prefix
  kms_key_id                    = data.aws_kms_key.this.arn
  is_multi_region_trail         = var.multi_region
  include_global_service_events = var.include_global_service_events
  enable_log_file_validation    = var.enable_log_file_validation
  tags                          = local.tags

  event_selector {
    read_write_type           = var.read_write_type
    include_management_events = true

    dynamic "data_resource" {
      for_each = local.data_resources

      content {
        type   = data_resource.value.type
        values = data_resource.value.values
      }
    }
  }
}
