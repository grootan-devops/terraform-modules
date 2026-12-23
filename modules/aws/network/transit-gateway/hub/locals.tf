locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  attachment_ids = {
    for key, attachment in var.attachments : key => (
      !attachment.accept ? attachment.id :
      attachment.type == "peering" ? aws_ec2_transit_gateway_peering_attachment_accepter.this[key].id :
      aws_ec2_transit_gateway_vpc_attachment_accepter.this[key].id
    )
  }

  propagations = merge([
    for key, attachment in var.attachments : {
      for route_table in attachment.propagate_to : "${key}/${route_table}" => { attachment = key, route_table = route_table }
    }
  ]...)

  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region

  log_group_name = "/aws/transit-gateway/${local.rendered_name}/flow-logs"
  log_group_arn  = "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.log_group_name}"
  flow_log_arn   = "arn:${local.partition}:ec2:${local.region}:${local.account_id}:vpc-flow-log/*"

  flow_logs_statements = {
    Write = {
      actions   = ["logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"]
      resources = [local.log_group_arn, "${local.log_group_arn}:*"]
    }
    List = {
      actions   = ["logs:DescribeLogGroups"]
      resources = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:*"]
    }
  }

  alarm_settings = {
    packets_dropped_no_route = {
      metric_name = "PacketDropCountNoRoute"
      description = "Transit gateway ${local.rendered_name} drops packets without a route. Look for a missing route, propagation or route table of an attachment."
    }
    packets_dropped_blackhole = {
      metric_name = "PacketDropCountBlackhole"
      description = "Transit gateway ${local.rendered_name} drops packets on a blackhole route. Look for a route to a deleted attachment, or for somebody who uses a blocked network."
    }
    packets_dropped_ttl_expired = {
      metric_name = "PacketDropCountTTLExpired"
      description = "Transit gateway ${local.rendered_name} drops packets that were on the way too long. Look for two route tables that send the same traffic back and forth."
    }
    bytes_in = {
      metric_name = "BytesIn"
      description = "Transit gateway ${local.rendered_name} gets more traffic than expected. Every GB costs money. Look for the attachment with the most traffic."
    }
  }

  alarms = {
    for key, setting in local.alarm_settings : key => {
      description         = setting.description
      namespace           = "AWS/TransitGateway"
      metric_name         = setting.metric_name
      dimensions          = { TransitGateway = aws_ec2_transit_gateway.this.id }
      statistic           = "Sum"
      period              = 300
      evaluation_periods  = 3
      datapoints_to_alarm = 3
      comparison_operator = "GreaterThanThreshold"
      threshold           = var.alarms.thresholds[key]
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && contains(keys(var.alarms.thresholds), key) && !contains(var.alarms.disabled, key)
  }
}
