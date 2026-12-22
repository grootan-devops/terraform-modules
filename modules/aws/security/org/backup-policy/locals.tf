locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Backup policy values are strings, including numbers. Optional lifecycle keys are dropped when unset.
  policy_plans = {
    for pname, p in var.plans : pname => {
      regions = { "@@assign" = p.regions }
      rules = {
        for rname, r in p.rules : rname => {
          schedule_expression            = { "@@assign" = r.schedule_expression }
          start_backup_window_minutes    = { "@@assign" = tostring(r.start_window_minutes) }
          complete_backup_window_minutes = { "@@assign" = tostring(r.completion_window_minutes) }
          target_backup_vault_name       = { "@@assign" = r.target_vault_name }
          lifecycle = {
            for k, v in {
              delete_after_days               = { "@@assign" = tostring(r.delete_after_days) }
              move_to_cold_storage_after_days = r.move_to_cold_storage_after_days == null ? null : { "@@assign" = tostring(r.move_to_cold_storage_after_days) }
            } : k => v if v != null
          }
        }
      }
      selections = {
        tags = {
          for sname, s in p.tag_selections : sname => {
            iam_role_arn = { "@@assign" = "arn:aws:iam::$account:role/service-role/${p.backup_role_name}" }
            tag_key      = { "@@assign" = s.tag_key }
            tag_value    = { "@@assign" = s.tag_values }
          }
        }
      }
    }
  }

  policy_content = jsonencode({
    plans = local.policy_plans
  })
}
