locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  service_names = {
    for key, endpoint in var.endpoints : key => endpoint.service != null ? "com.amazonaws.${endpoint.service_region != null ? endpoint.service_region : data.aws_region.current.region}.${endpoint.service}" : endpoint.service_name
    if contains(["Interface", "GatewayLoadBalancer"], endpoint.type)
  }

  private_dns_enabled = {
    for key, endpoint in var.endpoints : key => (
      endpoint.type == "GatewayLoadBalancer" ? null :
      endpoint.private_dns.enabled != null ? endpoint.private_dns.enabled :
      endpoint.type == "Interface" ? try(length(data.aws_vpc_endpoint_service.this[key].private_dns_name) > 0, false) : false
    )
  }

  dns_options = {
    for key, endpoint in var.endpoints : key => {
      record_ip_type = endpoint.dns_record_ip_type
      inbound_only = (
        endpoint.type == "Interface" && can(regex("\\.s3(-fips)?$", lookup(local.service_names, key, "none"))) && local.private_dns_enabled[key] == true
        ? (endpoint.private_dns.inbound_only != null ? endpoint.private_dns.inbound_only : endpoint.service_region == null)
        : null
      )
      preference = (
        contains(["Resource", "ServiceNetwork"], endpoint.type) && endpoint.private_dns.enabled == true
        ? (endpoint.private_dns.preference != null ? endpoint.private_dns.preference : "VERIFIED_DOMAINS_ONLY")
        : null
      )
      domains = endpoint.private_dns.domains
    }
  }

  principal_condition_key = length(var.organization_ids) == 0 ? "aws:PrincipalAccount" : "aws:PrincipalOrgID"
  resource_condition_key  = length(var.organization_ids) == 0 ? "aws:ResourceAccount" : "aws:ResourceOrgID"
  own_identifier          = length(var.organization_ids) == 0 ? [data.aws_caller_identity.current.account_id] : sort(var.organization_ids)

  anonymous_caller_services = "\\.(execute-api|appsync-api|cognito-idp|cognito-identity)(-fips)?$"
  federated_caller_services = "\\.sts(-fips)?$"

  default_policies = {
    for key, service_name in local.service_names : key => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [{
          Sid       = "AllowOwnPrincipals"
          Effect    = "Allow"
          Principal = "*"
          Action    = "*"
          Resource  = "*"
          Condition = { StringEquals = { (local.principal_condition_key) = local.own_identifier } }
        }],
        [for statement in can(regex(local.federated_caller_services, service_name)) ? ["federated"] : [] : {
          Sid       = "AllowFederatedCallersForOwnRoles"
          Effect    = "Allow"
          Principal = "*"
          Action    = ["sts:AssumeRoleWithSAML", "sts:AssumeRoleWithWebIdentity"]
          Resource  = "*"
          Condition = { StringEquals = { (local.resource_condition_key) = local.own_identifier } }
        }],
      )
    })
  }

  policies = {
    for key, endpoint in var.endpoints : key => (
      endpoint.type != "Interface" ? null :
      endpoint.policy != null ? endpoint.policy :
      endpoint.default_policy && data.aws_vpc_endpoint_service.this[key].vpc_endpoint_policy_supported && !can(regex(local.anonymous_caller_services, local.service_names[key])) ? local.default_policies[key] : null
    )
  }

  module_security_group = length(var.security_group.ids) == 0 && anytrue(concat(
    [for endpoint in values(var.endpoints) : contains(["Interface", "ServiceNetwork"], endpoint.type) && length(endpoint.security_group_ids) == 0],
    [for endpoint in values(var.opensearch_endpoints) : length(endpoint.security_group_ids) == 0],
  ))

  notification_endpoints = var.notifications == null ? [] : [
    for key, endpoint in var.endpoints : key if contains(["Interface", "GatewayLoadBalancer"], endpoint.type)
  ]

  privatelink_keys = [for key, endpoint in var.endpoints : key if contains(["Interface", "GatewayLoadBalancer"], endpoint.type)]
  lattice_keys     = [for key, endpoint in var.endpoints : key if contains(["Resource", "ServiceNetwork"], endpoint.type)]

  privatelink_dimensions = {
    for key in local.privatelink_keys : key => tomap({
      "Endpoint Type"   = var.endpoints[key].type
      "Service Name"    = local.service_names[key]
      "VPC Endpoint Id" = aws_vpc_endpoint.this[key].id
      "VPC Id"          = var.vpc_id
    })
  }

  possible_alarms = merge(
    {
      for key in local.privatelink_keys : "${key}_packets_dropped" => {
        problem    = "Endpoint ${key} of ${local.rendered_name} drops packets. Check that the endpoint service and its targets are healthy."
        namespace  = "AWS/PrivateLinkEndpoints"
        metric     = "PacketsDropped"
        dimensions = local.privatelink_dimensions[key]
        threshold  = 1
        periods    = 3
      }
    },
    {
      for key in local.privatelink_keys : "${key}_rst_packets_received" => {
        problem    = "Endpoint ${key} of ${local.rendered_name} receives more connection resets than expected. Check the targets and the idle timeouts of the endpoint service."
        namespace  = "AWS/PrivateLinkEndpoints"
        metric     = "RstPacketsReceived"
        dimensions = local.privatelink_dimensions[key]
        threshold  = null
        periods    = 3
      }
    },
    {
      for key in local.lattice_keys : "${key}_packets_dropped" => {
        problem    = "Endpoint ${key} of ${local.rendered_name} drops packets on the way to the resource. Check the resource gateway and the resource."
        namespace  = "AWS/VpcLattice"
        metric     = "PacketsDropped"
        dimensions = tomap({ "VPC Endpoint Id" = aws_vpc_endpoint.this[key].id })
        threshold  = 1
        periods    = 3
      }
    },
  )

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = "${alarm.problem} Threshold: ${lookup(var.alarms.thresholds, key, alarm.threshold)}."
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      evaluation_periods  = alarm.periods
      datapoints_to_alarm = alarm.periods
      treat_missing_data  = "notBreaching"
      namespace           = alarm.namespace
      metric_name         = alarm.metric
      dimensions          = alarm.dimensions
      statistic           = "Sum"
      period              = 300
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }
}

locals {
  opensearch_kinds = { for label, endpoint in var.opensearch_endpoints : label => split(":", endpoint.arn)[2] }

  data_endpoints = merge(
    { for label, endpoint in var.opensearch_endpoints : label => { subnet_ids = endpoint.subnet_ids, security_group_ids = endpoint.security_group_ids } },
    { for label, endpoint in var.redshift_endpoints : label => { subnet_ids = endpoint.subnet_ids, security_group_ids = endpoint.security_group_ids } },
  )
  data_endpoint_subnets = { for label, endpoint in local.data_endpoints : label => endpoint.subnet_ids != null ? endpoint.subnet_ids : var.subnet_ids }
  data_endpoint_groups = {
    for label, endpoint in local.data_endpoints : label => (
      length(endpoint.security_group_ids) > 0 ? values(endpoint.security_group_ids) :
      length(var.security_group.ids) > 0 ? values(var.security_group.ids) :
      [module.security_group[0].id]
    )
  }

  redshift_endpoint_names = { for label in keys(var.redshift_endpoints) : label => length("${local.rendered_name}-${label}") <= 30 ? "${local.rendered_name}-${label}" : "${trimsuffix(substr("${local.rendered_name}-${label}", 0, 23), "-")}-${substr(md5("${local.rendered_name}-${label}"), 0, 6)}" }
}
