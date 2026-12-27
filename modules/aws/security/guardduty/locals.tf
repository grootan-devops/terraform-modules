locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  partition     = data.aws_partition.current.partition
  region        = data.aws_region.current.region
  account_id    = data.aws_caller_identity.current.account_id
  detector_id   = var.create_detector ? aws_guardduty_detector.this[0].id : var.existing_detector_id

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  feature_sets = merge(
    { for detector in ["own"] : detector => var.features if var.create_detector },
    { for organization in var.organization[*] : "organization" => organization.features },
    { for label, member in var.members : "member/${label}" => member.features if member.features != null },
  )

  features = {
    for owner, wanted in local.feature_sets : owner => {
      for feature, setting in {
        S3_DATA_EVENTS         = { on = wanted.s3_events, extras = tomap({}) }
        EKS_AUDIT_LOGS         = { on = wanted.eks_audit_logs, extras = tomap({}) }
        EBS_MALWARE_PROTECTION = { on = wanted.ec2_malware, extras = tomap({}) }
        LAMBDA_NETWORK_LOGS    = { on = wanted.lambda_network, extras = tomap({}) }
        AI_PROTECTION          = { on = wanted.ai_protection, extras = tomap({}) }
        AI_ANALYST             = { on = wanted.ai_analyst, extras = tomap({}) }
        RDS_LOGIN_EVENTS       = { on = wanted.rds_logins, extras = tomap({ for risk in wanted.rds_data_risk[*] : "RDS_DATA_RISK" => risk }) }
        RUNTIME_MONITORING     = { on = wanted.runtime_monitoring, extras = tomap({ for agent, name in { ec2 = "EC2_AGENT_MANAGEMENT", ecs = "ECS_FARGATE_AGENT_MANAGEMENT", eks = "EKS_ADDON_MANAGEMENT" } : name => contains(wanted.runtime_agents, agent) if wanted.runtime_monitoring && !(startswith(owner, "member/") && agent == "ec2") }) }
      } : feature => setting if setting.on != null
    }
  }

  member_features = merge([for label in keys(var.members) : { for feature, setting in lookup(local.features, "member/${label}", {}) : "${label}/${feature}" => merge(setting, { label = label, feature = feature }) }]...)

  entity_lists = {
    for list in concat(
      [for label, list in var.trusted_entity_lists : merge(list, { label = label, kind = "Trusted" })],
      [for label, list in var.threat_entity_lists : merge(list, { label = label, kind = "Threat" })],
    ) : "${lower(list.kind)}/${list.label}" => merge(list, { name = "${local.rendered_name}-${list.label}" })
  }

  scan_buckets = { for label, scan in var.malware_scans : label => "arn:${local.partition}:s3:::${scan.bucket_name}" }
  scan_rule    = "arn:${local.partition}:events:${local.region}:${local.account_id}:rule/DO-NOT-DELETE-AmazonGuardDutyMalwareProtectionS3*"

  bucket_policy_statements = {
    GuardDutyLocation = {
      principals        = [{ type = "Service", identifiers = ["guardduty.amazonaws.com"] }]
      actions           = ["s3:GetBucketLocation"]
      resource_suffixes = [""]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }

    GuardDutyWrite = {
      principals        = [{ type = "Service", identifiers = ["guardduty.amazonaws.com"] }]
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/*"]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }

  alert_patterns = {
    critical      = { "detail-type" = ["GuardDuty Finding"], detail = { severity = [{ numeric = [">=", 9] }] } }
    high          = { "detail-type" = ["GuardDuty Finding"], detail = { severity = [{ numeric = [">=", 7, "<", 9] }] } }
    medium        = { "detail-type" = ["GuardDuty Finding"], detail = { severity = [{ numeric = [">=", 4, "<", 7] }] } }
    low           = { "detail-type" = ["GuardDuty Finding"], detail = { severity = [{ numeric = ["<", 4] }] } }
    infected_file = { "detail-type" = ["GuardDuty Malware Protection Object Scan Result"], detail = { scanResultDetails = { scanResultStatus = ["THREATS_FOUND"] } } }
    scan_stopped  = { "detail-type" = ["GuardDuty Malware Protection Resource Status Error"] }
  }
}
