# Changelog: `observability/cloudwatch/application-insights`

Releases are tagged `aws/observability/cloudwatch/application-insights/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- Initial module (plan row 5.21). It creates one Application Insights application from an existing
  resource group, with OpsCenter and CloudWatch Events monitoring as opt-in switches.
- No `kms_key_arn`: `aws_applicationinsights_application` has no customer managed key argument in
  provider 6.75.0, so this module cannot encrypt the application with a caller key. Resources that
  Application Insights creates for the application (alarms, dashboards, and log groups it sets up
  for the CloudWatch agent) are created by the service and are not encrypted with a caller key.
- Not in this module: the alarm child module (row A) is not used, because Application Insights
  creates its own alarms; the module creates no IAM role, because the service uses its
  service-linked role (row R does not apply).
- Defaults `auto_config_enabled`, `auto_create`, `cwe_monitor_enabled` and `ops_center_enabled` are
  `false`. The module does not configure monitoring the caller did not ask for.
- Recreation: the plan shows whether a change to `resource_group_name` or `grouping_type` replaces the
  application; the module does not pre-declare it. Read the plan before applying.
