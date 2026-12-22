# Changelog: `observability/cloudwatch/evidently`

Releases are tagged `aws/observability/cloudwatch/evidently/v<semver>`.

## Unreleased

- **Deprecated upstream:** provider 6.75.0 marks `aws_evidently_project`, `aws_evidently_feature`
  and `aws_evidently_segment` deprecated in favour of AWS AppConfig feature flags. The module is built
  as planned and validates with warnings. Decide whether to keep it or move flags to `management/appconfig`.
- Initial module (plan row 5.22). It creates one Evidently project, with feature flags and
  evaluation segments keyed by name. Each feature is a set of typed variations with a default
  variation and optional entity overrides.
- Optional evaluation-event delivery to one CloudWatch Logs log group or one S3 bucket. Pass a log
  group created by `observability/cloudwatch/log-group` to keep the events under a customer managed key.
- No `kms_key_arn`: `aws_evidently_project`, `aws_evidently_feature` and `aws_evidently_segment` have no
  customer managed key argument in provider 6.75.0. The module creates no key.
- Not in this module: launches and experiments (no default experiment is created), and an IAM role
  (Evidently uses its service-linked role; row R does not apply to this module's inputs).
- Recreation: changing a feature or segment key, or the project name, replaces that resource.
