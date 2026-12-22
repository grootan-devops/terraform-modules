# Changelog: `security/iam/identity-provider`

Releases are tagged `aws/security/iam/identity-provider/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates an IAM OIDC identity provider and/or an IAM SAML identity provider.
- No IAM users, access keys or login profiles. No secrets are created or stored by the module.
- No KMS key input: IAM identity providers have no encryption-at-rest setting.
- Plan-time validation of the issuer URL, client IDs, thumbprint format and count, and SAML metadata.
