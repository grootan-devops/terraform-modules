provider "aws" {}

variables {
  application = "backup-settings-sbx"
  environment = "dev"
  name        = "test"
  services    = { Timestream = true }
}

run "region_settings" {
  assert {
    condition     = can(regex("^[0-9]{12}$", output.id)) && contains(output.services, "RDS")
    error_message = "AWS must accept the names of all services in this Region."
  }

  assert {
    condition     = aws_backup_region_settings.this.resource_type_opt_in_preference == tomap(local.services) && aws_backup_region_settings.this.resource_type_management_preference == tomap(local.full_management)
    error_message = "AWS must know the same names as the module, or every plan shows a change. AWS has ${jsonencode(aws_backup_region_settings.this.resource_type_opt_in_preference)} and ${jsonencode(aws_backup_region_settings.this.resource_type_management_preference)}."
  }
}

run "nothing_changes_again" {
  command = plan

  assert {
    condition     = output.services == run.region_settings.services
    error_message = "A second plan must keep the same services."
  }
}
