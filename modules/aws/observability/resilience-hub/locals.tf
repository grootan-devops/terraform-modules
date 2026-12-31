locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  alert_rules = merge([
    for key, alert in var.alerts : {
      for event in try(alert.events, []) : "${key}/${event}" => { alert = key, event = event } if event == "test" ? length(var.failure_tests) > 0 : length(var.services) > 0
    }
  ]...)

  alert_services = [{ prefix = "arn:${local.partition}:resiliencehub:${local.region}:${local.account_id}:service/${local.rendered_name}-" }]

  alert_events = {
    assessment = {
      what    = "An assessment of a service of this module failed."
      pattern = jsonencode({ source = ["aws.resiliencehub"], detail-type = ["Failure Mode Assessment Failed"], resources = local.alert_services })
      paths   = { item = "$.resources[0]", reason = "$.detail.failureReason" }
      message = "The assessment of <item> failed: <reason>"
    }
    dependency = {
      what    = "A service of this module calls something new."
      pattern = jsonencode({ source = ["aws.resiliencehub"], detail-type = ["New Dependency Discovered"], resources = local.alert_services })
      paths   = { item = "$.resources[0]", name = "$.detail.dependencyName", dns = "$.detail.dnsName" }
      message = "<item> calls something new: <name> (<dns>). Is the app ready for the day when it is down?"
    }
    test = {
      what    = "A failure test of this module failed or was stopped."
      pattern = jsonencode({ source = ["aws.fis"], detail-type = ["FIS Experiment State Change"], detail = { experiment-template-id = sort([for test in aws_fis_experiment_template.this : test.id]), new-state = { status = ["failed", "stopped"] } } })
      paths   = { item = "$.detail.experiment-id", test = "$.detail.experiment-template-id", status = "$.detail.new-state.status", reason = "$.detail.new-state.reason" }
      message = "Failure test <test>, run <item>, is <status>: <reason>. Look at the log group of the failure tests."
    }
  }

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags        = merge(var.tags, local.governance_tags)
  kms_key_arn = one(data.aws_kms_key.this[*].arn)

  policy_arns = { for key, policy in aws_resiliencehubv2_policy.this : key => policy.arn }

  journeys = merge([
    for key, system in var.systems : {
      for name, journey in system == null ? {} : system.user_journeys : "${key}/${name}" => merge(journey, { system = key, name = name })
    }
  ]...)

  functions = merge([
    for key, service in var.services : {
      for name, item in service == null ? {} : service.functions : "${key}/${name}" => merge(item, { service = key, name = name })
    }
  ]...)

  assertions = merge([
    for key, service in var.services : {
      for label, text in service == null ? {} : service.assertions : "${key}/${label}" => { service = key, text = text }
    }
  ]...)

  sources = merge([
    for key, service in var.services : {
      for label, source in service == null ? {} : service.sources : "${key}/${label}" => merge(source, { service = key })
    }
  ]...)

  source_files = {
    for key, service in var.services : key => [
      for url in flatten([for source in values(try(service.sources, {})) : [source.terraform_state_url, source.design_file_url]]) :
      try(regex("^s3://(?P<bucket>[^/]+)/(?P<key>.+)$", url), regex("^https://(?P<bucket>.+?)\\.s3[^/]*/(?P<key>.+)$", url)) if url != null
    ]
  }

  role_policy_arns = {
    for key, service in var.services : key => concat(
      ["arn:${data.aws_partition.current.partition}:iam::aws:policy/AWSResilienceHubV2AssessmentExecutionPolicy"],
      service.managed_policy_arns,
    ) if service.role_name == null
  }

  role_statements = {
    for key, service in var.services : key => merge(
      {
        WriteMetrics = {
          actions    = ["cloudwatch:PutMetricData"]
          resources  = ["*"]
          conditions = [{ test = "StringEquals", variable = "cloudwatch:namespace", values = ["ResilienceHub"] }]
        }
      },
      { for sid in length(local.source_files[key]) > 0 ? ["ReadSourceFiles"] : [] : sid => {
        actions    = ["s3:GetObject"]
        resources  = distinct([for file in local.source_files[key] : "arn:${data.aws_partition.current.partition}:s3:::${file.bucket}/${file.key}"])
        conditions = []
      } },
      { for sid in length(local.source_files[key]) > 0 ? ["ListSourceBuckets"] : [] : sid => {
        actions    = ["s3:ListBucket"]
        resources  = distinct([for file in local.source_files[key] : "arn:${data.aws_partition.current.partition}:s3:::${file.bucket}"])
        conditions = []
      } },
      { for sid in length(service.source_kms_key_arns) > 0 ? ["DecryptSourceFiles"] : [] : sid => {
        actions    = ["kms:Decrypt"]
        resources  = sort(service.source_kms_key_arns)
        conditions = []
      } },
      { for sid in length(service.other_account_roles) > 0 ? ["ReadOtherAccounts"] : [] : sid => {
        actions    = ["sts:AssumeRole"]
        resources  = [for role in values(service.other_account_roles) : role.role_arn]
        conditions = []
      } },
    ) if service.role_name == null
  }

  alarm_parts = {
    availability = { component = "AvailabilitySlo", field = "availability_target", what = "its availability target" }
    multi_az     = { component = "MultiAzRtoRpo", field = "multi_az", what = "its recovery targets when an Availability Zone fails" }
    multi_region = { component = "MultiRegionRtoRpo", field = "multi_region", what = "its recovery targets when a Region fails" }
  }

  possible_alarms = merge([
    for key, service in var.services : {
      for part, alarm in local.alarm_parts : "${key}_${part}" => {
        service   = key
        component = alarm.component
        what      = alarm.what
      } if try(service.policy != null && (!contains(keys(var.policies), service.policy) || var.policies[service.policy][alarm.field] != null), false)
    }
  ]...)

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = "Service ${alarm.service} cannot reach ${alarm.what}. Open its last assessment in Resilience Hub and look at the findings."
      namespace           = "ResilienceHub"
      metric_name         = "PolicyAchievable"
      dimensions          = { Service = aws_resiliencehubv2_service.this[alarm.service].name, PolicyComponent = alarm.component }
      statistic           = "Minimum"
      period              = 86400
      evaluation_periods  = 1
      comparison_operator = "LessThanThreshold"
      threshold           = 1
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
