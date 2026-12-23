resource "aws_resiliencehubv2_policy" "this" {
  for_each = var.policies

  name            = "${local.rendered_name}-${each.key}"
  description     = each.value.description
  kms_key_id      = local.kms_key_arn
  sharing_enabled = each.value.share_with_organization
  tags            = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "availability_slo" {
    for_each = each.value.availability_target == null ? [] : [each.value.availability_target]

    content {
      target = availability_slo.value
    }
  }

  dynamic "data_recovery" {
    for_each = each.value.minutes_between_backups == null ? [] : [each.value.minutes_between_backups]

    content {
      time_between_backups_in_minutes = data_recovery.value
    }
  }

  dynamic "multi_az" {
    for_each = each.value.multi_az == null ? [] : [each.value.multi_az]

    content {
      disaster_recovery_approach = multi_az.value.approach
      rpo_in_minutes             = multi_az.value.rpo_minutes
      rto_in_minutes             = multi_az.value.rto_minutes
    }
  }

  dynamic "multi_region" {
    for_each = each.value.multi_region == null ? [] : [each.value.multi_region]

    content {
      disaster_recovery_approach = multi_region.value.approach
      rpo_in_minutes             = multi_region.value.rpo_minutes
      rto_in_minutes             = multi_region.value.rto_minutes
    }
  }
}
