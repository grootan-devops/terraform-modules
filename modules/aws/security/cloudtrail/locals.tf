locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  account_id    = data.aws_caller_identity.current.account_id

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  event_selectors = concat(
    [
      for record in [var.management_events.record] : {
        name = "Management events"
        fields = concat(
          [{ field = "eventCategory", equals = ["Management"], starts_with = null, not_starts_with = null, ends_with = null, not_ends_with = null, not_equals = null }],
          [for value in [{ write = "false", read = "true", all = null }[record]] : { field = "readOnly", equals = [value], starts_with = null, not_starts_with = null, ends_with = null, not_ends_with = null, not_equals = null } if value != null],
          [for sources in [[for service in sort(var.management_events.exclude) : { kms = "kms.amazonaws.com", rds_data = "rdsdata.amazonaws.com" }[service]]] : { field = "eventSource", equals = null, starts_with = null, not_starts_with = null, ends_with = null, not_ends_with = null, not_equals = sources } if length(sources) > 0],
        )
      } if record != "none"
    ],
    [
      for label, event in var.data_events : {
        name = label
        fields = concat(
          [
            { field = "eventCategory", equals = ["Data"], starts_with = null, not_starts_with = null, ends_with = null, not_ends_with = null, not_equals = null },
            { field = "resources.type", equals = [event.type], starts_with = null, not_starts_with = null, ends_with = null, not_ends_with = null, not_equals = null },
          ],
          [for arns in [concat(event.arns, event.except_arns, event.arn_endings, event.except_arn_endings)] : { field = "resources.ARN", equals = null, starts_with = length(event.arns) > 0 ? event.arns : null, not_starts_with = length(event.except_arns) > 0 ? event.except_arns : null, ends_with = length(event.arn_endings) > 0 ? event.arn_endings : null, not_ends_with = length(event.except_arn_endings) > 0 ? event.except_arn_endings : null, not_equals = null } if length(arns) > 0],
          [for names in [event.event_names] : { field = "eventName", equals = names, starts_with = null, not_starts_with = null, ends_with = null, not_ends_with = null, not_equals = null } if length(names) > 0],
          [for only in event.only[*] : { field = "readOnly", equals = [tostring(only == "read")], starts_with = null, not_starts_with = null, ends_with = null, not_ends_with = null, not_equals = null }],
        )
      }
    ],
    [
      for label, event in var.network_events : {
        name = label
        fields = concat(
          [
            { field = "eventCategory", equals = ["NetworkActivity"], starts_with = null, not_starts_with = null, ends_with = null, not_ends_with = null, not_equals = null },
            { field = "eventSource", equals = [event.service], starts_with = null, not_starts_with = null, ends_with = null, not_ends_with = null, not_equals = null },
          ],
          [for names in [event.event_names] : { field = "eventName", equals = names, starts_with = null, not_starts_with = null, ends_with = null, not_ends_with = null, not_equals = null } if length(names) > 0],
        )
      }
    ],
  )

  alert_patterns = {
    trail_changed      = { source = ["aws.cloudtrail"], "detail-type" = ["AWS API Call via CloudTrail"], detail = { eventName = ["StopLogging", "DeleteTrail", "UpdateTrail", "PutEventSelectors", "PutInsightSelectors"] } }
    root_used          = { "detail-type" = ["AWS API Call via CloudTrail", "AWS Console Sign In via CloudTrail"], detail = { userIdentity = { type = ["Root"] } } }
    login_without_mfa  = { source = ["aws.signin"], "detail-type" = ["AWS Console Sign In via CloudTrail"], detail = { eventName = ["ConsoleLogin"], userIdentity = { type = ["IAMUser", "Root"] }, additionalEventData = { MFAUsed = ["No"] }, responseElements = { ConsoleLogin = ["Success"] } } }
    access_key_created = { source = ["aws.iam"], "detail-type" = ["AWS API Call via CloudTrail"], detail = { eventName = ["CreateAccessKey"] } }
    key_deletion       = { source = ["aws.kms"], "detail-type" = ["AWS API Call via CloudTrail"], detail = { eventName = ["ScheduleKeyDeletion", "DisableKey"] } }
  }

  log_role_trust = {
    source_accounts = var.organization ? [] : [local.account_id]
    source_arns     = var.organization ? ["arn:${data.aws_partition.current.partition}:cloudtrail:*:*:trail/${local.rendered_name}"] : []
  }
}
