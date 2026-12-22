locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  sink_set = var.sink.create ? toset(["this"]) : toset([])
  link_set = var.link.create ? toset(["this"]) : toset([])

  sink_policy_enabled = var.sink.create && (length(var.sink.source_account_ids) > 0 || var.sink.source_org_id != null)

  source_account_statement = length(var.sink.source_account_ids) > 0 ? [{
    Sid       = "AllowListedSourceAccounts"
    Effect    = "Allow"
    Principal = { AWS = [for id in var.sink.source_account_ids : "arn:${data.aws_partition.current.partition}:iam::${id}:root"] }
    Action    = ["oam:CreateLink", "oam:UpdateLink"]
    Resource  = "*"
  }] : []

  source_org_statement = var.sink.source_org_id != null ? [{
    Sid       = "AllowSourceOrganization"
    Effect    = "Allow"
    Principal = { AWS = "*" }
    Action    = ["oam:CreateLink", "oam:UpdateLink"]
    Resource  = "*"
    Condition = {
      StringEquals = { "aws:PrincipalOrgID" = var.sink.source_org_id }
    }
  }] : []

  sink_policy_json = jsonencode({
    Version   = "2012-10-17"
    Statement = concat(local.source_account_statement, local.source_org_statement)
  })

  link_configuration_enabled = var.link.log_group_filter != null || var.link.metric_filter != null
}
