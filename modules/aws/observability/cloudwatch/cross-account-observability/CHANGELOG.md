# Changelog: `observability/cloudwatch/cross-account-observability`

Releases are tagged `aws/observability/cloudwatch/cross-account-observability/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates an OAM sink with a sink policy (monitoring account) and an OAM link (source account).
- No KMS key input: OAM sinks and links have no customer managed key argument (standard 3.3 exemption, stated in the README).
- No org-wide sink by default; `sink.source_org_id` is opt-in.
- Plan-time validation of account IDs, organization ID, sink ARN, resource types and filter/type pairs.
