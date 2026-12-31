locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  names = concat(var.domain_name[*], var.other_names)

  record_names = var.validation == "dns" && var.private_ca == null ? toset([for name in local.names : name if !(startswith(name, "*.") && contains(local.names, trimprefix(name, "*.")))]) : toset([])

  validation_records = {
    for option in flatten(aws_acm_certificate.this[*].domain_validation_options) : option.domain_name => {
      name   = trimsuffix(option.resource_record_name, ".")
      type   = option.resource_record_type
      ttl    = 300
      values = [option.resource_record_value]
    } if var.private_ca == null
  }

  waits = var.wait_minutes > 0 && var.private_ca == null && var.domain_name != null
  arn   = local.waits ? aws_acm_certificate_validation.this[0].certificate_arn : one(aws_acm_certificate.this[*].arn)

  acme_domains      = var.acme == null ? {} : var.acme.domains
  acme_clients      = var.acme == null ? {} : var.acme.clients
  acme_endpoint_arn = one(aws_cloudcontrolapi_resource.acme_endpoint[*].id)
  acme_certificates = "arn:${data.aws_partition.current.partition}:acm:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:certificate/*"

  acme_domain_names = distinct(flatten([for domain, scope in local.acme_domains : concat(
    [for on in [scope.exact] : domain if on],
    [for on in [scope.subdomains || scope.wildcards] : "*.${domain}" if on],
  )]))
  acme_client_names = { for label, client in local.acme_clients : label => sort(client.names == null ? local.acme_domain_names : client.names) }

  acme_own_roles  = { for label, client in local.acme_clients : label => client if client.role == null }
  acme_role_names = { for label, client in local.acme_own_roles : label => "${local.rendered_name}-acme-${label}" }
  acme_role_arns  = { for label, client in local.acme_clients : label => client.role == null ? aws_iam_role.acme_client[label].arn : client.role.arn }

  acme_role_policies = merge([for label, client in local.acme_own_roles : {
    for index, arn in client.managed_policy_arns : "${label}/${index}" => { client = label, arn = arn }
  }]...)

  alarm_keys = ["days_to_expiry", "issuance_failed"]

  expiry_alarms = {
    for key in ["days_to_expiry"] : key => {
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
    } if var.alarms.create && !contains(var.alarms.disabled, key) && var.domain_name != null
  }

  acme_alarms = {
    for key in ["issuance_failed"] : key => {
      description         = "The ACME endpoint of ${local.rendered_name} refused at least ${lookup(var.alarms.thresholds, key, 1)} certificates in 5 minutes. Read the error in the log of the ACME client, or the IssueCertificate events in CloudTrail. Mostly a validation record is gone from DNS, or the role of the client does not allow the name."
      namespace           = "AWS/CertificateManager"
      metric_name         = "CertificateIssuanceFailed"
      dimensions          = { AcmeEndpointArn = local.acme_endpoint_arn }
      statistic           = "Sum"
      period              = 300
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, 1)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key) && var.acme != null
  }

  alarms = merge(local.expiry_alarms, local.acme_alarms)

  alert_sources = concat(
    [for certificate in aws_acm_certificate.this : { resources = [certificate.arn] }],
    [for endpoint in aws_cloudcontrolapi_resource.acme_endpoint : { detail = { AcmeEndpointArn = [endpoint.id] } }],
  )

  alert_events = {
    expiring        = "ACM Certificate Approaching Expiration"
    expired         = "ACM Certificate Expired"
    action_required = "ACM Certificate Renewal Action Required"
    available       = "ACM Certificate Available"
  }
}
