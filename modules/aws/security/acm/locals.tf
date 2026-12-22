locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Names are lowercased so record keys and the names ACM returns match. ACM adds domain_name to the
  # alternative names itself, so it is left out of the list the module sends.
  domain_name               = lower(var.certificate.domain_name)
  subject_alternative_names = sort(setsubtract([for san in var.certificate.subject_alternative_names : lower(san)], [local.domain_name]))
  domains                   = concat([local.domain_name], local.subject_alternative_names)

  # Validation records are keyed by input names, so the keys are known at plan. A wildcard and its
  # base name share one validation record; the base name keeps it.
  record_domains = var.validation.create_dns_records ? toset([
    for domain in local.domains : domain if !(startswith(domain, "*.") && contains(local.domains, trimprefix(domain, "*.")))
  ]) : toset([])

  domain_validation_options = {
    for option in aws_acm_certificate.this.domain_validation_options : option.domain_name => option
  }

  # Default thresholds; a caller overrides one by key in alarms.thresholds.
  alarm_definitions = {
    days_to_expiry = {
      description         = "ACM certificate ${local.rendered_name} (${local.domain_name}) expires in fewer than ${lookup(var.alarms.thresholds, "days_to_expiry", 30)} days and managed renewal has not completed. Check the certificate's renewal status in ACM, confirm every validation CNAME from the domain_validation_options output still resolves in public DNS, and confirm the certificate is still associated with a resource (unused certificates are not renewed)."
      namespace           = "AWS/CertificateManager"
      metric_name         = "DaysToExpiry"
      dimensions          = { CertificateArn = aws_acm_certificate_validation.this.certificate_arn }
      statistic           = "Minimum"
      period              = 86400
      evaluation_periods  = 1
      comparison_operator = "LessThanThreshold"
      threshold           = lookup(var.alarms.thresholds, "days_to_expiry", 30)
      treat_missing_data  = "ignore"
    }
  }

  alarms = { for key, alarm in local.alarm_definitions : key => alarm if !contains(var.alarms.disabled, key) }
}
