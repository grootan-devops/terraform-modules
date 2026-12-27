locals {
  rendered_name      = "${var.application}-${var.environment}-${var.name}"
  load_balancer_name = length(local.rendered_name) > 32 ? "${trimsuffix(substr(local.rendered_name, 0, 27), "-")}-${substr(md5(local.rendered_name), 0, 4)}" : local.rendered_name

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  application = var.application_options != null ? var.application_options : {
    idle_timeout_seconds = 60
    keep_alive_seconds   = 3600
    http2                = true
    drop_invalid_headers = true
    desync_mode          = "defensive"
    preserve_host_header = false
    forwarded_for        = "append"
    forwarded_for_port   = false
    tls_headers          = false
    allow_when_waf_fails = false
    ipam_pool_id         = null
  }

  network = var.network_options != null ? var.network_options : {
    zone_affinity              = "any_availability_zone"
    check_private_link_traffic = true
    extra_ips_per_subnet       = 0
    ipv6_source_nat            = false
  }

  target_group_settings = {
    for key, group in var.target_groups : key => {
      port             = var.type == "gateway" ? 6081 : group.port
      protocol         = var.type == "gateway" ? "GENEVE" : group.target_type == "lambda" ? null : coalesce(group.protocol, var.type == "application" ? "HTTP" : "TCP")
      protocol_version = var.type == "application" && group.target_type != "lambda" ? coalesce(group.protocol_version, "HTTP1") : null
      ip_type          = contains(["ip", "instance"], group.target_type) ? coalesce(group.ip_type, "ipv4") : null
      vpc_id           = group.target_type == "lambda" ? null : group.vpc_id == null ? var.vpc_id : group.vpc_id
      health_protocol  = group.target_type == "lambda" ? null : group.health_check.protocol != null ? group.health_check.protocol : var.type == "application" ? coalesce(group.protocol, "HTTP") : group.target_type == "alb" ? "HTTP" : "TCP"
    }
  }

  target_groups = {
    for key, group in var.target_groups : key => merge(group, local.target_group_settings[key], {
      name = "${trimsuffix(substr("${local.rendered_name}-${replace(key, "_", "-")}", 0, 27), "-")}-${substr(md5(jsonencode([local.rendered_name, key, group.target_type, local.target_group_settings[key]])), 0, 4)}"
      health = {
        enabled   = group.health_check.enabled == null ? group.target_type != "lambda" || group.health_path != null : group.health_check.enabled
        protocol  = local.target_group_settings[key].health_protocol
        port      = group.target_type == "lambda" ? null : group.health_check.port
        path      = local.target_group_settings[key].health_protocol == "TCP" ? null : group.health_path != null ? group.health_path : group.protocol_version == "GRPC" ? "/AWS.ALB/healthcheck" : "/"
        matcher   = local.target_group_settings[key].health_protocol == "TCP" ? null : coalesce(group.health_check.status_codes, group.protocol_version == "GRPC" ? "12" : var.type == "application" ? "200" : "200-399")
        interval  = coalesce(group.health_check.interval_seconds, group.target_type == "lambda" ? 35 : 30)
        timeout   = coalesce(group.health_check.timeout_seconds, group.target_type == "lambda" ? 30 : var.type != "network" ? 5 : local.target_group_settings[key].health_protocol == "HTTP" ? 6 : 10)
        healthy   = group.health_check.healthy_threshold
        unhealthy = group.health_check.unhealthy_threshold
      }
    })
  }

  targets = merge([
    for group_key, group in var.target_groups : {
      for key, target in group.targets : "${group_key}/${key}" => merge(target, { group = group_key, target_type = group.target_type })
    }
  ]...)

  listener_protocols    = { for key, listener in var.listeners : key => var.type == "gateway" ? null : coalesce(listener.protocol, var.type == "application" ? "HTTPS" : "TCP") }
  listener_encrypted    = { for key, protocol in local.listener_protocols : key => contains(["HTTPS", "TLS"], coalesce(protocol, "-")) }
  https_ports           = [for key, listener in var.listeners : listener.port if local.listener_protocols[key] == "HTTPS"]
  redirects_http        = var.type == "application" && var.redirect_http && length(local.https_ports) > 0 && !contains([for listener in values(var.listeners) : listener.port], 80)
  listener_certificates = merge([for key, listener in var.listeners : { for label, arn in listener.more_certificate_arns : "${key}/${label}" => { listener = key, certificate_arn = arn } }]...)
  response_headers      = { for key, listener in var.listeners : key => listener.response_headers }

  listener_arns = { for key, listener in merge(aws_lb_listener.this, aws_lb_listener.ecs_release) : key => listener.arn }

  rules = merge([
    for listener_key, listener in var.listeners : {
      for key, rule in listener.rules : "${listener_key}/${key}" => merge(rule, { listener = listener_key })
    }
  ]...)

  actions = merge(
    { for key, listener in var.listeners : key => {
      forward_to = listener.forward_to, forward_weights = listener.forward_weights, sticky_seconds = listener.sticky_seconds
      redirect   = listener.redirect, response = listener.response, login = listener.login, jwt = listener.jwt
    } },
    { for key, rule in local.rules : key => {
      forward_to = rule.forward_to, forward_weights = rule.forward_weights, sticky_seconds = rule.sticky_seconds
      redirect   = rule.redirect, response = rule.response, login = rule.login, jwt = rule.jwt
    } },
  )

  action_steps = {
    for key, action in local.actions : key => concat(
      [for login in action.login[*] : { type = "authenticate-cognito", login = login, jwt = null, forward = [], sticky_seconds = null, redirect = null, response = null }],
      [for jwt in action.jwt[*] : { type = "jwt-validation", login = null, jwt = jwt, forward = [], sticky_seconds = null, redirect = null, response = null }],
      [{
        type           = action.redirect != null ? "redirect" : action.response != null ? "fixed-response" : "forward"
        login          = null
        jwt            = null
        sticky_seconds = action.sticky_seconds
        redirect       = action.redirect
        response       = action.response
        forward = [
          for group, weight in action.forward_weights != null ? action.forward_weights : { for only in action.forward_to[*] : only => 1 } : {
            arn    = startswith(group, "arn:") ? group : aws_lb_target_group.this[group].arn
            weight = weight
          }
        ]
      }],
    )
  }

  trust_store_names = {
    for key in keys(var.trust_stores) : key => "${trimsuffix(substr("${local.rendered_name}-${key}", 0, 27), "-")}-${substr(md5("${local.rendered_name}-${key}"), 0, 4)}"
  }

  revocations = merge([
    for store_key, store in var.trust_stores : { for key, list in store.revocations : "${store_key}/${key}" => merge(list, { trust_store = store_key }) }
  ]...)

  target_group_alarm_types = {
    unhealthy_targets = { metric = "UnHealthyHostCount", statistic = "Maximum", compare = "GreaterThanOrEqualToThreshold", threshold = 1, text = "has targets that fail the health check. Look at the reason in the console, at the health check, and at the security groups between load balancer and targets." }
    slow_responses    = { metric = "TargetResponseTime", statistic = "p95", compare = "GreaterThanThreshold", threshold = 5, text = "answers too slowly: 5 percent of the requests take longer than the threshold in seconds. Look at the load of the targets and at their database." }
    no_healthy_target = { metric = "HealthyHostCount", statistic = "Maximum", compare = "LessThanThreshold", threshold = 1, text = "has no healthy target, so its traffic fails. Check that targets are registered and running." }
  }

  target_group_alarms = { for key, alarm in local.target_group_alarm_types : key => alarm if key == "unhealthy_targets" || (key == "slow_responses") == (var.type == "application") }

  load_balancer_alarms = {
    application = {
      own_errors           = { metric = "HTTPCode_ELB_5XX_Count", threshold = 10, text = "itself answers with 5xx: no healthy target, or the target closed the connection. Look at the unhealthy targets and at error_reason in the access logs." }
      target_errors        = { metric = "HTTPCode_Target_5XX_Count", threshold = 20, text = "gets 5xx from the targets. Look at the logs of the app and at the last deployment." }
      connection_errors    = { metric = "TargetConnectionErrorCount", threshold = 10, text = "cannot connect to targets. Check that the security groups allow the port and that the app listens." }
      rejected_connections = { metric = "RejectedConnectionCount", threshold = 1, text = "refuses connections, because it is at its limit. If the load is expected, use reserved_capacity_units or ask AWS." }
      login_errors         = { metric = "ELBAuthError", threshold = 1, text = "cannot finish logins. Check the user pool, client and domain of login, and that the security group allows HTTPS to the internet." }
    }
    network = {
      no_free_ports     = { metric = "PortAllocationErrorCount", threshold = 1, text = "has no free port for more connections to a target. Add targets, or set network_options.extra_ips_per_subnet." }
      resets            = { metric = "TCP_ELB_Reset_Count", threshold = 100, text = "resets many connections. Look for long idle connections, targets that go away, and changes of security groups." }
      target_tls_errors = { metric = "TargetTLSNegotiationErrorCount", threshold = 10, text = "cannot agree on TLS with its targets. Check their certificate and TLS versions." }
    }
    gateway = {
      rejected_flows  = { metric = "RejectedFlowCount", threshold = 1, text = "refuses new flows, mostly because no appliance is healthy. Look at the appliances." }
      invalid_tunnel  = { metric = "PacketsDroppedCount_InvalidGeneveTunnel", threshold = 1, text = "drops packets of an appliance, because their GENEVE tunnel is wrong. Check the appliance and its MTU of at least 8568." }
      invalid_cookies = { metric = "PacketsDroppedCount_InvalidGwlbFlowCookie", threshold = 1, text = "drops packets of an appliance, because it changed the GENEVE header. It must send it back as it was." }
    }
  }[var.type]

  alarm_namespace = { application = "AWS/ApplicationELB", network = "AWS/NetworkELB", gateway = "AWS/GatewayELB" }[var.type]

  watched_target_groups = var.create_load_balancer ? [for key, group in var.target_groups : key if group.target_type != "alb"] : []

  alarm_keys = concat(
    var.create_load_balancer ? keys(local.load_balancer_alarms) : [],
    flatten([for group in local.watched_target_groups : [for alarm in keys(local.target_group_alarms) : "${group}_${alarm}"]]),
  )

  alarms = !var.alarms.create ? {} : merge(
    {
      for key, alarm in local.load_balancer_alarms : key => {
        description         = "Load balancer ${local.rendered_name} ${alarm.text}"
        namespace           = local.alarm_namespace
        metric_name         = alarm.metric
        dimensions          = { LoadBalancer = aws_lb.this[0].arn_suffix }
        statistic           = "Sum"
        extended_statistic  = null
        period              = 60
        evaluation_periods  = 5
        datapoints_to_alarm = 3
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
        treat_missing_data  = "notBreaching"
      } if var.create_load_balancer && !contains(var.alarms.disabled, key)
    },
    merge([
      for group in local.watched_target_groups : {
        for key, alarm in local.target_group_alarms : "${group}_${key}" => {
          description         = "Target group ${group} of ${local.rendered_name} ${alarm.text}"
          namespace           = local.alarm_namespace
          metric_name         = alarm.metric
          dimensions          = { LoadBalancer = aws_lb.this[0].arn_suffix, TargetGroup = aws_lb_target_group.this[group].arn_suffix }
          statistic           = startswith(alarm.statistic, "p") ? null : alarm.statistic
          extended_statistic  = startswith(alarm.statistic, "p") ? alarm.statistic : null
          period              = 60
          evaluation_periods  = 5
          datapoints_to_alarm = 3
          comparison_operator = alarm.compare
          threshold           = lookup(var.alarms.thresholds, "${group}_${key}", alarm.threshold)
          # A network load balancer sends no number at all when no target is registered.
          treat_missing_data = key == "no_healthy_target" && var.type == "network" ? "breaching" : "notBreaching"
        } if !contains(var.alarms.disabled, "${group}_${key}")
      }
    ]...),
  )
}

locals {
  # Groups that take the settings for sticky visitors and for a healthy zone also when both are off. AWS documents neither for QUIC.
  groups_with_attributes = [for key, group in local.target_groups : key if contains(["instance", "ip"], group.target_type) && !strcontains(coalesce(group.protocol, "-"), "QUIC")]
}
