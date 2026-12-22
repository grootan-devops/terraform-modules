# Changelog

All notable changes to `modules/aws/management/license-manager` are recorded here. Releases are
tagged `aws/license-manager/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- First version of the License Manager module (provider `hashicorp/aws >= 6.75.0`, Terraform
  `>= 1.9.0`).
- `configurations` (`aws_licensemanager_license_configuration`), keyed by license configuration
  name, with counting type, count, hard limit, rules and tags.
- `associations` (`aws_licensemanager_association`), keyed by a stable association key, resolving
  the configuration by its key.
- Plan-time validations V1 to V10 and governance input checks, each with a negative unit test.
- `examples/minimal`, `examples/complete`, `tests/unit.tftest.hcl` and
  `tests/sandbox/integration.tftest.hcl` (sandbox test not run yet).

### Changed (validation findings, before first release)

- `license_rules` names are checked against `license_counting_type` (Core, Instance, Socket, vCPU
  rule lists from the `CreateLicenseConfiguration` API reference), and values against their range
  (`licenseAffinityToHost` 1 to 180, `allowedTenancy` values, `honorVcpuOptimization` `True` or
  `False`, counts), each with negative tests. A rule that AWS would reject at apply now fails at
  plan.
- Removed the unused `local.tags`.
- The association `id` is documented as the provider's `resource_arn,license_configuration_arn`
  form.

### Notes

- Renaming a configuration key recreates the configuration and every association that uses it.
- The module exports keyed maps and no single `id` or `arn` (spec OQ-8, deviation from standard 04).
