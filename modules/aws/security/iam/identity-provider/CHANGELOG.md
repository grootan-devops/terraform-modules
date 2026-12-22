# Changelog: `security/iam/identity-provider`

Releases are tagged `aws/security/iam/identity-provider/v<semver>`.

## Unreleased

New module. Registers one OIDC or SAML provider with IAM.

Changes since the first version in this repository, which was never released:

- One provider per call. Set `oidc` or `saml`; the `create` flags are gone. Call the module twice for both.
- `oidc.client_ids` defaults to `["sts.amazonaws.com"]`.
- The outputs are `id` and `arn`. `name`, `oidc_provider_arn`, `oidc_provider_url` and `saml_provider_arn` are
  removed.
- The resources have the address `this[0]` instead of `this["this"]`. Move them in an existing state:
  `terraform state mv 'module.<label>.aws_iam_openid_connect_provider.this["this"]' 'module.<label>.aws_iam_openid_connect_provider.this[0]'`
- SAML names above 128 characters are shortened, and metadata under 1,000 characters is refused.
- Needs Terraform `>= 1.17.0`.
