# Changelog: `management/license-manager`

Releases are tagged `aws/management/license-manager/v<semver>`.

## Unreleased

New module. Counts licenses, and shares licenses of AWS Marketplace.

Changes since the first version of this module, which was never released:

- `configurations` is now `licenses`. `license_counting_type`, `license_count`, `license_count_hard_limit` and `license_rules`
  are now `counting_type`, `count`, `hard_limit` and `rules`, which is a map: `{ minimumVcpus = "4" }`.
- `associations` is now `licenses[*].resource_arns`.
- **Names start with `<application>-<environment>-<name>`.** A renamed license keeps its ARN.
- New: `grants`, `accept_grants`, `alarms`, and the rule `includedStoppedInstances`.
- The outputs are `license_arns`, `grant_arns` and `alarm_arns`.
- New: `alerts`, for a license that expired, a token that expires soon, and a grant that waits for acceptance.
