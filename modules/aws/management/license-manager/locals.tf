locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  tags = merge(var.tags, local.governance_tags)

  alert_rules = merge([
    for key, alert in var.alerts : {
      for event in try(alert.events, []) : "${key}/${event}" => { alert = key, event = event }
    }
  ]...)

  alert_events = {
    expired = {
      what    = "A license from a seller expired."
      pattern = jsonencode({ source = ["aws.license-manager"], detail-type = ["License Change"], detail = { eventType = ["LICENSE_EXPIRED"] } })
      paths   = { item = "$.detail.licenseArn", account = "$.account" }
      message = "A license expired in account <account>: <item>. Renew it with the seller, or the software stops working."
    }
    token = {
      what    = "A license token expires within 15 days."
      pattern = jsonencode({ source = ["aws.license-manager"], detail-type = ["License Token Change"], detail = { eventType = ["TOKEN_ABOUT_TO_EXPIRE"] } })
      paths   = { item = "$.detail.licenseArn", account = "$.account" }
      message = "A token of license <item> in account <account> expires within 15 days. Create a new one, and give it to the servers outside AWS."
    }
    grant = {
      what    = "A license was shared with this account and waits for acceptance."
      pattern = jsonencode({ source = ["aws.license-manager"], detail-type = ["Grant Change"], detail = { eventType = ["GRANT_CREATED"], grantStatus = ["PENDING_ACCEPT"] } })
      paths   = { item = "$.detail.grantArn", account = "$.account" }
      message = "Grant <item> waits for acceptance in account <account>. Add it to accept_grants."
    }
  }

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  rule_names = {
    Core     = ["allowedTenancy", "includedStoppedInstances", "licenseAffinityToHost", "maximumCores", "minimumCores"]
    Instance = ["allowedTenancy", "includedStoppedInstances", "maximumVcpus", "minimumVcpus"]
    Socket   = ["allowedTenancy", "includedStoppedInstances", "licenseAffinityToHost", "maximumSockets", "minimumSockets"]
    vCPU     = ["allowedTenancy", "honorVcpuOptimization", "includedStoppedInstances", "maximumVcpus", "minimumVcpus"]
  }

  rule_values = {
    allowedTenancy           = "^(EC2-Default|EC2-DedicatedHost|EC2-DedicatedInstance)(,(EC2-Default|EC2-DedicatedHost|EC2-DedicatedInstance))*$"
    honorVcpuOptimization    = "^(True|False)$"
    includedStoppedInstances = "^(True|False)$"
    licenseAffinityToHost    = "^([1-9]|[1-9][0-9]|1[0-7][0-9]|180)$"
    maximumCores             = "^([1-9][0-9]{0,3}|10000)$"
    maximumSockets           = "^([1-9][0-9]{0,3}|10000)$"
    maximumVcpus             = "^([1-9][0-9]{0,3}|10000)$"
    minimumCores             = "^([1-9][0-9]{0,3}|10000)$"
    minimumSockets           = "^([1-9][0-9]{0,3}|10000)$"
    minimumVcpus             = "^([1-9][0-9]{0,3}|10000)$"
  }

  resources = merge([
    for key, license in var.licenses : {
      for label, arn in license == null ? {} : license.resource_arns == null ? {} : license.resource_arns : "${key}/${label}" => { license = key, arn = arn }
    }
  ]...)

  possible_alarms = {
    for key, license in var.licenses : "${key}_usage" => {
      problem    = "License ${key} is almost used up, in percent of its count. Buy more, or stop instances that use it."
      query      = "SELECT MAX(LicenseConfigurationUsagePercentage) FROM \"AWSLicenseManager/licenseUsage\" WHERE LicenseConfigurationArn = '${aws_licensemanager_license_configuration.this[key].arn}'"
      operator   = "GreaterThanOrEqualToThreshold"
      threshold  = 90
      period     = 3600
      periods    = 1
      datapoints = 1
      missing    = "ignore"
    } if try(license.count != null, false)
  }

  alarm_keys = [for key, license in var.licenses : "${key}_usage" if try(license.count != null, false)]

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = "${alarm.problem} Threshold: ${lookup(var.alarms.thresholds, key, alarm.threshold)}."
      comparison_operator = alarm.operator
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      evaluation_periods  = alarm.periods
      datapoints_to_alarm = alarm.datapoints
      treat_missing_data  = alarm.missing
      metric_queries      = { q1 = { expression = alarm.query, period = alarm.period, return_data = true } }
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }
}
