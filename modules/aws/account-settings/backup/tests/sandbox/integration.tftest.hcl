provider "aws" {}

variables {
  application = "backup-settings-sbx"
  environment = "dev"
  name        = "test"
}

run "region_settings" {
  assert {
    condition     = can(regex("^[0-9]{12}$", output.id)) && contains(output.services, "RDS")
    error_message = "AWS must accept the names of all services in this Region."
  }
}

run "nothing_changes_again" {
  command = plan

  assert {
    condition     = length(output.services) == 17
    error_message = "A second plan must keep the same services."
  }
}
