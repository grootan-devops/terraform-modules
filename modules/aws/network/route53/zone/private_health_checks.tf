resource "terraform_data" "health_check_source" {
  for_each = var.health_check_sources

  input = {
    subnet_ids         = each.value.subnet_ids
    security_group_ids = each.value.security_group_ids
  }
}

resource "aws_cloudcontrolapi_resource" "health_check_source" {
  for_each = var.health_check_sources

  type_name = "AWS::Route53::HealthCheckSource"

  desired_state = jsonencode({
    HealthCheckSourceConfig = {
      VpcId = data.aws_subnet.source["${each.key}/0"].vpc_id
      SubnetConfigurationList = [for index, subnet_id in each.value.subnet_ids : {
        SubnetId            = subnet_id
        AvailabilityZoneId  = data.aws_subnet.source["${each.key}/${index}"].availability_zone_id
        SecurityGroupIdList = sort(each.value.security_group_ids)
      }]
    }
    Tags = [for key, value in merge(local.tags, { Name = "${local.rendered_name}-${each.key}" }) : { Key = key, Value = value }]
  })

  lifecycle {
    create_before_destroy = true
    replace_triggered_by  = [terraform_data.health_check_source[each.key]]

    precondition {
      condition     = length(each.value.subnet_ids) == (data.aws_region.current.region == "us-west-1" ? 2 : 3)
      error_message = "health_check_sources[\"${each.key}\"].subnet_ids has ${length(each.value.subnet_ids)} subnets. AWS needs exactly 3, and exactly 2 in us-west-1."
    }

    precondition {
      condition     = length(distinct([for index in range(length(each.value.subnet_ids)) : data.aws_subnet.source["${each.key}/${index}"].availability_zone_id])) == length(each.value.subnet_ids)
      error_message = "health_check_sources[\"${each.key}\"].subnet_ids must each be in another Availability Zone."
    }

    precondition {
      condition     = length(distinct([for index in range(length(each.value.subnet_ids)) : data.aws_subnet.source["${each.key}/${index}"].vpc_id])) == 1
      error_message = "health_check_sources[\"${each.key}\"].subnet_ids must all be in the same VPC."
    }
  }
}

resource "terraform_data" "private_health_check" {
  for_each = local.private_checks

  input = {
    protocol         = each.value.protocol
    search           = each.value.search_string != null
    interval_seconds = each.value.interval_seconds
    measure_latency  = each.value.measure_latency
    by_address       = each.value.ip_address != null
  }
}

resource "aws_cloudcontrolapi_resource" "private_health_check" {
  for_each = local.private_checks

  type_name = "AWS::Route53::HealthCheck"

  desired_state = jsonencode({
    HealthCheckConfig = merge(
      {
        EndpointType        = "PRIVATE"
        HealthCheckSourceId = each.value.private.source == null ? each.value.private.source_id : local.health_check_source_ids[each.value.private.source]
        Type                = "${each.value.protocol}${each.value.search_string == null ? "" : "_STR_MATCH"}"
        Port                = coalesce(each.value.port, each.value.protocol == "HTTP" ? 80 : 443)
        RequestInterval     = each.value.interval_seconds
        FailureThreshold    = each.value.failure_threshold
        MeasureLatency      = each.value.measure_latency
        Inverted            = var.health_checks[each.key].inverted
        EnableSNI           = each.value.protocol == "HTTPS" && each.value.domain_name != null
      },
      each.value.domain_name == null ? {} : { FullyQualifiedDomainName = each.value.domain_name },
      each.value.ip_address == null ? {} : { IPAddress = each.value.ip_address },
      each.value.protocol == "TCP" ? {} : { ResourcePath = each.value.path },
      each.value.search_string == null ? {} : { SearchString = each.value.search_string },
    )
    HealthCheckTags = [for key, value in merge(local.tags, { Name = "${local.rendered_name}-${each.key}" }) : { Key = key, Value = value }]
  })

  lifecycle {
    create_before_destroy = true
    replace_triggered_by  = [terraform_data.private_health_check[each.key]]
  }
}
