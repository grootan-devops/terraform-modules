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
