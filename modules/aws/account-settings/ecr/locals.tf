locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  repository_prefix = "arn:${data.aws_partition.current.partition}:ecr:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:repository/"

  registry_statements = concat(
    [for account, grant in var.replicate_from : {
      Sid       = "ReplicateFrom${account}"
      Effect    = "Allow"
      Principal = { AWS = "arn:${data.aws_partition.current.partition}:iam::${account}:root" }
      Action    = ["ecr:CreateRepository", "ecr:ReplicateImage"]
      Resource  = length(grant.prefixes) == 0 ? ["${local.repository_prefix}*"] : [for prefix in sort(grant.prefixes) : "${local.repository_prefix}${prefix}*"]
    }],
    [for sid, statement in var.registry_statements : {
      Sid       = sid
      Effect    = "Allow"
      Principal = { AWS = statement.principal_arns }
      Action    = statement.actions
      Resource  = length(statement.prefixes) == 0 ? ["${local.repository_prefix}*"] : [for prefix in sort(statement.prefixes) : "${local.repository_prefix}${prefix}*"]
    }],
  )

  scan_rules = { for frequency, filters in { SCAN_ON_PUSH = var.scanning.scan_on_push, CONTINUOUS_SCAN = var.scanning.continuous_scan } : frequency => filters if length(filters) > 0 }

  own_signing          = { for label, rule in var.signing : label => rule if rule.profile == null }
  signing_profile_arns = { for label, rule in var.signing : label => rule.profile == null ? aws_signer_signing_profile.this[label].arn : rule.profile.arn }

  account_settings = merge(
    { BASIC_SCAN_TYPE_VERSION = "AWS_NATIVE", REGISTRY_POLICY_SCOPE = "V2" },
    var.blob_mounting == null ? {} : { BLOB_MOUNTING = var.blob_mounting ? "ENABLED" : "DISABLED" },
  )

  alert_patterns = {
    image_replicated = { "detail-type" = ["ECR Replication Action"], detail = { "action-type" = ["REPLICATE"] } }
    cache_updated    = { "detail-type" = ["ECR Pull Through Cache Action"], detail = { "sync-status" = ["SUCCESS"] } }
    cache_failed     = { "detail-type" = ["ECR Pull Through Cache Action"], detail = { "sync-status" = [{ "anything-but" = ["SUCCESS"] }] } }
  }
}
