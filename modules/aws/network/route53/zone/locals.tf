locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  creates_zone  = var.existing_zone == null
  zone_id       = local.creates_zone ? aws_route53_zone.this[0].zone_id : var.existing_zone.id

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  record_names = {
    for key, record in var.records : key => lower(trimsuffix(record.name, "."))
  }

  records = {
    for key, record in var.records : key => merge(record, {
      fqdn           = local.record_names[key] == "" ? var.domain_name : local.record_names[key] == var.domain_name || endswith(local.record_names[key], ".${var.domain_name}") ? local.record_names[key] : "${local.record_names[key]}.${var.domain_name}"
      ttl            = record.alias == null ? coalesce(record.ttl, 300) : null
      set_identifier = record.routing == null ? null : coalesce(record.set_identifier, key)
      values = [
        for value in record.values : record.type == "TXT" && length(value) > 255 && !strcontains(value, "\"\"") ? join("\"\"", regexall(".{1,255}", value)) : value
      ]
    })
  }

  descriptions = { for key, record in local.records : key => "${record.fqdn} ${record.type}: ${record.description}" }

  records_by_set = {
    for key, record in local.records : "${record.fqdn} ${record.type}${record.set_identifier == null ? "" : " ${record.set_identifier}"}" => key...
  }

  routing_by_name = {
    for key, record in local.records : "${record.fqdn} ${record.type}" => record.routing == null ? "simple" : join("", [for policy, given in record.routing : policy if given != null && given != false])...
  }

  duplicate_records = [for set, keys in local.records_by_set : set if length(keys) > 1]
  mixed_routing     = [for name, policies in local.routing_by_name : name if length(distinct(policies)) > 1]

  mixed_protection = [for name, choices in { for key, record in local.records : "${record.fqdn} ${record.type}" => record.protected... } : name if length(distinct(choices)) > 1]

  protections = {
    for name, records in { for key, record in local.records : "${record.fqdn} ${record.type}" => record... if record.protected } : name => {
      name    = records[0].fqdn
      type    = records[0].type
      comment = records[0].description
    }
  }

  private_checks          = { for key, check in var.health_checks : key => check.endpoint if check.endpoint == null ? false : check.endpoint.private != null }
  health_check_source_ids = { for label, source in aws_cloudcontrolapi_resource.health_check_source : label => element(split("/", source.id), -1) }

  cidr_locations = merge([
    for collection_key, collection in var.cidr_collections : {
      for location, cidr_blocks in collection.locations : "${collection_key}/${location}" => {
        collection  = collection_key
        location    = location
        cidr_blocks = cidr_blocks
      }
    }
  ]...)

  health_check_ids = merge(
    { for key, check in aws_route53_health_check.this : key => check.id },
    { for key, check in aws_route53_health_check.calculated : key => check.id },
    { for key, check in aws_cloudcontrolapi_resource.private_health_check : key => check.id },
  )

  alarm_keys = concat(
    [for key in keys(var.health_checks) : "${key}_unhealthy"],
    var.dnssec.create ? ["dnssec_internal_failure", "dnssec_key_needs_action"] : [],
    var.type == "public" ? ["dns_queries"] : [],
  )

  private_alarm_keys = [for key in keys(local.private_checks) : "${key}_unhealthy"]

  alarm_metrics = merge(
    {
      for key in keys(var.health_checks) : "${key}_unhealthy" => {
        metric_name         = "HealthCheckStatus"
        dimensions          = { HealthCheckId = local.health_check_ids[key] }
        statistic           = "Minimum"
        period              = 60
        comparison_operator = "LessThanThreshold"
        default             = 1
        missing             = "breaching"
        text                = "Health check ${key} of ${var.domain_name} is unhealthy, so Route 53 stops sending traffic to its records. Look at the last failure reason of the health check in the Route 53 console, then at the endpoint."
      }
    },
    {
      dnssec_internal_failure = {
        metric_name         = "DNSSECInternalFailure"
        dimensions          = { HostedZoneId = local.zone_id }
        statistic           = "Sum"
        period              = 14400
        comparison_operator = "GreaterThanOrEqualToThreshold"
        default             = 1
        missing             = "notBreaching"
        text                = "DNSSEC of ${var.domain_name} has an internal failure, and resolvers may refuse the domain soon. Look at the DNSSEC tab of the zone, and at the state and policy of the signing key."
      }
      dnssec_key_needs_action = {
        metric_name         = "DNSSECKeySigningKeysNeedingAction"
        dimensions          = { HostedZoneId = local.zone_id }
        statistic           = "Sum"
        period              = 14400
        comparison_operator = "GreaterThanOrEqualToThreshold"
        default             = 1
        missing             = "notBreaching"
        text                = "Route 53 cannot use a signing key of ${var.domain_name}. Turn the KMS key on again, or give dnssec-route53.amazonaws.com its rights back, before the signatures end."
      }
      dns_queries = {
        metric_name         = "DNSQueries"
        dimensions          = { HostedZoneId = local.zone_id }
        statistic           = "Sum"
        period              = 300
        comparison_operator = "GreaterThanThreshold"
        default             = null
        missing             = "notBreaching"
        text                = "More DNS queries than expected for ${var.domain_name} in 5 minutes. Look at the query logs, and check for records with a very short TTL."
      }
    },
  )

  thresholds = merge({ for key, alarm in local.alarm_metrics : key => alarm.default if alarm.default != null }, var.alarms.thresholds)

  alarms = {
    for key, alarm in local.alarm_metrics : key => {
      description         = alarm.text
      namespace           = "AWS/Route53"
      metric_name         = alarm.metric_name
      dimensions          = alarm.dimensions
      statistic           = alarm.statistic
      period              = alarm.period
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      comparison_operator = alarm.comparison_operator
      threshold           = local.thresholds[key]
      treat_missing_data  = alarm.missing
    } if var.alarms.create && contains(local.alarm_keys, key) && contains(keys(local.thresholds), key) && !contains(var.alarms.disabled, key)
  }
}
