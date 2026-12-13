# CloudWatch alarms for the DLQ and the source queue, from samples/aws/monitoring/cloudwatch/alarm.
# Definitions, default thresholds and the enabled set are in locals.tf (local.alarms).

module "alarms" {
  source = "../../monitoring/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = var.name
  alarms        = local.alarms
  alarm_actions = var.alarms.sns_topic_arn != null ? [var.alarms.sns_topic_arn] : []
  tags          = var.tags

  # Alarms reference the queues by name, so they are created after the queues.
  depends_on = [aws_sqs_queue.this, aws_sqs_queue.dlq]
}
