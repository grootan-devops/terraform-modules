# AWS IAM Identity Provider Module

Creates IAM identity providers that roles can trust for federation: an OIDC provider for a token issuer (an EKS cluster for IAM roles for service accounts, or a CI system), and a SAML 2.0 provider for a workforce identity provider. The module creates no IAM users, access keys or passwords.

### Architecture & Managed Resources

- `aws_iam_openid_connect_provider` (when `oidc.create = true`). Keyed by one fixed key, so the resource address is stable.
- `aws_iam_saml_provider` (when `saml.create = true`), named `<application>-<environment>-<name>`.

Owned: the provider resources. Referenced: none. Roles that trust these providers are created by the caller, for example with `security/iam/role` or the `Federated` principal in a cross-account trust.

Decisions:

- Each provider is opt-in per object. At least one must be enabled.
- Thumbprints are optional. AWS manages trust for major OIDC issuers, so a thumbprint is only needed for an issuer outside that set. Each must be 40 lowercase hex characters, at most 5.
- Client IDs (audiences) are required when the OIDC provider is created, at most 100.
- The OIDC `url` forces replacement when changed. Roles that trust the old provider stop working until they are updated.

Sources:

- [IAM OIDC identity providers](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_create_oidc.html)
- [IAM SAML identity providers](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_create_saml.html)
- [IAM quotas](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_iam-quotas.html) (identity providers per account, client IDs and thumbprints per provider)

### Security & Compliance Guardrails

- **No long-lived credentials.** The module creates no `aws_iam_user`, `aws_iam_access_key`, login profile or password. Workloads and people get short-lived credentials through the providers this module registers. Nothing secret is written to state.
- **Encryption (standard 3.3 exemption).** IAM identity providers have no encryption-at-rest argument, so the module takes no `kms_key_arn`. The SAML metadata document is public XML and is stored in state as a plain input.
- **Validation before apply.** The issuer must be `https` with no query or fragment; thumbprints are checked for format and count; the SAML document must contain an `EntityDescriptor`.
- **Trust is the caller's decision.** This module does not write any trust policy. A role that trusts the provider must add `sub` and `aud` conditions (for example the cluster's service account or the repository), or it trusts every token from the issuer.
- No guardrails inside the module (standard 3.4).

### Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

### Usage Examples

#### Minimal Working Example

```hcl
module "ci_identity_provider" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ci"

  oidc = {
    create     = true
    url        = "https://token.actions.githubusercontent.com"
    client_ids = ["sts.amazonaws.com"]
  }
}
```

#### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf): an EKS issuer with a thumbprint, and a SAML provider from metadata XML.

### Operations

- Adding a client ID or thumbprint is an in-place update. Changing `url` recreates the provider.
- Account-level limits (identity providers per account) are not checked at plan time; see the IAM quotas page above.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| application | Application label, first part of the rendered name and the Application tag. | `string` | **Required** | Yes |
| environment | Environment label: dev, staging or prod. | `string` | **Required** | Yes |
| name | Component name. The SAML provider is named `<application>-<environment>-<name>`. | `string` | **Required** | Yes |
| tags | Caller tags merged under the mandatory tags. At most 46. | `map(string)` | `{}` | No |
| oidc | OIDC provider: `create`, `url`, `client_ids`, `thumbprints`. | `object({...})` | `{}` | No |
| saml | SAML provider: `create`, `metadata_document`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| id | ARN of the OIDC provider if created, else the SAML provider, else null. | No |
| arn | Same value as `id`. | No |
| name | Rendered name. | No |
| oidc_provider_arn | OIDC provider ARN, or null. | No |
| oidc_provider_url | OIDC issuer URL, or null. | No |
| saml_provider_arn | SAML provider ARN, or null. | No |
