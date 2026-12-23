locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  subnet_ids = var.vpc == null ? {} : var.vpc.subnet_ids

  routes = merge(
    {
      for pair in setproduct(keys(var.routes), keys(local.subnet_ids)) : "${pair[0]}/${pair[1]}" => {
        route  = pair[0]
        subnet = pair[1]
      }
    },
    {
      for key in keys(var.routes) : key => {
        route  = key
        subnet = null
      } if var.transit_gateway != null
    },
  )

  possible_alarms = {
    idp_certificate_expiry = {
      applies   = var.authentication.saml != null
      problem   = "The signing certificate of the login provider of ${local.rendered_name} expires soon, and then nobody can sign in. Download new metadata from the login provider and update the IAM SAML provider."
      metric    = "IdpCertDaysToExpiry"
      statistic = "Minimum"
      operator  = "LessThanThreshold"
      threshold = 30
      period    = 86400
    }
    crl_expiry = {
      applies   = var.authentication.certificate != null
      problem   = "The certificate revocation list of ${local.rendered_name} expires soon, and then nobody can connect. Generate a new list and import it."
      metric    = "CrlDaysToExpiry"
      statistic = "Minimum"
      operator  = "LessThanThreshold"
      threshold = 14
      period    = 86400
    }
    authentication_failures = {
      applies   = true
      problem   = "Many sign-ins to ${local.rendered_name} fail. Read the connection logs for the names and addresses, and check the login provider."
      metric    = "AuthenticationFailures"
      statistic = "Sum"
      operator  = "GreaterThanOrEqualToThreshold"
      threshold = null
      period    = 300
    }
    active_connections = {
      applies   = true
      problem   = "${local.rendered_name} has more connections than expected, and AWS charges for each one. Check who is connected."
      metric    = "ActiveConnectionsCount"
      statistic = "Maximum"
      operator  = "GreaterThanOrEqualToThreshold"
      threshold = null
      period    = 300
    }
  }

  metric_alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = "${alarm.problem} Threshold: ${lookup(var.alarms.thresholds, key, alarm.threshold)}."
      comparison_operator = alarm.operator
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      evaluation_periods  = 1
      treat_missing_data  = "notBreaching"
      namespace           = "AWS/ClientVPN"
      metric_name         = alarm.metric
      dimensions          = { Endpoint = aws_ec2_client_vpn_endpoint.this.id }
      statistic           = alarm.statistic
      period              = alarm.period
    } if var.alarms.create && alarm.applies && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }

  client_connect_error_metrics = {
    timeouts  = "ClientConnectHandlerTimeouts"
    responses = "ClientConnectHandlerInvalidResponses"
    execution = "ClientConnectHandlerOtherExecutionErrors"
    throttles = "ClientConnectHandlerThrottlingErrors"
    service   = "ClientConnectHandlerFailedServiceErrors"
  }

  client_connect_alarms = {
    for key in ["client_connect_errors"] : key => {
      description         = "The client connect function of ${local.rendered_name} fails, and AWS then refuses the connection. Read the logs of the function. Threshold: ${lookup(var.alarms.thresholds, key, 1)}."
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, 1)
      evaluation_periods  = 1
      treat_missing_data  = "notBreaching"
      metric_queries = merge(
        {
          for id, metric in local.client_connect_error_metrics : id => {
            namespace   = "AWS/ClientVPN"
            metric_name = metric
            dimensions  = { Endpoint = aws_ec2_client_vpn_endpoint.this.id }
            stat        = "Sum"
            period      = 300
          }
        },
        {
          errors = {
            expression  = join(" + ", [for id in keys(local.client_connect_error_metrics) : "FILL(${id}, 0)"])
            label       = "client connect errors"
            return_data = true
          }
        },
      )
    } if var.alarms.create && var.client_connect != null && !contains(var.alarms.disabled, key)
  }
}
