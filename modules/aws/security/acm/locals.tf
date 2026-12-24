locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  names = concat([var.domain_name], var.other_names)

  record_names = var.validation == "dns" && var.private_ca == null ? toset([for name in local.names : name if !(startswith(name, "*.") && contains(local.names, trimprefix(name, "*.")))]) : toset([])

  validation_records = {
    for option in aws_acm_certificate.this.domain_validation_options : option.domain_name => {
      name   = trimsuffix(option.resource_record_name, ".")
      type   = option.resource_record_type
      ttl    = 300
      values = [option.resource_record_value]
    } if var.private_ca == null
  }

  waits = var.wait_minutes > 0 && var.private_ca == null
  arn   = local.waits ? aws_acm_certificate_validation.this[0].certificate_arn : aws_acm_certificate.this.arn

  alarm_keys = ["days_to_expiry"]

  alarms = {
    for key in local.alarm_keys : key => {
      description         = "Certificate ${var.domain_name} ends in fewer than ${lookup(var.alarms.thresholds, key, 30)} days, and AWS has not renewed it. Look at its renewal status in ACM, and check that each validation record still exists in public DNS and that something uses the certificate."
      namespace           = "AWS/CertificateManager"
      metric_name         = "DaysToExpiry"
      dimensions          = { CertificateArn = local.arn }
      statistic           = "Minimum"
      period              = 86400
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      comparison_operator = "LessThanThreshold"
      threshold           = lookup(var.alarms.thresholds, key, 30)
      treat_missing_data  = "ignore"
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }

  alert_events = {
    expiring        = "ACM Certificate Approaching Expiration"
    expired         = "ACM Certificate Expired"
    action_required = "ACM Certificate Renewal Action Required"
    available       = "ACM Certificate Available"
  }
}
