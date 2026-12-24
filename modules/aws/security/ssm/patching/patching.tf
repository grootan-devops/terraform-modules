resource "aws_ssm_patch_baseline" "this" {
  for_each = var.patch_baselines

  name                                 = "${local.rendered_name}-${each.key}"
  description                          = each.value.description
  operating_system                     = each.value.operating_system
  approved_patches                     = each.value.approved_patches
  approved_patches_compliance_level    = each.value.approved_patches_severity
  approved_patches_enable_non_security = each.value.operating_system == "WINDOWS" ? null : each.value.approved_patches_non_security
  rejected_patches                     = each.value.rejected_patches
  rejected_patches_action              = each.value.block_rejected_dependencies ? "BLOCK" : "ALLOW_AS_DEPENDENCY"
  tags                                 = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "approval_rule" {
    for_each = each.value.rules

    content {
      approve_after_days  = approval_rule.value.approve_until == null && !contains(["DEBIAN", "UBUNTU"], each.value.operating_system) ? approval_rule.value.approve_after_days : null
      approve_until_date  = approval_rule.value.approve_until
      compliance_level    = approval_rule.value.severity
      enable_non_security = approval_rule.value.non_security

      dynamic "patch_filter" {
        for_each = approval_rule.value.filters

        content {
          key    = patch_filter.key
          values = patch_filter.value
        }
      }
    }
  }
}

resource "aws_ssm_default_patch_baseline" "this" {
  for_each = { for key, baseline in var.patch_baselines : baseline.operating_system => key if baseline.default }

  operating_system = each.key
  baseline_id      = aws_ssm_patch_baseline.this[each.value].id
}

resource "aws_ssm_association" "this" {
  for_each = local.associations

  association_name            = "${local.rendered_name}-patch-${each.key}"
  name                        = each.value.document
  document_version            = "$DEFAULT"
  schedule_expression         = each.value.schedule
  apply_only_at_cron_interval = each.key == "install"
  calendar_names              = each.key == "install" ? var.patching.calendars : null
  compliance_severity         = var.patching.severity
  sync_compliance             = "AUTO"
  max_concurrency             = each.key == "install" ? var.patching.max_concurrency : "100%"
  max_errors                  = each.key == "install" ? var.patching.max_errors : "100%"
  parameters                  = each.value.parameters
  tags                        = merge(local.tags, { Name = "${local.rendered_name}-patch-${each.key}" })

  dynamic "targets" {
    for_each = local.targets

    content {
      key    = targets.value.key
      values = targets.value.values
    }
  }

  dynamic "output_location" {
    for_each = local.output[*]

    content {
      s3_bucket_name = output_location.value.bucket_name
      s3_key_prefix  = output_location.value.prefix
      s3_region      = output_location.value.region
    }
  }

  depends_on = [aws_ssm_default_patch_baseline.this]
}
