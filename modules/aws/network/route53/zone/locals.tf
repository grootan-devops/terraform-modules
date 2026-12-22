locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  is_public = var.zone.type == "public"

  # null means on for public zones; private zones are rejected at plan when set to true.
  logging_enabled = var.logging.create == null ? local.is_public : var.logging.create

  # Route 53 needs the group in us-east-1; the caller's resource policy and key policy (K1) name it.
  query_log_group_name = "/aws/route53/${var.zone.domain_name}"

  # Route 53 emits DNSSEC metrics once per four hours, in us-east-1, keyed by HostedZoneId.
  alarm_definitions = {
    dnssec_internal_failure = {
      description = "Route 53 reported a DNSSEC internal failure for zone ${var.zone.domain_name} (${aws_route53_zone.this.zone_id}). Signing may have stopped and resolvers can fail validation. Check the zone's DNSSEC status in the Route 53 console, confirm the signing keys are enabled and their key policies allow dnssec-route53.amazonaws.com, then contact AWS Support if it persists."
      metric_name = "DNSSECInternalFailure"
    }
    dnssec_ksk_needing_action = {
      description = "A key-signing key of zone ${var.zone.domain_name} (${aws_route53_zone.this.zone_id}) is in ACTION_NEEDED. The KMS key is likely disabled, deleted or missing the dnssec-route53.amazonaws.com statements (kms:DescribeKey, kms:GetPublicKey, kms:Sign, kms:CreateGrant). Fix the key or its policy within days, before the DNSKEY signatures expire and the zone fails validation."
      metric_name = "DNSSECKeySigningKeysNeedingAction"
    }
  }

  alarms = {
    for key, alarm in local.alarm_definitions : key => {
      description         = alarm.description
      namespace           = "AWS/Route53"
      metric_name         = alarm.metric_name
      dimensions          = { HostedZoneId = aws_route53_zone.this.zone_id }
      statistic           = "Sum"
      period              = 14400
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, 1)
      treat_missing_data  = "notBreaching"
    }
    if !contains(var.alarms.disabled, key)
  }
}
