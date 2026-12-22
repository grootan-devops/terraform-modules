resource "aws_verifiedaccess_instance_logging_configuration" "this" {
  verifiedaccess_instance_id = aws_verifiedaccess_instance.this.id

  access_logs {
    include_trust_context = var.logging.include_trust_context

    cloudwatch_logs {
      enabled   = var.logging.cloudwatch_log_group_name != null
      log_group = var.logging.cloudwatch_log_group_name
    }

    kinesis_data_firehose {
      enabled         = var.logging.firehose_delivery_stream_name != null
      delivery_stream = var.logging.firehose_delivery_stream_name
    }
  }
}
