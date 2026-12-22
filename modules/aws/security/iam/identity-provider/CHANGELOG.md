# Changelog: `security/iam/identity-provider`

Releases are tagged `aws/security/iam/identity-provider/v<semver>`.

## Unreleased

New module. Registers OIDC and SAML providers with IAM.

Changes since the first version in this repository, which was never released:

- `oidc_providers` and `saml_providers` are maps, so one call creates many. They replace `oidc`, `saml` and the
  `create` flags.
- `client_ids` defaults to `["sts.amazonaws.com"]`.
- The outputs are `oidc_provider_arns` and `saml_provider_arns`, by label. `id`, `arn`, `name`,
  `oidc_provider_arn`, `oidc_provider_url` and `saml_provider_arn` are removed.
- SAML names now end in the label, which replaces an existing SAML provider. To keep an existing OIDC provider, move
  it in the state:
  `terraform state mv 'module.<module>.aws_iam_openid_connect_provider.this["this"]' 'module.<module>.aws_iam_openid_connect_provider.this["<label>"]'`
- SAML names above 128 characters are shortened, and metadata under 1,000 characters is refused.
- Needs Terraform `>= 1.17.0`.
