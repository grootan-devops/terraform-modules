locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # Standard 12: names over 32 characters keep 27 characters, then "-" and 4 MD5 characters.
  lb_name = length(local.rendered_name) > 32 ? "${substr(local.rendered_name, 0, 27)}-${substr(md5(local.rendered_name), 0, 4)}" : local.rendered_name

  # The hash always applies and covers every ForceNew attribute, so a replacement
  # gets a new name and create_before_destroy cannot collide with the old group.
  target_group_names = {
    for k, tg in var.target_groups : k => format(
      "%s-%s",
      substr("${local.rendered_name}-${replace(k, "_", "-")}", 0, 27),
      substr(md5(join("|", [k, tg.protocol, tostring(tg.port), tg.target_type, tg.ip_address_type, var.network.vpc_id])), 0, 4),
    )
  }

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Data sources are keyed by subnet_mappings key or list index, so subnet IDs that
  # are unknown at plan time do not break for_each.
  subnet_mappings   = var.network.subnet_mappings == null ? {} : var.network.subnet_mappings
  subnet_ids_by_key = var.network.subnet_mappings != null ? { for k, m in local.subnet_mappings : k => m.subnet_id } : { for i, id in(var.network.subnet_ids == null ? [] : var.network.subnet_ids) : tostring(i) => id }

  security_group_create = var.security_group.enabled && coalesce(var.security_group.create, true)
  security_group_ids = var.security_group.enabled ? concat(
    [for sg in aws_security_group.this : sg.id],
    var.security_group.additional_ids,
  ) : []
  additional_security_groups = { for i, id in var.security_group.additional_ids : tostring(i) => id }

  # NLB policies with a TLS 1.2 or TLS 1.3 minimum, from the AWS page "Security policies
  # for your Network Load Balancer".
  tls_policies = [
    "ELBSecurityPolicy-TLS13-1-2-2021-06",
    "ELBSecurityPolicy-TLS13-1-2-Ext0-FIPS-2023-04",
    "ELBSecurityPolicy-TLS13-1-2-Ext0-FIPS-PQ-2025-09",
    "ELBSecurityPolicy-TLS13-1-2-Ext0-RFC9151-FIPS-2023-07",
    "ELBSecurityPolicy-TLS13-1-2-Ext1-2021-06",
    "ELBSecurityPolicy-TLS13-1-2-Ext1-FIPS-2023-04",
    "ELBSecurityPolicy-TLS13-1-2-Ext1-FIPS-PQ-2025-09",
    "ELBSecurityPolicy-TLS13-1-2-Ext1-PQ-2025-09",
    "ELBSecurityPolicy-TLS13-1-2-Ext2-2021-06",
    "ELBSecurityPolicy-TLS13-1-2-Ext2-FIPS-2023-04",
    "ELBSecurityPolicy-TLS13-1-2-Ext2-FIPS-PQ-2025-09",
    "ELBSecurityPolicy-TLS13-1-2-Ext2-PQ-2025-09",
    "ELBSecurityPolicy-TLS13-1-2-FIPS-2023-04",
    "ELBSecurityPolicy-TLS13-1-2-FIPS-PQ-2025-09",
    "ELBSecurityPolicy-TLS13-1-2-PQ-2025-09",
    "ELBSecurityPolicy-TLS13-1-2-RFC9151-FIPS-2023-07",
    "ELBSecurityPolicy-TLS13-1-2-RFC9151-INTEROP1-FIPS-2023-07",
    "ELBSecurityPolicy-TLS13-1-2-RFC9151-INTEROP2-FIPS-2023-07",
    "ELBSecurityPolicy-TLS13-1-2-RFC9151-INTEROP3-FIPS-2023-07",
    "ELBSecurityPolicy-TLS13-1-2-RFC9151-INTEROP4-FIPS-2023-07",
    "ELBSecurityPolicy-TLS13-1-2-Res-2021-06",
    "ELBSecurityPolicy-TLS13-1-2-Res-FIPS-2023-04",
    "ELBSecurityPolicy-TLS13-1-2-Res-FIPS-PQ-2025-09",
    "ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09",
    "ELBSecurityPolicy-TLS13-1-3-2021-06",
    "ELBSecurityPolicy-TLS13-1-3-FIPS-2023-04",
    "ELBSecurityPolicy-TLS13-1-3-FIPS-PQ-2025-09",
    "ELBSecurityPolicy-TLS13-1-3-PQ-2025-09",
    "ELBSecurityPolicy-TLS13-1-3-RFC9151-FIPS-2023-07",
  ]
  default_ssl_policy = "ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09"

  # Listener protocol -> target type -> allowed target group protocols, from the AWS page
  # "Target groups for your Network Load Balancers", Routing configuration (QUIC rows omitted).
  listener_target_protocols = {
    TCP     = { instance = ["TCP", "TCP_UDP"], ip = ["TCP", "TCP_UDP"], alb = ["TCP"] }
    TLS     = { instance = ["TCP", "TLS"], ip = ["TCP", "TLS"], alb = [] }
    UDP     = { instance = ["UDP", "TCP_UDP"], ip = ["UDP", "TCP_UDP"], alb = [] }
    TCP_UDP = { instance = ["TCP_UDP"], ip = ["TCP_UDP"], alb = [] }
  }

  listener_certificates = merge([
    for lk, l in var.listeners : { for ck, arn in l.additional_certificate_arns : "${lk}/${ck}" => { listener = lk, certificate_arn = arn } }
  ]...)

  listener_rules = merge([
    for lk, l in var.listeners : { for rk, r in l.rules : "${lk}/${rk}" => merge(r, { listener = lk, rule = rk }) }
  ]...)

  attachments = merge([
    for tk, tg in var.target_groups : { for k, t in tg.targets : "${tk}/${k}" => merge(t, { target_group = tk }) }
  ]...)

  # AWS defaults fill the fields a caller leaves out (the provider default for the DNS
  # failover count is "off"; AWS uses 1).
  target_group_health = {
    for k, tg in var.target_groups : k => {
      dns_count          = coalesce(tg.target_group_health.dns_failover.minimum_healthy_targets_count, "1")
      dns_percentage     = coalesce(tg.target_group_health.dns_failover.minimum_healthy_targets_percentage, "off")
      routing_count      = coalesce(tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_count, 1)
      routing_percentage = coalesce(tg.target_group_health.unhealthy_state_routing.minimum_healthy_targets_percentage, "off")
    } if tg.target_group_health != null
  }

  access_logs_resource = var.access_logs.enabled ? format(
    "arn:%s:s3:::%s/%sAWSLogs/%s/*",
    data.aws_partition.current.partition,
    var.access_logs.bucket,
    var.access_logs.prefix == null ? "" : "${var.access_logs.prefix}/",
    data.aws_caller_identity.current.account_id,
  ) : null

  access_logs_conditions = {
    StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
    ArnLike      = { "aws:SourceArn" = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*" }
  }

  access_logs_bucket_policy = var.access_logs.enabled ? jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AWSLogDeliveryAclCheck"
        Effect    = "Allow"
        Principal = { Service = "delivery.logs.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = "arn:${data.aws_partition.current.partition}:s3:::${var.access_logs.bucket}"
        Condition = local.access_logs_conditions
      },
      {
        Sid       = "AWSLogDeliveryWrite"
        Effect    = "Allow"
        Principal = { Service = "delivery.logs.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = local.access_logs_resource
        Condition = merge(local.access_logs_conditions, {
          StringEquals = merge(local.access_logs_conditions.StringEquals, { "s3:x-amz-acl" = "bucket-owner-full-control" })
        })
      },
    ]
  }) : null

  # Key policy form: Resource "*" means the key the policy is attached to. Exact actions
  # instead of the AWS page's kms:ReEncrypt* and kms:GenerateDataKey*, so the same list
  # works as a security/kms service_principals entry (it rejects wildcards).
  access_logs_key_policy_actions = [
    "kms:Encrypt",
    "kms:Decrypt",
    "kms:ReEncryptFrom",
    "kms:ReEncryptTo",
    "kms:GenerateDataKey",
    "kms:GenerateDataKeyWithoutPlaintext",
    "kms:DescribeKey",
  ]

  access_logs_key_policy = var.access_logs.enabled ? jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AWSLogDeliveryUseKey"
        Effect    = "Allow"
        Principal = { Service = "delivery.logs.amazonaws.com" }
        Action    = local.access_logs_key_policy_actions
        Resource  = "*"
        Condition = local.access_logs_conditions
      },
    ]
  }) : null

  alarm_target_groups  = [for k, tg in var.target_groups : k if tg.target_type != "alb"]
  has_tls_target_group = anytrue([for tg in values(var.target_groups) : tg.protocol == "TLS"])

  alarm_keys = concat(
    ["port_allocation_errors", "tcp_elb_resets"],
    local.has_tls_target_group ? ["target_tls_negotiation_errors"] : [],
    flatten([for k in local.alarm_target_groups : ["unhealthy_hosts__${k}", "healthy_hosts__${k}"]]),
  )

  # Module defaults, not AWS guidance. Per-target-group keys use the base key's threshold.
  alarm_thresholds = {
    unhealthy_hosts               = 1
    healthy_hosts                 = 1
    port_allocation_errors        = 1
    tcp_elb_resets                = 100
    target_tls_negotiation_errors = 10
  }

  alarm_definitions = merge(
    {
      port_allocation_errors = {
        description         = "The load balancer could not allocate a source port for a connection to a target. Check targets for exhausted ephemeral ports or too many connections to one target IP and port; spread load across more targets."
        metric_name         = "PortAllocationErrorCount"
        dimensions          = { LoadBalancer = aws_lb.this.arn_suffix }
        statistic           = "Sum"
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = local.alarm_thresholds.port_allocation_errors
        period              = 300
        evaluation_periods  = 1
      }
      tcp_elb_resets = {
        description         = "The load balancer sent many TCP resets. Check for idle timeouts on long-lived connections, unhealthy or deregistering targets, and security group or NACL changes."
        metric_name         = "TCP_ELB_Reset_Count"
        dimensions          = { LoadBalancer = aws_lb.this.arn_suffix }
        statistic           = "Sum"
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = local.alarm_thresholds.tcp_elb_resets
        period              = 300
        evaluation_periods  = 1
      }
    },
    local.has_tls_target_group ? {
      target_tls_negotiation_errors = {
        description         = "TLS handshakes between the load balancer and TLS targets are failing. Check target certificates, the TLS versions and ciphers the targets accept, and the backend policy that follows the listener's security policy."
        metric_name         = "TargetTLSNegotiationErrorCount"
        dimensions          = { LoadBalancer = aws_lb.this.arn_suffix }
        statistic           = "Sum"
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = local.alarm_thresholds.target_tls_negotiation_errors
        period              = 300
        evaluation_periods  = 1
      }
    } : {},
    {
      for k in local.alarm_target_groups : "unhealthy_hosts__${k}" => {
        description         = "Target group ${k} has unhealthy targets. Check the target health reasons, the health check port and path, and that target security groups allow the load balancer on the traffic and health check ports."
        metric_name         = "UnHealthyHostCount"
        dimensions          = { LoadBalancer = aws_lb.this.arn_suffix, TargetGroup = aws_lb_target_group.this[k].arn_suffix }
        statistic           = "Maximum"
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = local.alarm_thresholds.unhealthy_hosts
        period              = 60
        evaluation_periods  = 3
      }
    },
    {
      for k in local.alarm_target_groups : "healthy_hosts__${k}" => {
        description         = "Target group ${k} has no healthy targets, so traffic to it fails. Check that targets are registered and running, then follow the unhealthy_hosts alarm steps."
        metric_name         = "HealthyHostCount"
        dimensions          = { LoadBalancer = aws_lb.this.arn_suffix, TargetGroup = aws_lb_target_group.this[k].arn_suffix }
        statistic           = "Maximum"
        comparison_operator = "LessThanThreshold"
        threshold           = local.alarm_thresholds.healthy_hosts
        period              = 60
        evaluation_periods  = 3
      }
    },
  )

  alarms = var.alarms.create ? {
    for k, a in local.alarm_definitions : k => merge(a, {
      namespace          = "AWS/NetworkELB"
      threshold          = lookup(var.alarms.thresholds, k, a.threshold)
      treat_missing_data = "notBreaching"
    }) if !contains(var.alarms.disabled, k)
  } : {}
}
