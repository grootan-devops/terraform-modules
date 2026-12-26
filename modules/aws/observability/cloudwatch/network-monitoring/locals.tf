locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  internet_log_groups = merge([
    for key in keys(var.internet_monitors) : {
      for level in ["byCity", "byCountry", "byMetro", "bySubdivision"] : "${key}/${level}" => { monitor = key, level = level }
    }
  ]...)

  probes = merge([
    for key, monitor in var.probe_monitors : {
      for label, probe in monitor.probes : "${key}/${label}" => merge(probe, { monitor = key, label = label })
    }
  ]...)

  create_flow_scope = var.flow_scope == null ? length(var.flow_monitors) > 0 : var.flow_scope.existing == null

  flow_scope_arn = local.create_flow_scope ? coalesce(aws_networkflowmonitor_scope.this[0].scope_arn) : try(var.flow_scope.existing.arn, null)

  flow_scope_targets = try(length(var.flow_scope.targets), 0) > 0 ? var.flow_scope.targets : [
    { account_id = data.aws_caller_identity.current.account_id, region = null }
  ]

  flow_resource_types = {
    for id in flatten([for monitor in values(var.flow_monitors) : [tolist(monitor.local), tolist(monitor.remote)]]) : id => (
      strcontains(id, ":vpc/") ? "AWS::EC2::VPC" :
      strcontains(id, ":subnet/") ? "AWS::EC2::Subnet" :
      strcontains(id, ":cluster/") ? "AWS::EKS::Cluster" :
      contains(["S3", "DynamoDB"], id) ? "AWS::AWSService" :
      can(regex("[0-9]$", id)) ? "AWS::Region" : "AWS::AvailabilityZone"
    )...
  }

  possible_alarms = merge(
    {
      for key, monitor in var.internet_monitors : "${key}_availability" => {
        problem    = "Users cannot reach the resources of internet monitor ${key}. Open the monitor and look for the city or internet provider."
        query      = "SELECT MIN(AvailabilityScore) FROM SCHEMA(\"AWS/InternetMonitor\", MeasurementSource, MonitorName) WHERE MonitorName = '${local.rendered_name}-${key}'"
        operator   = "LessThanThreshold"
        threshold  = try(monitor.health_event_thresholds.availability, 95)
        period     = 300
        periods    = 5
        datapoints = 5
        missing    = "notBreaching"
      }
    },
    {
      for key, monitor in var.internet_monitors : "${key}_performance" => {
        problem    = "The internet is slow for users of internet monitor ${key}. Open the monitor and look for the city or internet provider."
        query      = "SELECT MIN(PerformanceScore) FROM SCHEMA(\"AWS/InternetMonitor\", MeasurementSource, MonitorName) WHERE MonitorName = '${local.rendered_name}-${key}'"
        operator   = "LessThanThreshold"
        threshold  = try(monitor.health_event_thresholds.performance, 95)
        period     = 300
        periods    = 5
        datapoints = 5
        missing    = "notBreaching"
      }
    },
    {
      for key in keys(var.internet_monitors) : "${key}_traffic_monitored" => {
        problem    = "Internet monitor ${key} watches too little of your traffic, so it can miss problems. Raise max_city_networks or traffic_percentage."
        query      = "SELECT MIN(TrafficMonitoredPercent) FROM SCHEMA(\"AWS/InternetMonitor\", MeasurementSource, MonitorName) WHERE MonitorName = '${local.rendered_name}-${key}'"
        operator   = "LessThanThreshold"
        threshold  = null
        period     = 3600
        periods    = 3
        datapoints = 3
        missing    = "notBreaching"
      }
    },
    {
      for key in keys(var.internet_monitors) : "${key}_bytes_in" => {
        problem    = "Users of internet monitor ${key} send more in an hour than expected. Look for an attack or a large upload."
        query      = "SELECT SUM(BytesIn) FROM SCHEMA(\"AWS/InternetMonitor\", MeasurementSource, MonitorName) WHERE MonitorName = '${local.rendered_name}-${key}'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = null
        period     = 3600
        periods    = 1
        datapoints = 1
        missing    = "notBreaching"
      }
    },
    {
      for key in keys(var.internet_monitors) : "${key}_bytes_out" => {
        problem    = "Users of internet monitor ${key} load more in an hour than expected, and AWS charges for this traffic. Look for a bot or a large file."
        query      = "SELECT SUM(BytesOut) FROM SCHEMA(\"AWS/InternetMonitor\", MeasurementSource, MonitorName) WHERE MonitorName = '${local.rendered_name}-${key}'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = null
        period     = 3600
        periods    = 1
        datapoints = 1
        missing    = "notBreaching"
      }
    },
    {
      for key in keys(var.probe_monitors) : "${key}_packet_loss" => {
        problem    = "Packets get lost on at least one probe of ${key}, or the probes send no data. Check Direct Connect or the VPN, and the firewalls."
        query      = "SELECT MAX(PacketLoss) FROM \"AWS/NetworkMonitor\" WHERE Monitor = '${local.rendered_name}-${key}'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = 5
        period     = 60
        periods    = 5
        datapoints = 3
        missing    = "breaching"
      }
    },
    {
      for key in keys(var.probe_monitors) : "${key}_round_trip" => {
        problem    = "The line of ${key} is slow on at least one probe. Check Direct Connect or the VPN for load."
        query      = "SELECT MAX(RTT) FROM \"AWS/NetworkMonitor\" WHERE Monitor = '${local.rendered_name}-${key}'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = null
        period     = 60
        periods    = 5
        datapoints = 5
        missing    = "notBreaching"
      }
    },
    {
      for key in keys(var.probe_monitors) : "${key}_aws_line" => {
        problem    = "AWS has a network problem on the way of ${key}. Look at the AWS Health Dashboard."
        query      = "SELECT MAX(HealthIndicator) FROM \"AWS/NetworkMonitor\" WHERE Monitor = '${local.rendered_name}-${key}'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = 1
        period     = 60
        periods    = 5
        datapoints = 3
        missing    = "notBreaching"
      }
    },
    {
      for key in keys(var.flow_monitors) : "${key}_aws_network" => {
        problem    = "AWS has a network problem on the traffic of flow monitor ${key}. Look at the AWS Health Dashboard."
        query      = "SELECT MAX(HealthIndicator) FROM SCHEMA(\"AWS/NetworkFlowMonitor\", MeasurementSource, MonitorName) WHERE MonitorName = '${local.rendered_name}-${key}'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = 1
        period     = 300
        periods    = 5
        datapoints = 3
        missing    = "notBreaching"
      }
    },
    {
      for key in keys(var.flow_monitors) : "${key}_timeouts" => {
        problem    = "Connections of flow monitor ${key} time out. Open the monitor and look at the top contributors."
        query      = "SELECT SUM(Timeouts) FROM SCHEMA(\"AWS/NetworkFlowMonitor\", MeasurementSource, MonitorName) WHERE MonitorName = '${local.rendered_name}-${key}'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = null
        period     = 300
        periods    = 5
        datapoints = 5
        missing    = "notBreaching"
      }
    },
    {
      for key in keys(var.flow_monitors) : "${key}_retransmissions" => {
        problem    = "Connections of flow monitor ${key} send many packets again. Open the monitor and look at the top contributors."
        query      = "SELECT SUM(Retransmissions) FROM SCHEMA(\"AWS/NetworkFlowMonitor\", MeasurementSource, MonitorName) WHERE MonitorName = '${local.rendered_name}-${key}'"
        operator   = "GreaterThanOrEqualToThreshold"
        threshold  = null
        period     = 300
        periods    = 5
        datapoints = 5
        missing    = "notBreaching"
      }
    },
  )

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
