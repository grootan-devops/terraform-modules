variables {
  application = "shop"
  environment = "dev"
  name        = "backup"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = alltrue(values(aws_backup_region_settings.this.resource_type_opt_in_preference)) && length(output.services) == 18 && contains(output.services, "EKS")
    error_message = "Every service may be backed up."
  }

  assert {
    condition     = aws_backup_region_settings.this.resource_type_management_preference["DynamoDB"] && aws_backup_region_settings.this.resource_type_management_preference["EFS"]
    error_message = "DynamoDB and EFS backups need full management for your key and cold storage."
  }

  assert {
    condition     = length(aws_backup_region_settings.this.resource_type_management_preference) == 2
    error_message = "AWS lets you choose only DynamoDB and EFS."
  }

  assert {
    condition     = length(aws_backup_global_settings.this) == 0 && output.id == "111122223333"
    error_message = "The settings of the organization are left alone."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    services        = { VirtualMachine = false, "New Service" = true }
    full_management = { EFS = false }
    organization    = { cross_account_backup = true }
  }

  assert {
    condition     = !contains(output.services, "VirtualMachine") && contains(output.services, "New Service") && contains(output.services, "RDS")
    error_message = "Your values change only what you name."
  }

  assert {
    condition     = !aws_backup_region_settings.this.resource_type_management_preference["EFS"]
    error_message = "EFS can be turned off."
  }

  assert {
    condition     = aws_backup_global_settings.this[0].global_settings == tomap({ isCrossAccountBackupEnabled = "true", isDelegatedAdministratorEnabled = "false", isMpaEnabled = "false" })
    error_message = "Copies to other accounts are allowed."
  }
}

run "region_without_a_service" {
  command = plan

  variables {
    services        = { DSQL = null, Neptune = null, Timestream = true }
    full_management = { DynamoDB = null }
  }

  assert {
    condition     = length(aws_backup_region_settings.this.resource_type_opt_in_preference) == 17 && length(setintersection(keys(aws_backup_region_settings.this.resource_type_opt_in_preference), ["DSQL", "Neptune"])) == 0 && aws_backup_region_settings.this.resource_type_opt_in_preference["Timestream"]
    error_message = "null must leave a service out, because AWS refuses a name that the Region does not have."
  }

  assert {
    condition     = keys(aws_backup_region_settings.this.resource_type_management_preference) == tolist(["EFS"])
    error_message = "null must also leave out a name of full_management."
  }
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(200) : "a"])
  }

  expect_failures = [var.name]
}

run "no_service_fails" {
  command = plan

  variables {
    services = { for name in ["Aurora", "CloudFormation", "DSQL", "DocumentDB", "DynamoDB", "EBS", "EC2", "EFS", "EKS", "FSx", "Neptune", "RDS", "Redshift", "Redshift Serverless", "S3", "SAP HANA on Amazon EC2", "Storage Gateway", "VirtualMachine"] : name => false }
  }

  expect_failures = [aws_backup_region_settings.this]
}

run "services_fails" {
  command = plan

  variables {
    services = { "a-b" = true }
  }

  expect_failures = [var.services]
}

run "full_management_fails" {
  command = plan

  variables {
    full_management = { "a-b" = true }
  }

  expect_failures = [var.full_management]
}
