locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  vpcs            = var.service_network == null ? {} : var.service_network.vpcs
  other_services  = var.service_network == null ? {} : var.service_network.other_services
  other_resources = var.service_network == null ? {} : var.service_network.other_resources

  resources = merge([
    for gateway_key, gateway in var.resource_gateways : {
      for label, resource in gateway.resources : label => merge(resource, { gateway = gateway_key })
    }
  ]...)
}

locals {
  access = merge(
    { for key, network in { service_network = var.service_network } : key => network.access if network != null },
    { for key, service in var.services : key => service.access },
  )

  allowed_principal_arns = {
    for key, access in local.access : key => concat(
      [for id in length(access.organization_ids) + length(access.account_ids) + length(access.principal_arns) == 0 ? [data.aws_caller_identity.current.account_id] : access.account_ids : "arn:${data.aws_partition.current.partition}:iam::${id}:root"],
      access.principal_arns,
    )
  }

  access_statements = {
    for key, access in local.access : key => concat(
      [
        for arns in [local.allowed_principal_arns[key]] : {
          Sid       = "AllowPrincipals"
          Effect    = "Allow"
          Principal = { AWS = arns }
          Action    = "vpc-lattice-svcs:Invoke"
        } if length(arns) > 0
      ],
      [
        for ids in [sort(access.organization_ids)] : {
          Sid       = "AllowOrganizations"
          Effect    = "Allow"
          Principal = "*"
          Action    = "vpc-lattice-svcs:Invoke"
          Condition = { StringEquals = { "aws:PrincipalOrgID" = ids } }
        } if length(ids) > 0
      ],
    )
  }

  service_network_policy_json = try(var.service_network.auth_policy_json, null) != null ? jsonencode(jsondecode(var.service_network.auth_policy_json)) : jsonencode({
    Version   = "2012-10-17"
    Statement = [for statement in lookup(local.access_statements, "service_network", []) : merge(statement, { Resource = "*" })]
  })

  service_policies_json = {
    for key, service in var.services : key => service.auth_policy_json != null ? jsonencode(jsondecode(service.auth_policy_json)) : jsonencode({
      Version   = "2012-10-17"
      Statement = [for statement in local.access_statements[key] : merge(statement, { Resource = "${aws_vpclattice_service.this[key].arn}/*" })]
    })
  }
}

locals {
  joining_services = { for key, service in var.services : key => service if var.service_network != null && service.join_service_network }

  services_in_other_networks = merge([
    for key, service in var.services : {
      for label, id in service.other_service_networks : "${key}/${label}" => { service = key, service_network_id = id }
    }
  ]...)

  joining_resources = { for label, resource in local.resources : label => resource if var.service_network != null && resource.join_service_network }

  resources_in_other_networks = merge([
    for label, resource in local.resources : {
      for network_label, network in resource.other_service_networks : "${label}/${network_label}" => {
        resource            = label
        service_network_id  = network.id
        private_dns_enabled = network.private_dns_enabled == null ? resource.private_dns_enabled : network.private_dns_enabled
      }
    }
  ]...)
}

locals {
  target_groups = merge([
    for key, service in var.services : {
      for label, group in service.target_groups : "${key}/${label}" => merge(group, {
        service              = key
        label                = label
        protocol             = group.type == "LAMBDA" ? null : coalesce(group.protocol, "HTTPS")
        port                 = group.type == "LAMBDA" ? null : coalesce(group.port, group.protocol == "HTTP" ? 80 : 443)
        protocol_version     = group.type == "LAMBDA" || group.protocol == "TCP" ? null : coalesce(group.protocol_version, "HTTP1")
        ip_address_type      = group.type == "IP" ? coalesce(group.ip_address_type, "IPV4") : null
        lambda_event_version = group.type == "LAMBDA" ? coalesce(group.lambda_event_version, "V2") : null
      })
    }
  ]...)

  health_checks = {
    for key, group in local.target_groups : key => {
      enabled             = group.health_check == null ? group.protocol_version == "HTTP1" : group.health_check.enabled
      path                = try(group.health_check.path, "/")
      port                = try(group.health_check.port, null)
      protocol            = coalesce(try(group.health_check.protocol, null), group.protocol == "HTTP" ? "HTTP" : "HTTPS")
      protocol_version    = try(group.health_check.protocol_version, "HTTP1")
      success_codes       = try(group.health_check.success_codes, "200")
      interval_seconds    = try(group.health_check.interval_seconds, 30)
      timeout_seconds     = try(group.health_check.timeout_seconds, 5)
      healthy_threshold   = try(group.health_check.healthy_threshold, 5)
      unhealthy_threshold = try(group.health_check.unhealthy_threshold, 2)
    } if contains(["INSTANCE", "IP"], group.type)
  }

  target_group_hashes = {
    for key, group in local.target_groups : key => substr(md5(jsonencode([
      local.rendered_name, key, group.type, group.vpc_id, group.port, group.protocol, group.protocol_version, group.ip_address_type, group.lambda_event_version,
    ])), 0, 6)
  }

  targets = merge([
    for key, group in local.target_groups : {
      for target_label, target in group.targets : "${key}/${target_label}" => merge(target, { group = key, type = group.type })
    }
  ]...)

  lambda_targets = {
    for key, target in local.targets : key => {
      function_name = join(":", slice(split(":", target.id), 0, 7))
      qualifier     = try(split(":", target.id)[7], null)
      group         = target.group
    } if target.type == "LAMBDA"
  }

  listeners = merge([
    for key, service in var.services : {
      for name, listener in service.listeners : "${key}/${name}" => merge(listener, { service = key, name = name })
    }
  ]...)

  rules = merge([
    for key, listener in local.listeners : {
      for name, rule in listener.rules : "${key}/${name}" => merge(rule, { service = listener.service, listener = key, name = name })
    }
  ]...)

  dns_records = merge([
    for key, service in var.services : {
      for type in ["A", "AAAA"] : "${key}/${type}" => {
        service = key
        type    = type
        name    = service.custom_domain.name
        zone_id = service.custom_domain.route53.zone_id
      }
    } if service.custom_domain == null ? false : service.custom_domain.route53 != null
  ]...)
}

locals {
  resource_types = {
    for label, resource in local.resources : label => resource.rds != null ? "ARN" : resource.members != null ? "GROUP" : "SINGLE"
  }

  members = merge([
    for label, resource in local.resources : {
      for member_label, member in resource.members : "${label}/${member_label}" => {
        dns         = member.dns
        ip          = member.ip
        port_ranges = length(member.port_ranges) > 0 ? member.port_ranges : resource.port_ranges
        group       = label
        name        = "${local.rendered_name}-${label}-${member_label}"
      }
    } if resource.members != null
  ]...)

  verification_record_names = {
    for label, verification in aws_vpclattice_domain_verification.this : label =>
    endswith(verification.txt_record_name, verification.domain_name) ? verification.txt_record_name : "${verification.txt_record_name}.${verification.domain_name}"
  }
}

locals {
  log_destinations = [
    for name, wanted in {
      cloudwatch = var.access_logs.cloudwatch.enabled
      s3         = var.access_logs.s3 != null
      firehose   = var.access_logs.firehose != null
    } : name if wanted
  ]

  log_destination_arns = {
    s3       = try(var.access_logs.s3.bucket_arn, null)
    firehose = try(var.access_logs.firehose.stream_arn, null)
  }

  logs_of_service_network = var.service_network != null && contains(var.access_logs.parts, "service_network")
  services_with_logs      = [for key in keys(var.services) : key if contains(var.access_logs.parts, "services")]
  resources_with_logs     = [for label in keys(local.resources) : label if contains(var.access_logs.parts, "resource_gateways")]

  log_group_names = {
    for key, name in merge(
      { for key in ["service_network"] : key => "${local.rendered_name}/service-network" if local.logs_of_service_network },
      { for key in local.services_with_logs : key => "${local.rendered_name}/service-${key}" },
      { for key in ["resource_gateways"] : key => "${local.rendered_name}/resources" if length(local.resources_with_logs) > 0 },
    ) : key => "/aws/vendedlogs/vpc-lattice/${name}" if var.access_logs.cloudwatch.enabled
  }

  service_network_log_subscriptions = merge([
    for destination in local.log_destinations : {
      for type in var.access_logs.types : "${destination}/${lower(type)}" => { destination = destination, type = type }
    } if local.logs_of_service_network
  ]...)

  service_log_subscriptions = merge([
    for key in local.services_with_logs : {
      for destination in local.log_destinations : "${key}/${destination}" => { service = key, destination = destination }
    }
  ]...)

  resource_log_subscriptions = merge([
    for label in local.resources_with_logs : {
      for destination in local.log_destinations : "${label}/${destination}" => { resource = label, destination = destination }
    }
  ]...)
}

locals {
  alarm_kinds = {
    service = {
      error_rate = {
        default    = 5
        metric     = null
        statistic  = null
        period     = null
        periods    = 5
        datapoints = 3
        problem    = "too many answers have a 5xx status, in percent. Look at failureReason in the access logs, and at the targets."
      }
      rate_limited = {
        default    = 1
        metric     = "HTTPCode_VpcLattice_429_Count"
        statistic  = "Sum"
        period     = 300
        periods    = 1
        datapoints = 1
        problem    = "Lattice refuses requests because they are too many. Ask AWS for a higher limit, or split the service."
      }
      request_timeouts = {
        default    = null
        metric     = "RequestTimeoutCount"
        statistic  = "Sum"
        period     = 300
        periods    = 3
        datapoints = 2
        problem    = "requests get no answer in time. Look for slow targets."
      }
      latency_p99 = {
        default    = null
        metric     = "RequestTime"
        statistic  = "p99"
        period     = 300
        periods    = 3
        datapoints = 3
        problem    = "the slowest requests take longer than expected, in milliseconds. Look for slow targets."
      }
      denied_requests = {
        default    = null
        metric     = "HTTPCode_VpcLattice_403_Count"
        statistic  = "Sum"
        period     = 300
        periods    = 3
        datapoints = 2
        problem    = "Lattice denies more requests than expected. authDeniedReason in the access logs says which policy did it. The client may not sign, or its role lacks vpc-lattice-svcs:Invoke."
      }
      request_count = {
        default    = null
        metric     = "TotalRequestCount"
        statistic  = "Sum"
        period     = 3600
        periods    = 1
        datapoints = 1
        problem    = "more requests in an hour than expected, and AWS charges above 300,000. Look for the caller in the access logs."
      }
    }

    target = {
      target_connection_errors = {
        default    = null
        metric     = "ConnectionErrorCount"
        statistic  = "Sum"
        period     = 300
        periods    = 3
        datapoints = 2
        problem    = "Lattice cannot connect to targets. Check that the app runs, and that its security group allows the prefix list of Lattice."
      }
      target_connection_timeouts = {
        default    = null
        metric     = "ConnectionTimeoutCount"
        statistic  = "Sum"
        period     = 300
        periods    = 3
        datapoints = 2
        problem    = "connections to targets time out. Check that the security group of the targets allows the prefix list of Lattice."
      }
      target_tls_errors = {
        default    = null
        metric     = "TLSConnectionErrorCount"
        statistic  = "Sum"
        period     = 300
        periods    = 3
        datapoints = 2
        problem    = "TLS to targets fails. Check that the target speaks HTTPS on this port, or set protocol HTTP."
      }
    }

    gateway = {
      gateway_port_allocation_errors = {
        default    = 1
        metric     = "PortAllocationErrors"
        statistic  = "Sum"
        period     = 300
        periods    = 1
        datapoints = 1
        problem    = "no free port for new connections, so they fail. It needs more ipv4_addresses_per_eni or more zones, and both replace it."
      }
      gateway_bytes_processed = {
        default    = null
        metric     = "BytesProcessed"
        statistic  = "Sum"
        period     = 3600
        periods    = 1
        datapoints = 1
        problem    = "more bytes in an hour than expected, and AWS charges for each GB. Look for the client in the access logs."
      }
    }

    resource = {
      resource_packets_dropped = {
        default    = null
        metric     = "PacketsDropped"
        statistic  = "Sum"
        period     = 300
        periods    = 3
        datapoints = 3
        problem    = "packets are lost. Check that it runs, and that the security groups of the gateway and of the resource allow the port."
      }
      resource_active_flows = {
        default    = null
        metric     = "ActiveFlows"
        statistic  = "Maximum"
        period     = 300
        periods    = 3
        datapoints = 3
        problem    = "more open connections than expected. Look for a client that does not close them, before the database reaches its limit."
      }
    }

    vpc = {
      vpc_packets_dropped = {
        default    = null
        metric     = "PacketsDropped"
        statistic  = "Sum"
        period     = 300
        periods    = 3
        datapoints = 3
        problem    = "packets to databases and other resources are lost. Check the security groups of the VPC in the service network and of the resource gateway, and that the database runs."
      }
      vpc_active_flows = {
        default    = null
        metric     = "ActiveFlows"
        statistic  = "Maximum"
        period     = 300
        periods    = 3
        datapoints = 3
        problem    = "more open connections to databases and other resources than expected. Look for an app that does not close them."
      }
      vpc_bytes_processed = {
        default    = null
        metric     = "BytesProcessed"
        statistic  = "Sum"
        period     = 3600
        periods    = 1
        datapoints = 1
        problem    = "more bytes to and from databases and other resources in an hour than expected, and AWS charges for each GB. Look for the source in the access logs."
      }
    }
  }

  alarm_dimensions = {
    service  = "Service"
    target   = "TargetGroup"
    gateway  = "Resource Gateway Id"
    resource = "Resource Configuration Id"
    vpc      = "Service Network VPC Association Id"
  }

  alarm_sources = concat(
    [for key in keys(var.services) : { type = "service", key = key, label = key, what = "Service ${key}" }],
    [for key, group in local.target_groups : { type = "target", key = key, label = "${group.service}_${group.label}", what = "Target group ${group.label} of service ${group.service}" } if group.type != "LAMBDA"],
    [for key in keys(var.resource_gateways) : { type = "gateway", key = key, label = key, what = "Resource gateway ${key}" }],
    [for key in keys(local.resources) : { type = "resource", key = key, label = key, what = "Resource ${key}" }],
    [for key in keys(local.vpcs) : { type = "vpc", key = key, label = key, what = "VPC ${key}" }],
  )

  alarm_keys = concat(
    flatten([for kinds in values(local.alarm_kinds) : keys(kinds)]),
    flatten([for source in local.alarm_sources : [for kind in keys(local.alarm_kinds[source.type]) : "${source.label}_${kind}"]]),
  )

  alarm_source_ids = {
    service  = { for key, service in aws_vpclattice_service.this : key => service.id }
    target   = { for key, group in aws_vpclattice_target_group.this : key => group.id }
    gateway  = { for key, gateway in aws_vpclattice_resource_gateway.this : key => gateway.id }
    resource = { for key, resource in aws_vpclattice_resource_configuration.this : key => resource.id }
    vpc      = { for key, association in aws_vpclattice_service_network_vpc_association.this : key => association.id }
  }

  possible_alarms = merge([
    for source in local.alarm_sources : {
      for kind, alarm in local.alarm_kinds[source.type] : "${source.label}_${kind}" => merge(alarm, {
        kind       = kind
        problem    = "${source.what} of ${local.rendered_name}: ${alarm.problem}"
        dimensions = { (local.alarm_dimensions[source.type]) = local.alarm_source_ids[source.type][source.key] }
        threshold  = lookup(var.alarms.thresholds, "${source.label}_${kind}", lookup(var.alarms.thresholds, kind, alarm.default))
      })
    }
  ]...)

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = "${alarm.problem} Threshold: ${coalesce(alarm.threshold, 0)}."
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = alarm.threshold
      evaluation_periods  = alarm.periods
      datapoints_to_alarm = alarm.datapoints
      treat_missing_data  = "notBreaching"
      namespace           = alarm.metric == null ? null : "AWS/VpcLattice"
      metric_name         = alarm.metric
      dimensions          = { for name, id in alarm.dimensions : name => id if alarm.metric != null }
      statistic           = alarm.statistic == "p99" ? null : alarm.statistic
      extended_statistic  = alarm.statistic == "p99" ? "p99" : null
      period              = alarm.period

      metric_queries = merge(
        {
          for id, expression in { percent = "IF(requests > 0, 100 * errors / requests, 0)" } : id => {
            expression                    = expression
            label                         = "Answers with 5xx in percent"
            return_data                   = true
          } if alarm.metric == null
        },
        {
          for id, metric in { errors = "HTTPCode_5XX_Count", requests = "TotalRequestCount" } : id => {
            namespace                = "AWS/VpcLattice"
            metric_name              = metric
            dimensions               = alarm.dimensions
            stat                     = "Sum"
            period                   = 60
          } if alarm.metric == null
        },
      )
    } if var.alarms.create && alarm.threshold != null && !contains(var.alarms.disabled, key) && !contains(var.alarms.disabled, alarm.kind)
  }
}
