# Changelog: `management/resilience-hub`

Releases are tagged `aws/management/resilience-hub/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates Resilience Hub resiliency policies (tier, RPO and RTO per disruption type).
- Applications (`aws_resiliencehub_app`) are not in hashicorp/aws 6.75.0 and are not managed here.
- No KMS input: the service has no encryption-at-rest option.
