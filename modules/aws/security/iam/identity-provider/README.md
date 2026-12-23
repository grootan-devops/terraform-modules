# AWS IAM Identity Provider Module

Registers outside identity providers with IAM, so that their users or workloads can assume a role without an AWS
key: OIDC providers such as GitHub Actions, GitLab or an EKS cluster, and SAML providers such as Okta or Entra ID.
One call can create many.

It gives nobody access. A role does that, through `trusted_oidc` or `trusted_saml` of `security/iam/role`.

### Architecture & Managed Resources

```mermaid
flowchart LR
  oidcin[oidc_providers] --> oidc["aws_iam_openid_connect_provider.this[label]"]
  samlin[saml_providers] --> saml["aws_iam_saml_provider.this[label]"]
  oidc -->|oidc_provider_arns| trustoidc[trusted_oidc]
  saml -->|saml_provider_arns| trustsaml[trusted_saml]
  trustoidc --> role[security/iam/role]
  trustsaml --> role
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_iam_openid_connect_provider.this["<label>"]` | One per `oidc_providers` entry | `oidc_providers` |
| `aws_iam_saml_provider.this["<label>"]` | One per `saml_providers` entry | `saml_providers` |

A SAML provider is named `<application>-<environment>-<name>-<label>`. Above 128 characters it is cut to 122 and ends
in `-` and a 5-character hash. An OIDC provider has no name of its own; the full name is in its `Name` tag.

#### Choosing inputs

| Provider | Use |
| --- | --- |
| GitHub Actions | `oidc_providers`: `{ url = "https://token.actions.githubusercontent.com" }` |
| GitLab | `oidc_providers`: `{ url = "https://gitlab.com", client_ids = ["<the aud in your job>"] }` |
| EKS service accounts (IRSA) | `oidc_providers`: `{ url = module.cluster.oidc_issuer_url }` |
| Okta, Entra ID or another SAML provider | `saml_providers`: `{ metadata_document = ... }` |
| Google, Facebook or Amazon Cognito | Nothing: they are built into AWS |
| Sign-in for the people in your company, across accounts | `security/iam/identity-center` instead |

Leave `thumbprints` out. AWS uses them only for an issuer whose certificate no public authority signed.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Not supported by AWS: a role can trust only a provider in its own account. Create the provider in each account |
| Create it in another Region | Global: one call covers every Region |
| Copy it to other Regions | Not needed: IAM is global |

#### Argument coverage

Every argument of the two resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_iam_openid_connect_provider` | `url` | `oidc_providers[*].url` |
| | `client_id_list` | `oidc_providers[*].client_ids` |
| | `thumbprint_list` | `oidc_providers[*].thumbprints` |
| `aws_iam_saml_provider` | `name` | Built from `application`, `environment`, `name` and the label |
| | `saml_metadata_document` | `saml_providers[*].metadata_document` |
| Both | `tags` | `tags` plus the governance tags |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it |
| --- | --- |
| Encrypted SAML assertions and their private key | AWS CLI or API |
| Trusted identity propagation, and the link to Identity Center | AWS CLI or API |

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
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | Creates no role. `security/iam/role` trusts the provider. |
| Public access | Not public. |
| Secrets | None. |
| Cost | Free. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources or arguments was deprecated in the provider, and IAM was on none of the AWS maintenance, sunset or
shutdown lists.

## Usage Examples

### Minimal Working Example

```hcl
module "identity_providers" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ci"

  oidc_providers = {
    github = { url = "https://token.actions.githubusercontent.com" }
  }
}
```

### Complete Production Example

Three providers, and two roles that trust them. The repository is a placeholder.

```hcl
provider "aws" {
  region = "us-east-1"
}

variable "okta_metadata" {
  description = "SAML metadata XML downloaded from Okta."
  type        = string
}

module "identity_providers" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sso"
  tags        = { Team = "platform" }

  oidc_providers = {
    github = {
      url         = "https://token.actions.githubusercontent.com"
      client_ids  = ["sts.amazonaws.com"]
      thumbprints = []
    }

    gitlab = {
      url        = "https://gitlab.com"
      client_ids = ["https://gitlab.com"]
    }
  }

  saml_providers = {
    okta = { metadata_document = var.okta_metadata }
  }
}

module "deploy_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "deploy"

  trusted_oidc = {
    github = {
      provider_arn = module.identity_providers.oidc_provider_arns["github"]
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
    okta = { provider_arn = module.identity_providers.saml_provider_arns["okta"] }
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
| `oidc_providers` | Label to `{ url, client_ids = ["sts.amazonaws.com"], thumbprints = [] }`. Each `url` once per account. | `map(object({...}))` | `{}` | No |
| `saml_providers` | Label to `{ metadata_document }`, the XML from the provider. | `map(object({...}))` | `{}` | No |

Set at least one entry in `oidc_providers` or `saml_providers`.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `oidc_provider_arns` | Label to ARN. Used by `trusted_oidc` of `security/iam/role`. | No |
| `saml_provider_arns` | Label to ARN. Used by `trusted_saml` of `security/iam/role`. | No |

There are no `ids` outputs: the ID of a provider is its ARN.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `url`, or a label | Replaces that provider. Roles must trust the new ARN. |
| `application`, `environment`, `name` | Replaces the SAML providers; only changes the tags of the OIDC providers |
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
