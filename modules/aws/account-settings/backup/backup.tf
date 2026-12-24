resource "aws_backup_region_settings" "this" {
  resource_type_opt_in_preference     = local.services
  resource_type_management_preference = local.full_management

  lifecycle {
    precondition {
      condition     = anytrue(values(local.services))
      error_message = "${local.rendered_name}: services turns every service off, so no plan of this Region would make a backup. Leave at least one on."
    }
  }
}

resource "aws_backup_global_settings" "this" {
  count = var.organization == null ? 0 : 1

  global_settings = {
    isCrossAccountBackupEnabled     = tostring(var.organization.cross_account_backup)
    isDelegatedAdministratorEnabled = tostring(var.organization.delegated_administrator)
    isMpaEnabled                    = tostring(var.organization.multi_party_approval)
  }
}
