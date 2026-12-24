resource "aws_guardduty_detector" "this" {
  count = var.create_detector ? 1 : 0

  enable                       = var.enabled
  finding_publishing_frequency = { "15" = "FIFTEEN_MINUTES", "60" = "ONE_HOUR", "360" = "SIX_HOURS" }[tostring(var.update_minutes)]
  tags                         = local.tags
}

resource "aws_guardduty_detector_feature" "this" {
  for_each = lookup(local.features, "own", {})

  detector_id = local.detector_id
  name        = each.key
  status      = each.value.on ? "ENABLED" : "DISABLED"

  dynamic "additional_configuration" {
    for_each = each.value.extras

    content {
      name   = additional_configuration.key
      status = additional_configuration.value ? "ENABLED" : "DISABLED"
    }
  }
}

resource "aws_guardduty_publishing_destination" "this" {
  count = var.findings_export == null ? 0 : 1

  detector_id     = local.detector_id
  destination_arn = "arn:${local.partition}:s3:::${var.findings_export.bucket_name}${var.findings_export.prefix == null ? "" : "/${var.findings_export.prefix}"}"
  kms_key_arn     = var.findings_export.kms_key_arn
  tags            = local.tags
}
