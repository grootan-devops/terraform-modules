# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

First release of `security/verified-access` (plan row 6.18, new module), written from the spec
`docs/superpowers/specs/aws/security-verified-access.md`. Release it as the first minor version of a pre-1.0
module.

### Added

- `aws_verifiedaccess_instance` with `fips_enabled` (default false).
- Identity trust provider (IAM Identity Center) and device trust providers (Jamf, CrowdStrike, JumpCloud), each
  attached to the instance (`trust_provider.tf`, `attachment.tf`). At least one identity provider is required.
- Groups with required Cedar policies (`group.tf`) and endpoints for load-balancer and network-interface targets
  (`endpoint.tf`).
- Required `kms_key_arn` checked inline (`data.tf`) and applied as `sse_specification` to trust providers, groups
  and endpoints.
- Instance access logs to CloudWatch, Firehose or both (`logging.tf`), required.
- Outputs: `instance_id`, `trust_provider_ids`, `group_ids`, `endpoint_ids`, `endpoint_domains`, `kms_key_arn`.

### Not included

- OIDC trust providers (deferred: the client secret would be stored in state; revisit with a Terraform floor of
  1.10 or later).
- `cidr` and `rds` endpoint types.
