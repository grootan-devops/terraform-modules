# Changelog: `security/iam/cross-account-role`

Releases are tagged `aws/security/iam/cross-account-role/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one IAM role trusted by listed AWS accounts and/or an AWS Organization.
- External ID required for third-party trust (plan-time check). Optional MFA condition.
- Organization trust renders `Principal.AWS = "*"` only with the `aws:PrincipalOrgID` condition (documented in the README).
- Managed and inline policies are exclusive to the module.
- No KMS key input: IAM roles have no encryption-at-rest setting (standard 3.3 exemption).
