locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  resource_types = {
    metrics              = ["AWS::CloudWatch::Metric"]
    logs                 = ["AWS::Logs::LogGroup"]
    traces               = ["AWS::XRay::Trace"]
    application_signals  = ["AWS::ApplicationSignals::Service", "AWS::ApplicationSignals::ServiceLevelObjective"]
    application_insights = ["AWS::ApplicationInsights::Application"]
    internet_monitors    = ["AWS::InternetMonitor::Monitor"]
  }

  allowed_sources = try(var.sink.allowed_sources, [])

  allowed_principals = {
    AllowAccounts = {
      sources    = sort([for source in local.allowed_sources : source if can(regex("^[0-9]{12}$", source))])
      conditions = {}
    }
    AllowOrganization = {
      sources    = sort([for source in local.allowed_sources : source if can(regex("^o-[a-z0-9]+$", source))])
      conditions = { operator = "StringEquals", key = "aws:PrincipalOrgID", suffix = "" }
    }
    AllowOrganizationalUnits = {
      sources    = sort([for source in local.allowed_sources : source if endswith(source, "/")])
      conditions = { operator = "ForAnyValue:StringLike", key = "aws:PrincipalOrgPaths", suffix = "*" }
    }
  }

  sink_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      for sid, allowed in local.allowed_principals : {
        Sid       = sid
        Effect    = "Allow"
        Principal = { AWS = sid == "AllowAccounts" ? allowed.sources : ["*"] }
        Action    = ["oam:CreateLink", "oam:UpdateLink"]
        Resource  = "*"
        Condition = merge(
          { "ForAllValues:StringEquals" = { "oam:ResourceTypes" = sort(flatten([for kind in try(var.sink.share, []) : local.resource_types[kind]])) } },
          { for operator in compact([try(allowed.conditions.operator, null)]) : operator => { (allowed.conditions.key) = [for source in allowed.sources : "${source}${allowed.conditions.suffix}"] } },
        )
      } if length(allowed.sources) > 0
    ]
  })
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region

  makes_receiver_role = length(var.log_receivers) > 0 && var.receiver_role.role == null
  receiver_role_arn   = local.makes_receiver_role ? module.receiver_role[0].arn : try(var.receiver_role.role.arn, null)

  sender_accounts      = sort(distinct(flatten([for receiver in values(var.log_receivers) : tolist(receiver.account_ids)])))
  sender_organizations = sort(distinct(flatten([for receiver in values(var.log_receivers) : tolist(receiver.organization_ids)])))

  receiver_trust = merge(
    { "logs.amazonaws.com" = { source_arns = [for id in distinct(concat([local.account_id], local.sender_accounts)) : "arn:${local.partition}:logs:*:${id}:*"] } },
    { for ids in [local.sender_organizations] : "logs.${local.region}.amazonaws.com" => { source_organization_ids = ids } if length(ids) > 0 },
  )

  receiver_streams = { for kind in ["firehose", "kinesis"] : kind => [for receiver in values(var.log_receivers) : receiver.target_arn if split(":", receiver.target_arn)[2] == kind] }

  receiver_statements = merge(
    { for arns in [local.receiver_streams.firehose] : "WriteToFirehose" => { actions = ["firehose:PutRecord", "firehose:PutRecordBatch"], resources = arns } if length(arns) > 0 },
    { for arns in [local.receiver_streams.kinesis] : "WriteToKinesis" => { actions = ["kinesis:PutRecord", "kinesis:PutRecords"], resources = arns } if length(arns) > 0 },
    { for arns in [[for receiver in values(var.log_receivers) : receiver.kms_key.arn if receiver.kms_key != null]] : "UseKey" => { actions = ["kms:GenerateDataKey"], resources = distinct(arns) } if length(arns) > 0 },
  )

  receiver_policies = {
    for label, receiver in var.log_receivers : label => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [for ids in [sort(receiver.account_ids)] : {
          Sid       = "AllowAccounts"
          Effect    = "Allow"
          Principal = { AWS = ids }
          Action    = "logs:PutSubscriptionFilter"
          Resource  = aws_cloudwatch_log_destination.this[label].arn
        } if length(ids) > 0],
        [for ids in [sort(receiver.organization_ids)] : {
          Sid       = "AllowOrganizations"
          Effect    = "Allow"
          Principal = "*"
          Action    = "logs:PutSubscriptionFilter"
          Resource  = aws_cloudwatch_log_destination.this[label].arn
          Condition = { StringEquals = { "aws:PrincipalOrgID" = ids } }
        } if length(ids) > 0],
      )
    })
  }

  central_scope_keys = { OrganizationId = "^o-", OrganizationalUnitId = "^ou-", AccountId = "^[0-9]" }
  central_scopes = {
    for label, rule in var.central_logs : label => join(" OR ", [
      for key, pattern in local.central_scope_keys : "${key} IN (${join(", ", [for id in sort(rule.from) : "'${id}'" if can(regex(pattern, id))])})"
      if length([for id in rule.from : id if can(regex(pattern, id))]) > 0
    ])
  }
}
