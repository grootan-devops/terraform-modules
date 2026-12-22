locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  flow_logs_prefix = coalesce(var.flow_logs.s3_prefix, local.rendered_name)

  # One endpoint group per listener and Region, keyed "<listener>/<region>". The endpoint ID
  # is the ARN for load balancers and the trailing instance or allocation ID for EC2
  # instances and Elastic IPs (EndpointConfiguration.EndpointId in the API reference).
  endpoint_groups = merge([
    for lk, l in var.listeners : {
      for region, g in l.endpoint_groups : "${lk}/${region}" => {
        listener                = lk
        region                  = region
        health_check            = g.health_check
        traffic_dial_percentage = g.traffic_dial_percentage
        port_overrides          = g.port_overrides
        endpoints = {
          for ek, e in g.endpoints : ek => merge(e, {
            account     = split(":", e.arn)[4]
            endpoint_id = strcontains(e.arn, ":loadbalancer/") ? e.arn : split("/", e.arn)[1]
          })
        }
      }
    }
  ]...)

  flow_logs_bucket_policy_json = var.flow_logs.enabled ? jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AWSLogDeliveryWrite"
        Effect    = "Allow"
        Principal = { Service = "delivery.logs.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "arn:${data.aws_partition.current.partition}:s3:::${var.flow_logs.s3_bucket}/${local.flow_logs_prefix}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"
        Condition = {
          StringEquals = {
            "s3:x-amz-acl"      = "bucket-owner-full-control"
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }
        }
      },
      {
        Sid       = "AWSLogDeliveryAclCheck"
        Effect    = "Allow"
        Principal = { Service = "delivery.logs.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = "arn:${data.aws_partition.current.partition}:s3:::${var.flow_logs.s3_bucket}"
        Condition = {
          StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
        }
      },
    ]
  }) : null

  # Global Accelerator publishes metrics in us-west-2 only. The Accelerator dimension is the
  # final part of the accelerator ARN.
  accelerator_id = split("/", aws_globalaccelerator_accelerator.this.arn)[1]

  # Module defaults, not AWS guidance. A caller overrides one by key in alarms.thresholds.
  alarm_thresholds = {
    unhealthy_endpoints       = 1
    no_healthy_endpoints      = 1
    tcp_aga_resets            = 100
    flows_dropped_no_endpoint = 1
  }

  alarm_definitions = merge(
    {
      unhealthy_endpoints = {
        description         = "At least one endpoint is unhealthy. For ALB and NLB endpoints check the target group health in Elastic Load Balancing; for EC2 instance and Elastic IP endpoints check that the health check port answers and that security groups allow the Route 53 health checker ranges."
        metric_name         = "UnhealthyEndpointCount"
        statistic           = "Maximum"
        comparison_operator = "GreaterThanOrEqualToThreshold"
        period              = 60
        evaluation_periods  = 3
      }
      no_healthy_endpoints = {
        description         = "No endpoint is healthy, so Global Accelerator fails open and sends traffic to every endpoint. Restore at least one endpoint (see unhealthy_endpoints), or dial traffic to a healthy Region with traffic_dial_percentage."
        metric_name         = "HealthyEndpointCount"
        statistic           = "Minimum"
        comparison_operator = "LessThanThreshold"
        period              = 60
        evaluation_periods  = 3
      }
      tcp_aga_resets = {
        description         = "Global Accelerator is resetting many client TCP connections. Check endpoint health and capacity, idle timeouts on long-lived connections and connection collisions (port overrides avoid them); see Troubleshooting Global Accelerator TCP reset issues."
        metric_name         = "TCP_AGA_Reset_Count"
        statistic           = "Sum"
        comparison_operator = "GreaterThanOrEqualToThreshold"
        period              = 300
        evaluation_periods  = 1
      }
    },
    var.accelerator.ip_address_type == "DUAL_STACK" ? {
      flows_dropped_no_endpoint = {
        description         = "IPv6 flows are dropped because no dual-stack endpoint is available. Check that every endpoint in the receiving endpoint groups is dual-stack (ALB or NLB with ip_address_type dualstack, or an EC2 instance with an IPv6 address)."
        metric_name         = "Flows_Dropped_No_Endpoint_Found"
        statistic           = "Sum"
        comparison_operator = "GreaterThanOrEqualToThreshold"
        period              = 300
        evaluation_periods  = 1
      }
    } : {},
  )

  alarms = var.alarms.create ? {
    for k, a in local.alarm_definitions : k => merge(a, {
      namespace          = "AWS/GlobalAccelerator"
      dimensions         = { Accelerator = local.accelerator_id }
      threshold          = lookup(var.alarms.thresholds, k, local.alarm_thresholds[k])
      treat_missing_data = "notBreaching"
    }) if !contains(var.alarms.disabled, k)
  } : {}
}
