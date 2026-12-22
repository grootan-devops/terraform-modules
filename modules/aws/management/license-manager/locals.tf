locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  # Rule names allowed per license_counting_type, from the LicenseRules parameter of
  # CreateLicenseConfiguration (AWS License Manager API reference).
  license_rule_names = {
    Core     = ["allowedTenancy", "licenseAffinityToHost", "minimumCores", "maximumCores"]
    Instance = ["allowedTenancy", "minimumVcpus", "maximumVcpus"]
    Socket   = ["allowedTenancy", "licenseAffinityToHost", "minimumSockets", "maximumSockets"]
    vCPU     = ["allowedTenancy", "honorVcpuOptimization", "minimumVcpus", "maximumVcpus"]
  }

  # Allowed value per rule name. licenseAffinityToHost (days, 1 to 180), allowedTenancy (a comma
  # delimited list) and honorVcpuOptimization are from the API reference. Counts are whole numbers
  # of 1 or more; the 10000 limit on maximum* is from the provider docs
  # (r/licensemanager_license_configuration, Rules).
  license_rule_value_patterns = {
    allowedTenancy        = "^(EC2-Default|EC2-DedicatedHost|EC2-DedicatedInstance)(,(EC2-Default|EC2-DedicatedHost|EC2-DedicatedInstance))*$"
    licenseAffinityToHost = "^([1-9]|[1-9][0-9]|1[0-7][0-9]|180)$"
    honorVcpuOptimization = "^(True|False)$"
    minimumVcpus          = "^[1-9][0-9]*$"
    maximumVcpus          = "^([1-9][0-9]{0,3}|10000)$"
    minimumCores          = "^[1-9][0-9]*$"
    maximumCores          = "^([1-9][0-9]{0,3}|10000)$"
    minimumSockets        = "^[1-9][0-9]*$"
    maximumSockets        = "^([1-9][0-9]{0,3}|10000)$"
  }
}
