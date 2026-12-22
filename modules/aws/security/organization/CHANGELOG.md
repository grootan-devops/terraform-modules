# Changelog: `security/organization`

Releases are tagged `aws/security/organization/v<semver>`.

## Unreleased

New module for a whole organization. It replaces six modules that were never released, `security/org/ou`,
`org/account`, `org/scp`, `org/rcp`, `org/tag-policy` and `org/backup-policy`.

- One call creates the organization, an OU tree, accounts, and policies of all 14 types with their targets.
- It also manages trusted services, delegated administrators, the resource policy, tags on the root, and central root
  access, which was `organization_features` in `security/iam/account`.

Different from the old modules:

- OUs are paths, `workloads/prod`, instead of a map with `parent`.
- Policies name OUs and accounts by path and label instead of by ID.
- Tag and backup policies take `json`. The inputs `tag_keys` and `plans` are gone.
- An RCP refuses `Allow`, which AWS never accepted, and an SCP may have 10,240 characters instead of 5,120.
- `reserved_emails` is gone. The module still refuses the email of the management account, and one email twice.

Not possible yet:

- Security Hub CSPM policies (`SECURITYHUB_CSPM_POLICY`): provider 6.75.0 refuses the type. Add it to `policies` and
  `additional_policy_types`, with `securityhub.amazonaws.com` as its trusted service, once the provider supports it:
  [issue 51236](https://github.com/hashicorp/terraform-provider-aws/issues/51236).
