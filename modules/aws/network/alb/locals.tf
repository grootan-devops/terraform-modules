locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Security group name and description: at most 255 characters each (EC2 CreateSecurityGroup). Standard
  # 12 has no truncation rule for security groups, so var.security_group checks both lengths at plan.
  security_group_name        = "${local.rendered_name}-alb"
  security_group_description = "Application Load Balancer ${local.rendered_name}"

  lb_name_hash = substr(md5(local.rendered_name), 0, 4)
  lb_name      = length(local.rendered_name) > 32 ? "${substr(local.rendered_name, 0, 27)}-${local.lb_name_hash}" : local.rendered_name

  # AWS's recommended TLS 1.3 policy with post-quantum key exchange; the provider default (ELBSecurityPolicy-2016-08) allows TLS 1.0.
  default_ssl_policy = "ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09"

  # Effective per-type settings. Lambda groups take no protocol, port, VPC or protocol version.
  target_groups = {
    for key, tg in var.target_groups : key => {
      is_lambda        = tg.target_type == "lambda"
      protocol_version = tg.target_type == "lambda" ? null : (tg.protocol_version == null ? "HTTP1" : tg.protocol_version)
      ip_address_type  = tg.target_type == "ip" ? (tg.ip_address_type == null ? "ipv4" : tg.ip_address_type) : null
      vpc_id           = tg.target_type == "lambda" ? null : var.network.vpc_id
    }
  }

  # Target group names always end in a hash of the attributes that force replacement. The group uses
  # create_before_destroy, so the replacement needs a name that differs from the group it replaces.
  target_group_names = {
    for key, tg in var.target_groups : key => format(
      "%s-%s",
      substr("${local.rendered_name}-${replace(key, "_", "-")}", 0, 27),
      substr(md5(jsonencode([
        local.rendered_name,
        key,
        tg.target_type,
        tg.protocol,
        tg.port,
        local.target_groups[key].protocol_version,
        local.target_groups[key].ip_address_type,
        local.target_groups[key].vpc_id,
      ])), 0, 4)
    )
  }

  # Health-check defaults from the AWS target-group health-check page
  # (https://docs.aws.amazon.com/elasticloadbalancing/latest/application/target-group-health-checks.html):
  # 30 s interval and 5 s timeout for instance and ip targets, 35 s and 30 s for Lambda, healthy
  # threshold 5, unhealthy threshold 2, matcher 200 (12 for gRPC). The CreateTargetGroup API reference
  # disagrees (timeout 6 s for HTTP and 10 s for HTTPS, unhealthy threshold 5 for Lambda), so every
  # value is set explicitly here and AWS never applies its own default. Lambda health checks are off
  # unless enabled. The protocol defaults to the target group's protocol (the AWS default is HTTP).
  health_checks = {
    for key, tg in var.target_groups : key => {
      enabled             = tg.health_check.enabled == null ? tg.target_type != "lambda" : tg.health_check.enabled
      protocol            = tg.target_type == "lambda" ? null : (tg.health_check.protocol == null ? tg.protocol : tg.health_check.protocol)
      port                = tg.target_type == "lambda" ? null : (tg.health_check.port == null ? "traffic-port" : tg.health_check.port)
      path                = tg.target_type == "lambda" ? null : (tg.health_check.path != null ? tg.health_check.path : local.target_groups[key].protocol_version == "GRPC" ? "/AWS.ALB/healthcheck" : "/")
      matcher             = tg.health_check.matcher != null ? tg.health_check.matcher : local.target_groups[key].protocol_version == "GRPC" ? "12" : "200"
      interval            = tg.health_check.interval != null ? tg.health_check.interval : tg.target_type == "lambda" ? 35 : 30
      timeout             = tg.health_check.timeout != null ? tg.health_check.timeout : tg.target_type == "lambda" ? 30 : 5
      healthy_threshold   = tg.health_check.healthy_threshold
      unhealthy_threshold = tg.health_check.unhealthy_threshold
    }
  }

  targets = {
    for item in flatten([
      for tg_key, tg in var.target_groups : [
        for key, target in tg.targets : {
          key               = "${tg_key}/${key}"
          target_group_key  = tg_key
          target_type       = tg.target_type
          target_id         = target.target_id
          port              = target.port
          availability_zone = target.availability_zone
        }
      ]
    ]) : item.key => item
  }

  # A Lambda target ARN may carry an alias or version; the permission is granted on that qualifier.
  lambda_targets = {
    for key, target in local.targets : key => {
      target_group_key = target.target_group_key
      function_arn     = join(":", slice(split(":", target.target_id), 0, 7))
      qualifier        = length(split(":", target.target_id)) > 7 ? split(":", target.target_id)[7] : null
    } if target.target_type == "lambda"
  }

  # Existing groups come through the data source, so its default-group and VPC checks run first.
  security_group_ids = concat(aws_security_group.this[*].id, [for group in data.aws_security_group.existing : group.id])

  # Every action keyed by listener (default action) or listener/rule.
  actions = merge(
    { for key, listener in var.listeners : key => listener.default_action },
    {
      for item in flatten([
        for listener_key, listener in var.listeners : [
          for rule_key, rule in listener.rules : { key = "${listener_key}/${rule_key}", action = rule.action }
        ]
      ]) : item.key => item.action
    }
  )

  # Each action becomes an optional authenticate step (order 1) followed by its terminal step.
  action_steps = {
    for key, action in local.actions : key => concat(
      action.authenticate_cognito == null ? [] : [{
        order                = 1
        type                 = "authenticate-cognito"
        authenticate_cognito = action.authenticate_cognito
        forward              = null
        redirect             = null
        fixed_response       = null
      }],
      [{
        order                = action.authenticate_cognito == null ? 1 : 2
        type                 = action.forward != null ? "forward" : action.redirect != null ? "redirect" : "fixed-response"
        authenticate_cognito = null
        forward              = action.forward
        redirect             = action.redirect
        fixed_response       = action.fixed_response
      }]
    )
  }

  listener_rules = {
    for item in flatten([
      for listener_key, listener in var.listeners : [
        for rule_key, rule in listener.rules : merge(rule, {
          key          = "${listener_key}/${rule_key}"
          listener_key = listener_key
        })
      ]
    ]) : item.key => item
  }

  listener_certificates = {
    for item in flatten([
      for listener_key, listener in var.listeners : [
        for certificate_key, certificate_arn in listener.additional_certificate_arns : {
          key             = "${listener_key}/${certificate_key}"
          listener_key    = listener_key
          certificate_arn = certificate_arn
        }
      ]
    ]) : item.key => item
  }

  has_authenticate = anytrue([for action in values(local.actions) : action.authenticate_cognito != null])

  # Every alarm the configuration supports, with its default threshold. Built from inputs only, so
  # the alarms validation can check thresholds and disabled keys against it.
  alarm_catalog = merge(
    {
      elb_5xx = {
        metric_name         = "HTTPCode_ELB_5XX_Count"
        statistic           = "Sum"
        extended_statistic  = null
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = 10
        target_group_key    = null
        description         = "The load balancer itself returned 5XX responses (no healthy target, target refused or timed out, or capacity). Check UnHealthyHostCount, target security group and health-check rules, and the error_reason field in the access logs."
      }
      target_5xx = {
        metric_name         = "HTTPCode_Target_5XX_Count"
        statistic           = "Sum"
        extended_statistic  = null
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = 20
        target_group_key    = null
        description         = "Targets returned 5XX responses. Check the application logs and recent deployments of the services behind this load balancer."
      }
      rejected_connections = {
        metric_name         = "RejectedConnectionCount"
        statistic           = "Sum"
        extended_statistic  = null
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = 1
        target_group_key    = null
        description         = "The load balancer rejected connections because it reached its connection limit. Check traffic volume and client keep-alive behaviour; contact AWS support if the load is expected."
      }
      target_connection_errors = {
        metric_name         = "TargetConnectionErrorCount"
        statistic           = "Sum"
        extended_statistic  = null
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = 10
        target_group_key    = null
        description         = "The load balancer could not connect to targets. Check that the load balancer security group egress and the target security group ingress allow the target port, and that targets are listening."
      }
    },
    local.has_authenticate ? {
      auth_errors = {
        metric_name         = "ELBAuthError"
        statistic           = "Sum"
        extended_statistic  = null
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = 1
        target_group_key    = null
        description         = "User authentication could not complete (misconfigured authenticate action or the identity provider is unreachable). Check the Cognito user pool, client and domain, egress to the IdP, and error_reason in the access logs."
      }
    } : {},
    {
      for key, health_check in local.health_checks : "unhealthy_hosts__${key}" => {
        metric_name         = "UnHealthyHostCount"
        statistic           = "Maximum"
        extended_statistic  = null
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = 1
        target_group_key    = key
        description         = "Target group ${key} has unhealthy targets. Check the targets' health-check endpoint, the health-check settings and the security group rules between the load balancer and the targets."
      } if health_check.enabled
    },
    {
      for key in keys(var.target_groups) : "target_response_time__${key}" => {
        metric_name         = "TargetResponseTime"
        statistic           = null
        extended_statistic  = "p95"
        comparison_operator = "GreaterThanThreshold"
        threshold           = 5
        target_group_key    = key
        description         = "p95 response time of target group ${key} is above the threshold in seconds. Check target CPU and memory, downstream dependencies and scaling."
      }
    },
    {
      for key, tg in var.target_groups : "lambda_user_errors__${key}" => {
        metric_name         = "LambdaUserError"
        statistic           = "Sum"
        extended_statistic  = null
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = 1
        target_group_key    = key
        description         = "Requests to the Lambda function of target group ${key} failed because of the function: missing invoke permission, malformed response JSON or a request or response over 1 MB. Check the function logs and error_reason in the access logs."
      } if tg.target_type == "lambda"
    },
    {
      for key, tg in var.target_groups : "lambda_internal_errors__${key}" => {
        metric_name         = "LambdaInternalError"
        statistic           = "Sum"
        extended_statistic  = null
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = 1
        target_group_key    = key
        description         = "Requests to the Lambda function of target group ${key} failed inside Elastic Load Balancing or Lambda. Check error_reason in the access logs and the AWS Health Dashboard."
      } if tg.target_type == "lambda"
    }
  )

  alarms = var.alarms.create ? {
    for key, alarm in local.alarm_catalog : key => {
      description         = alarm.description
      namespace           = "AWS/ApplicationELB"
      metric_name         = alarm.metric_name
      statistic           = alarm.statistic
      extended_statistic  = alarm.extended_statistic
      comparison_operator = alarm.comparison_operator
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      period              = 60
      evaluation_periods  = 5
      datapoints_to_alarm = 3
      treat_missing_data  = "notBreaching"
      dimensions = alarm.target_group_key == null ? {
        LoadBalancer = aws_lb.this.arn_suffix
        } : {
        LoadBalancer = aws_lb.this.arn_suffix
        TargetGroup  = aws_lb_target_group.this[alarm.target_group_key].arn_suffix
      }
    } if !contains(var.alarms.disabled, key)
  } : {}

  # Log delivery statement for the caller's bucket policy. It covers the access-log path, plus the
  # connection and health-check log paths that use the same bucket.
  log_destinations = [
    for logs in [var.access_logs, var.connection_logs, var.health_check_logs] : logs
    if logs.enabled && logs.bucket == var.access_logs.bucket
  ]

  access_logs_bucket_policy_json = var.access_logs.enabled ? jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowElbLogDelivery"
      Effect    = "Allow"
      Principal = { Service = "logdelivery.elasticloadbalancing.amazonaws.com" }
      Action    = "s3:PutObject"
      Resource = sort(distinct([
        for logs in local.log_destinations :
        "arn:${data.aws_partition.current.partition}:s3:::${logs.bucket}/${logs.prefix == null ? "" : "${logs.prefix}/"}AWSLogs/${data.aws_caller_identity.current.account_id}/*"
      ]))
    }]
  }) : null
}
