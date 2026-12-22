mock_provider "aws" {
  mock_resource "aws_licensemanager_license_configuration" {
    defaults = {
      arn              = "arn:aws:license-manager:eu-west-1:111122223333:license-configuration:lic-0123456789abcdef0123456789abcdef"
      owner_account_id = "111122223333"
    }
  }
}

variables {
  application = "payments"
  environment = "dev"
  name        = "licenses"
}

# B1: defaults plan nothing.
run "defaults" {
  command = plan

  assert {
    condition     = length(aws_licensemanager_license_configuration.this) == 0 && length(aws_licensemanager_association.this) == 0
    error_message = "Defaults must not create configurations or associations."
  }

  assert {
    condition     = output.name == "payments-dev-licenses" && output.license_configuration_arns == {} && output.association_resource_arns == {}
    error_message = "name renders application-environment-name; maps are empty by default."
  }
}

# B1: one configuration carries the four mandatory tags.
run "mandatory_tags" {
  command = plan

  variables {
    configurations = {
      windows-server = { license_counting_type = "Socket" }
    }
  }

  assert {
    condition = aws_licensemanager_license_configuration.this["windows-server"].tags == tomap({
      Application = "payments"
      Environment = "dev"
      Name        = "payments-dev-licenses-windows-server"
      ManagedBy   = "Terraform"
    })
    error_message = "A configuration carries exactly the four mandatory tags by default."
  }

  assert {
    condition     = aws_licensemanager_license_configuration.this["windows-server"].license_count_hard_limit == false && aws_licensemanager_license_configuration.this["windows-server"].license_rules == null && aws_licensemanager_license_configuration.this["windows-server"].license_count == null
    error_message = "Defaults: no hard limit, no rules, no count."
  }
}

run "socket_count" {
  command = plan

  variables {
    configurations = {
      windows-server = {
        description           = "Windows Server Datacenter"
        license_counting_type = "Socket"
        license_count         = 4
      }
    }
  }

  assert {
    condition     = aws_licensemanager_license_configuration.this["windows-server"].name == "windows-server" && aws_licensemanager_license_configuration.this["windows-server"].license_counting_type == "Socket"
    error_message = "The configuration name is the key and the counting type is passed through."
  }

  assert {
    condition     = aws_licensemanager_license_configuration.this["windows-server"].license_count == 4 && aws_licensemanager_license_configuration.this["windows-server"].license_count_hard_limit == false
    error_message = "license_count is 4 with no hard limit."
  }
}

run "vcpu_hard_limit" {
  command = plan

  variables {
    configurations = {
      sql-enterprise = {
        license_counting_type    = "vCPU"
        license_count            = 64
        license_count_hard_limit = true
        license_rules            = ["#minimumVcpus=4", "#allowedTenancy=EC2-Default,EC2-DedicatedHost"]
      }
    }
  }

  assert {
    condition     = aws_licensemanager_license_configuration.this["sql-enterprise"].license_count_hard_limit == true && aws_licensemanager_license_configuration.this["sql-enterprise"].license_count == 64
    error_message = "The hard limit is set with its count."
  }

  assert {
    condition     = aws_licensemanager_license_configuration.this["sql-enterprise"].license_rules == tolist(["#minimumVcpus=4", "#allowedTenancy=EC2-Default,EC2-DedicatedHost"])
    error_message = "license_rules are passed through in order."
  }
}

run "associated_ami" {
  command = apply

  variables {
    configurations = {
      windows-server = { license_counting_type = "Instance", license_count = 10 }
    }
    associations = {
      golden-ami = {
        license_configuration_key = "windows-server"
        resource_arn              = "arn:aws:ec2:eu-west-1::image/ami-0123456789abcdef0"
      }
    }
  }

  assert {
    condition     = aws_licensemanager_association.this["golden-ami"].license_configuration_arn == aws_licensemanager_license_configuration.this["windows-server"].arn
    error_message = "The association uses the ARN of the configuration named by its key."
  }

  assert {
    condition     = output.association_resource_arns == { golden-ami = "arn:aws:ec2:eu-west-1::image/ami-0123456789abcdef0" }
    error_message = "association_resource_arns is keyed by association key."
  }

  assert {
    condition     = keys(output.license_configuration_arns) == ["windows-server"] && keys(output.license_configuration_owner_account_ids) == ["windows-server"]
    error_message = "Configuration maps are keyed by configuration name."
  }
}

# B2: caller tags are kept.
run "caller_tags" {
  command = plan

  variables {
    tags = { CostCentre = "cc-42" }
    configurations = {
      windows-server = { license_counting_type = "Socket", tags = { Vendor = "microsoft" } }
    }
  }

  assert {
    condition     = aws_licensemanager_license_configuration.this["windows-server"].tags["CostCentre"] == "cc-42" && aws_licensemanager_license_configuration.this["windows-server"].tags["Vendor"] == "microsoft"
    error_message = "Caller and configuration tags are kept."
  }
}

# B3: caller Name and ManagedBy lose.
run "tag_precedence" {
  command = plan

  variables {
    tags = { Name = "caller", ManagedBy = "caller" }
    configurations = {
      windows-server = { license_counting_type = "Socket", tags = { Name = "configuration", ManagedBy = "configuration", Environment = "other" } }
    }
  }

  assert {
    condition     = aws_licensemanager_license_configuration.this["windows-server"].tags["Name"] == "payments-dev-licenses-windows-server" && aws_licensemanager_license_configuration.this["windows-server"].tags["ManagedBy"] == "Terraform" && aws_licensemanager_license_configuration.this["windows-server"].tags["Environment"] == "dev"
    error_message = "Mandatory tags win over caller and configuration tags."
  }
}

# B4: environment is a label.
run "environment_label_qa" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "environment_label_dev" {
  command = plan

  variables {
    environment    = "dev"
    configurations = { windows-server = { license_counting_type = "Socket", license_count = 4 } }
  }

  assert {
    condition     = aws_licensemanager_license_configuration.this["windows-server"].license_count == 4 && aws_licensemanager_license_configuration.this["windows-server"].license_count_hard_limit == false && aws_licensemanager_license_configuration.this["windows-server"].tags["Environment"] == "dev"
    error_message = "dev plans the same configuration as prod apart from labels."
  }
}

run "environment_label_prod" {
  command = plan

  variables {
    environment    = "prod"
    configurations = { windows-server = { license_counting_type = "Socket", license_count = 4 } }
  }

  assert {
    condition     = aws_licensemanager_license_configuration.this["windows-server"].license_count == 4 && aws_licensemanager_license_configuration.this["windows-server"].license_count_hard_limit == false && aws_licensemanager_license_configuration.this["windows-server"].tags["Environment"] == "prod"
    error_message = "prod plans the same configuration as dev apart from labels."
  }
}

# B5: a configuration name over 128 characters fails V1, it is not truncated.
run "long_name" {
  command = plan

  variables {
    configurations = {
      (join("", [for i in range(129) : "a"])) = { license_counting_type = "Socket" }
    }
  }

  expect_failures = [var.configurations]
}

# B6: not applicable. License Manager resources have no KMS argument; the module has no kms_key_arn input.
# B8 and B9: not applicable (no alarms, no role).

# Governance inputs.
run "application_invalid" {
  command = plan

  variables {
    application = "Payments"
  }

  expect_failures = [var.application]
}

run "name_invalid" {
  command = plan

  variables {
    name = "licenses_"
  }

  expect_failures = [var.name]
}

run "rendered_name_too_long" {
  command = plan

  variables {
    name = join("", [for i in range(60) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(43) : "key${i}" => "value" }
  }

  expect_failures = [var.tags]
}

run "configuration_tags_too_many" {
  command = plan

  variables {
    configurations = {
      windows-server = { license_counting_type = "Socket", tags = { for i in range(43) : "key${i}" => "value" } }
    }
  }

  expect_failures = [var.configurations]
}

# V1
run "configuration_key_with_slash" {
  command = plan

  variables {
    configurations = { "windows/server" = { license_counting_type = "Socket" } }
  }

  expect_failures = [var.configurations]
}

# V2
run "counting_type_lowercase" {
  command = plan

  variables {
    configurations = { windows-server = { license_counting_type = "socket" } }
  }

  expect_failures = [var.configurations]
}

run "counting_type_unknown" {
  command = plan

  variables {
    configurations = { windows-server = { license_counting_type = "Seat" } }
  }

  expect_failures = [var.configurations]
}

# V3
run "negative_count" {
  command = plan

  variables {
    configurations = { windows-server = { license_counting_type = "Socket", license_count = -1 } }
  }

  expect_failures = [var.configurations]
}

run "fractional_count" {
  command = plan

  variables {
    configurations = { windows-server = { license_counting_type = "Socket", license_count = 2.5 } }
  }

  expect_failures = [var.configurations]
}

# V4
run "hard_limit_without_count" {
  command = plan

  variables {
    configurations = { windows-server = { license_counting_type = "Socket", license_count_hard_limit = true } }
  }

  expect_failures = [var.configurations]
}

# V5
run "rule_without_hash" {
  command = plan

  variables {
    configurations = { windows-server = { license_counting_type = "Socket", license_rules = ["minimumSockets=2"] } }
  }

  expect_failures = [var.configurations]
}

run "rule_with_two_equals" {
  command = plan

  variables {
    configurations = { windows-server = { license_counting_type = "Socket", license_rules = ["#minimumSockets=2=3"] } }
  }

  expect_failures = [var.configurations]
}

# Rule names per counting type (CreateLicenseConfiguration LicenseRules). Every rule here is well
# formed and has a valid value, so only the rule-name rule trips.
run "rule_names_per_counting_type" {
  command = plan

  variables {
    configurations = {
      core = {
        license_counting_type = "Core"
        license_rules         = ["#allowedTenancy=EC2-DedicatedHost", "#licenseAffinityToHost=90", "#minimumCores=2", "#maximumCores=64"]
      }
      instance = {
        license_counting_type = "Instance"
        license_rules         = ["#allowedTenancy=EC2-Default,EC2-DedicatedInstance", "#minimumVcpus=1", "#maximumVcpus=10000"]
      }
      socket = {
        license_counting_type = "Socket"
        license_rules         = ["#allowedTenancy=EC2-DedicatedHost", "#licenseAffinityToHost=180", "#minimumSockets=1", "#maximumSockets=4"]
      }
      vcpu = {
        license_counting_type = "vCPU"
        license_rules         = ["#allowedTenancy=EC2-Default", "#honorVcpuOptimization=True", "#minimumVcpus=4", "#maximumVcpus=128"]
      }
    }
  }

  assert {
    condition     = length(aws_licensemanager_license_configuration.this) == 4 && aws_licensemanager_license_configuration.this["vcpu"].license_rules == tolist(["#allowedTenancy=EC2-Default", "#honorVcpuOptimization=True", "#minimumVcpus=4", "#maximumVcpus=128"])
    error_message = "Every rule name the counting type allows, with a valid value, plans."
  }
}

run "rule_vcpus_on_socket" {
  command = plan

  variables {
    configurations = { app = { license_counting_type = "Socket", license_rules = ["#minimumVcpus=2"] } }
  }

  expect_failures = [var.configurations]
}

run "rule_sockets_on_vcpu" {
  command = plan

  variables {
    configurations = { app = { license_counting_type = "vCPU", license_rules = ["#maximumSockets=4"] } }
  }

  expect_failures = [var.configurations]
}

run "rule_cores_on_instance" {
  command = plan

  variables {
    configurations = { app = { license_counting_type = "Instance", license_rules = ["#minimumCores=2"] } }
  }

  expect_failures = [var.configurations]
}

run "rule_affinity_on_instance" {
  command = plan

  variables {
    configurations = { app = { license_counting_type = "Instance", license_rules = ["#licenseAffinityToHost=90"] } }
  }

  expect_failures = [var.configurations]
}

run "rule_affinity_on_vcpu" {
  command = plan

  variables {
    configurations = { app = { license_counting_type = "vCPU", license_rules = ["#licenseAffinityToHost=90"] } }
  }

  expect_failures = [var.configurations]
}

run "rule_honor_vcpu_optimization_on_core" {
  command = plan

  variables {
    configurations = { app = { license_counting_type = "Core", license_rules = ["#honorVcpuOptimization=True"] } }
  }

  expect_failures = [var.configurations]
}

# Rule names are case-sensitive: minimumVCPUs is not minimumVcpus.
run "rule_unknown_name" {
  command = plan

  variables {
    configurations = { app = { license_counting_type = "vCPU", license_rules = ["#minimumVCPUs=4"] } }
  }

  expect_failures = [var.configurations]
}

# Rule values. Each rule name is allowed for its counting type, so only the value rule trips.
run "rule_affinity_over_180" {
  command = plan

  variables {
    configurations = { app = { license_counting_type = "Socket", license_rules = ["#licenseAffinityToHost=181"] } }
  }

  expect_failures = [var.configurations]
}

run "rule_affinity_zero" {
  command = plan

  variables {
    configurations = { app = { license_counting_type = "Core", license_rules = ["#licenseAffinityToHost=0"] } }
  }

  expect_failures = [var.configurations]
}

run "rule_tenancy_unknown" {
  command = plan

  variables {
    configurations = { app = { license_counting_type = "vCPU", license_rules = ["#allowedTenancy=EC2-Shared"] } }
  }

  expect_failures = [var.configurations]
}

run "rule_tenancy_trailing_comma" {
  command = plan

  variables {
    configurations = { app = { license_counting_type = "Socket", license_rules = ["#allowedTenancy=EC2-Default,"] } }
  }

  expect_failures = [var.configurations]
}

run "rule_honor_vcpu_optimization_lowercase" {
  command = plan

  variables {
    configurations = { app = { license_counting_type = "vCPU", license_rules = ["#honorVcpuOptimization=true"] } }
  }

  expect_failures = [var.configurations]
}

run "rule_minimum_zero" {
  command = plan

  variables {
    configurations = { app = { license_counting_type = "Core", license_rules = ["#minimumCores=0"] } }
  }

  expect_failures = [var.configurations]
}

run "rule_maximum_over_10000" {
  command = plan

  variables {
    configurations = { app = { license_counting_type = "Instance", license_rules = ["#maximumVcpus=10001"] } }
  }

  expect_failures = [var.configurations]
}

run "rule_count_not_a_number" {
  command = plan

  variables {
    configurations = { app = { license_counting_type = "Socket", license_rules = ["#maximumSockets=four"] } }
  }

  expect_failures = [var.configurations]
}

# V6
run "empty_description" {
  command = plan

  variables {
    configurations = { windows-server = { license_counting_type = "Socket", description = "" } }
  }

  expect_failures = [var.configurations]
}

# V7
run "association_key_with_space" {
  command = plan

  variables {
    configurations = { windows-server = { license_counting_type = "Socket" } }
    associations = {
      "golden ami" = {
        license_configuration_key = "windows-server"
        resource_arn              = "arn:aws:ec2:eu-west-1::image/ami-0123456789abcdef0"
      }
    }
  }

  expect_failures = [var.associations]
}

# V8
run "association_unknown_configuration" {
  command = plan

  variables {
    configurations = { windows-server = { license_counting_type = "Socket" } }
    associations = {
      golden-ami = {
        license_configuration_key = "sql-server"
        resource_arn              = "arn:aws:ec2:eu-west-1::image/ami-0123456789abcdef0"
      }
    }
  }

  expect_failures = [var.associations]
}

# V9 (B7)
run "association_resource_not_arn" {
  command = plan

  variables {
    configurations = { windows-server = { license_counting_type = "Socket" } }
    associations = {
      golden-ami = {
        license_configuration_key = "windows-server"
        resource_arn              = "ami-0123456789abcdef0"
      }
    }
  }

  expect_failures = [var.associations]
}

# V10
run "association_duplicate_pair" {
  command = plan

  variables {
    configurations = { windows-server = { license_counting_type = "Socket" } }
    associations = {
      golden-ami = {
        license_configuration_key = "windows-server"
        resource_arn              = "arn:aws:ec2:eu-west-1::image/ami-0123456789abcdef0"
      }
      golden-ami-again = {
        license_configuration_key = "windows-server"
        resource_arn              = "arn:aws:ec2:eu-west-1::image/ami-0123456789abcdef0"
      }
    }
  }

  expect_failures = [var.associations]
}
