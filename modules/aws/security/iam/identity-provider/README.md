# AWS IAM Identity Provider Module

Registers one outside identity provider with IAM, so that its users or workloads can assume a role without an AWS
key: an OIDC provider such as GitHub Actions, GitLab or an EKS cluster, or a SAML provider such as Okta or Entra ID.
**Call it once per provider.**

It gives nobody access. A role does that, through `trusted_oidc` or `trusted_saml` of `security/iam/role`.

### Architecture & Managed Resources

```mermaid
flowchart LR
  oidcin[oidc] --> oidc["aws_iam_openid_connect_provider.this[0]"]
  samlin[saml] --> saml["aws_iam_saml_provider.this[0]"]
  oidc -->|arn| trustoidc[trusted_oidc]
  saml -->|arn| trustsaml[trusted_saml]
  trustoidc --> role[security/iam/role]
  trustsaml --> role
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_iam_openid_connect_provider.this[0]` | With `oidc` | `oidc` |
| `aws_iam_saml_provider.this[0]` | With `saml` | `saml` |

The SAML provider is named `<application>-<environment>-<name>`. Above 128 characters it is cut to 122 and ends in
`-` and a 5-character hash. An OIDC provider has no name of its own; the full name is in its `Name` tag.

#### Choosing inputs

| Provider | Use |
| --- | --- |
| GitHub Actions | `oidc = { url = "https://token.actions.githubusercontent.com" }` |
| GitLab | `oidc = { url = "https://gitlab.com", client_ids = ["<the aud in your job>"] }` |
| EKS service accounts (IRSA) | `oidc = { url = module.cluster.oidc_issuer_url }` |
| Okta, Entra ID or another SAML provider | `saml = { metadata_document = ... }` |
| Google, Facebook or Amazon Cognito | Nothing: they are built into AWS |
| Sign-in for the people in your company, across accounts | `security/identity-center` instead |

Leave `thumbprints` out. AWS uses them only for an issuer whose certificate no public authority signed.

#### Argument coverage

Every argument of the two resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_iam_openid_connect_provider` | `url` | `oidc.url` |
| | `client_id_list` | `oidc.client_ids` |
| | `thumbprint_list` | `oidc.thumbprints` |
| `aws_iam_saml_provider` | `name` | Built from `application`, `environment` and `name` |
| | `saml_metadata_document` | `saml.metadata_document` |
| Both | `tags` | `tags` plus the governance tags |

IAM also supports encrypted SAML assertions and trusted identity propagation. The provider has no argument for
them yet.

### Security & Compliance Guardrails

- **The role decides who gets in.** An OIDC provider like GitHub serves everybody, so a role that trusts it must
  limit the subject. `trusted_oidc` of `security/iam/role` requires that.
- The issuer must be `https`, without port, query or fragment.
- Nothing here is secret. SAML metadata holds public keys only.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Not supported by IAM. There is no KMS input. |
| Deletion protection | IAM has no such switch. Destroying a provider cuts off every role that trusts it. |
| Backup | Not supported by IAM. Applying again recreates everything, with new IDs. |
| High availability | IAM is global. |
| Logging | The module creates no log group. CloudTrail records IAM calls. |
| Alarms | None. IAM publishes no metric for this. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0. On 2026-12-23 none of the resources or arguments was
deprecated in the provider, and IAM was on none of the AWS maintenance, sunset or shutdown lists.

## Usage Examples

### Minimal Working Example

```hcl
module "github" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "github"

  oidc = {
    url = "https://token.actions.githubusercontent.com"
  }
}
```

### Complete Production Example

Both kinds of provider, each with a role that trusts it. The repository is a placeholder.

```hcl
provider "aws" {
  region = "us-east-1"
}

variable "okta_metadata" {
  description = "SAML metadata XML downloaded from Okta."
  type        = string
}

module "github" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "github"
  tags        = { Team = "platform" }

  oidc = {
    url         = "https://token.actions.githubusercontent.com"
    client_ids  = ["sts.amazonaws.com"]
    thumbprints = []
  }
}

module "okta" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "okta"

  saml = {
    metadata_document = var.okta_metadata
  }
}

module "deploy_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "deploy"

  trusted_oidc = {
    github = {
      provider_arn = module.github.arn
      subjects     = ["repo:my-org/my-repo:ref:refs/heads/main"]
    }
  }
}

module "support_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "support"

  trusted_saml = {
    okta = { provider_arn = module.okta.arn }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `oidc` | `{ url, client_ids = ["sts.amazonaws.com"], thumbprints = [] }`. Changing `url` replaces the provider. | `object({...})` | `null` | No |
| `saml` | `{ metadata_document }`, the XML from the provider. | `object({...})` | `null` | No |

Set exactly one of `oidc` and `saml`.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Provider ID, which is its ARN. | No |
| `arn` | Provider ARN. Used by `trusted_oidc` and `trusted_saml` of `security/iam/role`. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `oidc.url` | Replaces the provider. Roles must trust the new ARN. |
| `application`, `environment`, `name` | Replaces a SAML provider; only changes the tags of an OIDC provider |
| `client_ids`, `metadata_document`, `tags` | In place |
| Removing `thumbprints` | No effect: AWS keeps the old ones. Replace the provider to clear them. |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `EntityAlreadyExists` for OIDC | An account can have one provider per URL | Use the existing one, or import it |
| Sign-in fails with "incorrect token audience" | The token's `aud` is not in `client_ids` | Add it |
| SAML sign-in stops one day | The certificate in the metadata expired | Pass the new metadata document |

An account can have 100 OIDC providers, up to 700 on request, and 100 SAML providers
([quotas](https://docs.aws.amazon.com/general/latest/gr/iam-service.html)).

### Sandbox test

`tests/sandbox` creates a real OIDC provider for `https://gitlab.com` and a role that trusts it. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It fails if the account already has a provider for `https://gitlab.com`.
- It costs nothing, leaves nothing behind and works in any Region.
- It does not test SAML, which needs the metadata of a real provider.

## AWS References

- OIDC providers: https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_create_oidc.html
- SAML providers: https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_create_saml.html
