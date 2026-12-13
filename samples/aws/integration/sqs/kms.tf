# Customer managed KMS key, from samples/aws/security/kms.
# Created when kms.create is true and kms.key_id is not set; an existing key is read through data.tf.

module "kms" {
  source = "../../security/kms"
  count  = var.kms.create && var.kms.key_id == null ? 1 : 0

  application             = var.application
  environment             = var.environment
  name                    = var.name
  description             = "SQS encryption key for ${local.queue_name}"
  deletion_window_in_days = var.kms.deletion_window_in_days
  administrator_arns      = var.kms.administrator_arns
  grants                  = local.kms_grants
  tags                    = var.tags
}
