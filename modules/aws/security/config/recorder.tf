resource "aws_config_configuration_recorder" "this" {
  count = var.create_recorder ? 1 : 0

  name     = local.rendered_name
  role_arn = var.role != null ? var.role.arn : module.role[0].arn

  recording_group {
    all_supported                 = var.recording.record == "all"
    include_global_resource_types = var.recording.record == "all" ? var.recording.global_resources : null
    resource_types                = var.recording.record == "only" ? var.recording.resource_types : null

    dynamic "exclusion_by_resource_types" {
      for_each = var.recording.record == "all_except" ? [var.recording.resource_types] : []

      content {
        resource_types = exclusion_by_resource_types.value
      }
    }

    recording_strategy {
      use_only = { all = "ALL_SUPPORTED_RESOURCE_TYPES", only = "INCLUSION_BY_RESOURCE_TYPES", all_except = "EXCLUSION_BY_RESOURCE_TYPES" }[var.recording.record]
    }
  }

  recording_mode {
    recording_frequency = var.recording.every == "day" ? "DAILY" : "CONTINUOUS"

    dynamic "recording_mode_override" {
      for_each = [for types in [setunion(var.recording.day_types, var.recording.change_types)] : types if length(types) > 0]

      content {
        description         = "Exceptions of ${local.rendered_name}"
        resource_types      = recording_mode_override.value
        recording_frequency = var.recording.every == "day" ? "CONTINUOUS" : "DAILY"
      }
    }
  }
}

resource "aws_config_delivery_channel" "this" {
  count = var.create_recorder ? 1 : 0

  name           = local.rendered_name
  s3_bucket_name = var.bucket_name
  s3_key_prefix  = var.bucket_prefix
  s3_kms_key_arn = var.kms_key_arn
  sns_topic_arn  = var.changes_topic_arn

  snapshot_delivery_properties {
    delivery_frequency = local.frequencies[tostring(var.recording.snapshot_every_hours)]
  }

  depends_on = [aws_config_configuration_recorder.this, module.role]
}

resource "aws_config_configuration_recorder_status" "this" {
  count = var.create_recorder ? 1 : 0

  name       = aws_config_configuration_recorder.this[0].name
  is_enabled = true

  depends_on = [aws_config_delivery_channel.this]
}

resource "aws_config_retention_configuration" "this" {
  count = var.retention_days == null ? 0 : 1

  retention_period_in_days = var.retention_days

  depends_on = [aws_config_configuration_recorder.this]
}
