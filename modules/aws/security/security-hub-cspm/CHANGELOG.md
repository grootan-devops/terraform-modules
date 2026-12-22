# Changelog

All notable changes to `modules/aws/security/security-hub-cspm` are recorded here. Releases are
tagged per module (standard 05). Breaking changes and resource recreation are called out.

## [Unreleased]

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- Initial module, from the discovery spec `docs/superpowers/specs/aws/security-security-hub-cspm.md`
  (plan row 58).
- `aws_securityhub_account` (always created) with `enable_default_standards = false` by default.
- Standards subscriptions keyed by standards ARN, and control overrides keyed by control ARN.
- Organization resources behind `organization`: delegated administrator, organization
  configuration (`LOCAL` or `CENTRAL`), finding aggregator, central configuration policies keyed by
  name, and policy associations keyed by target ID.
- Classic invitation members keyed by account ID.
- Plan-time validation of every input (standard 08 section 8.9), each with a negative unit test.

### Changed (validation findings, before first release)

- V16: configuration policy names accept the characters in the `CreateConfigurationPolicy` API
  reference (letters, digits and `- . ! * /`), plus space and `_` from the spec, with at least one
  non-space character. The spec's 128-character limit stays (the API reference states no maximum).
  The negative test now uses `baseline#prod`; `baseline/prod` has a positive test.
- V13: `policy_associations` values accept a configuration policy ARN. The module sends it as the
  policy UUID, the form the provider reads back.
- README scope wording: "Not in v1" labels replaced with "out of scope" and the reason for each
  excluded resource (standard 09 section 8a).
- Control overrides keep `aws_securityhub_standards_control` (named by the approved spec, keyed by
  control ARN). `aws_securityhub_standards_control_association` is available at provider v6.75.0
  but is keyed by standard ARN plus security control ID; switching would change the
  `control_overrides` key form and needs a spec change. Recorded as a README deviation.
- The comment on how `policy_associations` values resolve moved from `locals.tf` to
  `configuration_policy.tf`, next to the association it describes.
- Quotas link corrected to `securityhub_limits.html` (the old URL redirects to the service overview).
- README complete example now matches `examples/complete/main.tf` (less its `terraform`, `provider`
  and `output` blocks).

### Recreation notes

- A configuration policy's name is its `configuration_policies` key. Renaming the key replaces the
  policy, and its associations move to the new policy.
- Changing a policy association's target (the map key) recreates the association.
- Removing a `control_overrides` key does not restore the control: the provider abandons it in its
  current state. Set `control_status = "ENABLED"` and apply before removing the key.
