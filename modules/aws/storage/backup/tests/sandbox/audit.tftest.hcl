provider "aws" {}

variables {
  application = "backup-sbx"
  environment = "dev"
  name        = "audit"
  encryption  = "aws_key"
}

run "checks_for_one_tag" {
  variables {
    audit = { locked = true, only_tags = { Backup = "backup-sbx-nothing" } }
  }

  assert {
    condition     = aws_backup_framework.this[0].deployment_status == "COMPLETED"
    error_message = "AWS must make the checks for the resources with one tag."
  }
}

run "checks_for_some_types" {
  variables {
    audit = { locked = true, only_types = ["EFS", "RDS"] }
  }

  assert {
    condition     = aws_backup_framework.this[0].deployment_status == "COMPLETED"
    error_message = "AWS must change the checks to some types."
  }
}
