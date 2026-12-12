# Resources are split by family:
#   data.tf          data sources
#   kms.tf           KMS key and alias (kms.mode = "create")
#   sqs.tf           source queue, DLQ, redrive policy and redrive allow policy
#   queue_policy.tf  producer resource policies
#   iam.tf           consumer IAM policies and attachments
#   alarms.tf        CloudWatch alarms

###############################################################################
# Reusable modules (samples/aws/security/kms, samples/aws/monitoring/cloudwatch-alarm)
###############################################################################

module "kms" {
  source = "../../security/kms"
  count  = local.create_kms ? 1 : 0

  application             = var.application
  environment             = var.environment
  name                    = var.name
  description             = "SQS encryption key for ${local.rendered_name}"
  deletion_window_in_days = local.kms_deletion_window_in_days
  administrator_arns      = var.kms.administrator_arns
  grants                  = local.kms_grants
  tags                    = var.tags
}

module "alarms" {
  source = "../../monitoring/cloudwatch-alarm"

  application   = var.application
  environment   = var.environment
  name          = var.name
  alarms        = var.create ? local.alarm_module_inputs : {}
  alarm_actions = local.alarm_actions
  tags          = var.tags

  # Alarms reference the queues by name, so they are created after the queues.
  depends_on = [aws_sqs_queue.this, aws_sqs_queue.dlq]
}
