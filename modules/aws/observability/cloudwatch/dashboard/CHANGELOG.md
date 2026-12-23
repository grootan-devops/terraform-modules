# Changelog: `observability/cloudwatch/dashboard`

Releases are tagged `aws/observability/cloudwatch/dashboard/v<semver>`.

## Unreleased

New module. Creates CloudWatch dashboards from a list of widgets, or from the JSON of the console, and Contributor Insights rules
on your logs and on VPC endpoint services.

It includes `observability/cloudwatch/contributor-insights`, which is removed and was never released. `rules` is now
`insight_rules`, and `managed_rules` is now `managed_insight_rules`.
