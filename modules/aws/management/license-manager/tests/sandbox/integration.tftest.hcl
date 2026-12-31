provider "aws" {}

variables {
  application = "license-sbx"
  environment = "dev"
  name        = "test"
}

run "licenses" {
  variables {
    licenses = {
      cores     = { counting_type = "Core", count = 4, hard_limit = true, rules = { minimumCores = "1", licenseAffinityToHost = "30", includedStoppedInstances = "True" } }
      instances = { counting_type = "Instance", count = 2, description = "Sandbox test.", rules = { allowedTenancy = "EC2-Default,EC2-DedicatedInstance" } }
      sockets   = { counting_type = "Socket", count = 2, rules = { allowedTenancy = "EC2-DedicatedHost", maximumSockets = "4" } }
      vcpus     = { counting_type = "vCPU", rules = { honorVcpuOptimization = "True", minimumVcpus = "2" } }
    }

    alarms = { create = true }
  }

  assert {
    condition     = alltrue([for arn in values(output.license_arns) : can(regex(":license-configuration:lic-", arn))])
    error_message = "AWS must accept every counting type and its rules."
  }

  assert {
    condition     = length(output.alarm_arns) == 3
    error_message = "AWS must accept the query of every alarm."
  }
}

run "again" {
  variables {
    licenses = {
      cores     = { counting_type = "Core", count = 4, hard_limit = true, rules = { minimumCores = "1", licenseAffinityToHost = "30", includedStoppedInstances = "True" } }
      instances = { counting_type = "Instance", count = 2, description = "Sandbox test.", rules = { allowedTenancy = "EC2-Default,EC2-DedicatedInstance" } }
      sockets   = { counting_type = "Socket", count = 2, rules = { allowedTenancy = "EC2-DedicatedHost", maximumSockets = "4" } }
      vcpus     = { counting_type = "vCPU", rules = { honorVcpuOptimization = "True", minimumVcpus = "2" } }
    }

    alarms = { create = true }
  }

  assert {
    condition     = output.license_arns == run.licenses.license_arns
    error_message = "The same input must change nothing, also when AWS returns the rules in another order."
  }
}
