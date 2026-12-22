resource "aws_macie2_classification_job" "this" {
  for_each = var.classification_jobs

  name                = "${local.rendered_name}-${each.key}"
  description         = each.value.description
  job_type            = each.value.job_type
  sampling_percentage = each.value.sampling_percentage
  tags                = local.tags

  s3_job_definition {
    bucket_definitions {
      account_id = each.value.account_id
      buckets    = each.value.bucket_names
    }
  }

  dynamic "schedule_frequency" {
    for_each = each.value.schedule == null ? [] : [each.value.schedule]

    content {
      daily_schedule   = schedule_frequency.value.frequency == "DAILY" ? true : null
      weekly_schedule  = schedule_frequency.value.frequency == "WEEKLY" ? schedule_frequency.value.weekly_day : null
      monthly_schedule = schedule_frequency.value.frequency == "MONTHLY" ? schedule_frequency.value.monthly_day : null
    }
  }

  # Classification starts only after the account is enabled.
  depends_on = [aws_macie2_account.this]
}
