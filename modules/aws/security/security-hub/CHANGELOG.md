# Changelog

All notable changes to `modules/aws/security/security-hub` are recorded here. Releases are tagged
`aws/security-hub/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- First version of the Security Hub V2 module on the `aws_securityhub_*_v2` resources (provider
  `hashicorp/aws >= 6.75.0`, Terraform `>= 1.9.0`).
- `account` (`aws_securityhub_account_v2`) and `aggregator` (`aws_securityhub_aggregator_v2`)
  switches, both off by default.
- `features` (`aws_securityhub_feature_v2`), `automation_rules`
  (`aws_securityhub_automation_rule_v2`) and `connectors` (`aws_securityhub_connector_v2`, Jira
  Cloud, ServiceNow ITSM, Microsoft Azure), keyed by name.
- `kms_key_arn` for connector encryption with the inline key check. It is required and non-null
  (standard 03.3), and the `kms_key_arn` output is never null (standard 04).
- Plan-time validations V1 to V5, V7 to V15, V17 and governance input checks, each with a negative
  unit test.
- `examples/minimal`, `examples/complete`, `tests/unit.tftest.hcl` and
  `tests/sandbox/integration.tftest.hcl` (sandbox test not run yet).

### Changed (validation findings, before first release)

- `kms_key_arn` is now required, `nullable = false`, with no default. The inline key check in
  `data.tf` (`data.aws_kms_key.this`, renamed from `connector`) always runs, and the `kms_key_arn`
  output is always the key ARN. This supersedes the spec's OQ-1 deviation (key optional unless
  connectors are set). V16 is retired. Callers without connectors must now pass a key; the minimal
  example does. This also fixes a plan error ("Invalid count argument") when the key is created in
  the same apply, as in `examples/complete`.
- README key policy rows: the connector service principal `connector.securityhub.amazonaws.com`
  statements and the caller-role statements are taken from the AWS ticketing key policy page and
  marked AWS-documented; the Azure connector's key use is marked as an unconfirmed assumption.
  `examples/complete` passes the documented statements to `security/kms` `service_principals`.
- `automation_rules.*.rule_order` must be at most 1000 (AWS `RuleOrder` range), with a negative test.
- `automation_rules.*.rule_order` accepts fractional values from 1.0 to 1000.0, matching the AWS
  `RuleOrder` float range; the integer-only rule is removed and `rule_fractional_order` is now a
  positive test.
- New negative test `kms_key_empty`: an empty `kms_key_arn` fails V17 at plan.
- README AWS references: the user guide, security and quota links pointed at Security Hub CSPM pages
  (`what-is-securityhub.html`, `security.html`) and a redirecting URL (`securityhub-limits.html`).
  They now point at the Security Hub pages `what-is-securityhub-v2.html`, `sh-security.html` and
  `securityhub_limits.html`, read on 2026-12-21.
- The criteria JSON check is skipped when `criteria` is null, so a null `criteria` trips only the
  "criteria and action must be set" rule.
- The `aggregator_bad_linking_mode` test sets `linked_regions`, so it trips only the linking-mode
  rule.

### Notes

- Destroying the module with `account.create = true` disables Security Hub V2.
- Renaming a connector key, or changing its `connector_provider` or `kms_key_arn`, recreates the
  connector and repeats its OAuth authorization.
