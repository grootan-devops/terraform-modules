module "query" {
  source = "../athena"
  count  = var.query.create ? 1 : 0

  application   = var.application
  environment   = var.environment
  name          = var.name
  tags          = var.tags
  encryption    = local.query_encryption
  kms_key_arn   = local.query_encryption == "customer_key" ? var.kms_key_arn : null
  max_scan_gb   = var.query.max_scan_gb
  force_destroy = var.query.force_destroy
  results       = var.query.results
  saved_queries = var.query.saved_queries
  access        = var.query.access
  alarms        = { create = var.alarms.create, sns_topic_arn = var.alarms.sns_topic_arn }
}
