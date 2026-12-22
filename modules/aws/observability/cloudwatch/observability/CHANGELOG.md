# Changelog: `observability/cloudwatch/observability`

Releases are tagged `aws/observability/cloudwatch/observability/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- Initial module (plan row 5.19, scoped). It manages account-level CloudWatch Observability Admin
  settings: telemetry evaluation (one per account, optional) and telemetry rules (one per map key).
- Not in this module: cross-account sharing (OAM sink, sink policy and link) is row 6.14,
  `observability/cloudwatch/cross-account-observability`. CloudWatch dashboards and metric streams
  are deferred. Organization-wide centralization rules
  (`aws_observabilityadmin_centralization_rule_for_organization`) are deferred: they need the
  organization management account and take an optional `kms_key_arn` that this module does not yet
  accept.
- No `kms_key_arn`: telemetry rules and evaluation have no customer managed key argument in
  provider 6.75.0. Set the key on the destination log groups in their own modules.
- Recreation: changing `rule_name` (rendered name or rule key) replaces that rule. Changing
  `evaluation.create` to false removes the account evaluation, which stops every rule in the account.
