# AWS Amplify Hosting Module

Provisions one Amplify Hosting app (WEB platform) with branches, custom rewrite and redirect rules,
custom response headers and custom domain associations. The app is deployed by the caller's CI or
Amplify branch builds; auto build is off on every branch so a branch build only starts when the
caller triggers it.

### Architecture & Managed Resources

- `aws_amplify_app.this`: the hosting app, named `<application>-<environment>-<name>`.
- `aws_amplify_branch.this`: one per entry in `branches`, auto build off.
- `aws_amplify_domain_association.this`: one per entry in `domain_associations`, with optional sub-domain to branch mappings.

No Git repository is connected by this module. No secret is accepted or stored.

### Security & Compliance Guardrails

- **Encryption at rest**: Amplify does not accept a customer managed KMS key for hosted content or build
  data, so the module has no `kms_key_arn` input. This is the one exception to standard 03 section 3.3.
- **TLS**: custom domains use an ACM certificate you supply (`CUSTOM`), or an Amplify managed certificate
  when `acm_certificate_arn` is null. A custom certificate must be in `us-east-1`.
- **No basic auth**: the module does not enable basic auth. Its credentials would be stored in state.
- **Governance tags** `Application`, `Environment`, `Name` and `ManagedBy` cannot be overridden.

---

## Requirements & Providers

| Requirement | Version |
| --- | --- |
| `terraform` | `>= 1.17.0` |
| `aws` | `>= 6.75.0` |

---

## Usage Examples

Pin the release tag your stack uses.

### Minimal Working Example

See [examples/minimal](examples/minimal/main.tf).

```hcl
module "amplify" {
  source = "git::https://github.com/grootantech/terraform-modules.git//modules/aws/storage/amplify?ref=aws/amplify/v1.0.0"

  application = "core"
  environment = "dev"
  name        = "frontend"
  branches    = ["main"]
}
```

### Complete Production Example

See [examples/complete](examples/complete/main.tf): rewrite rules, custom headers, a custom domain with
sub-domains mapped to two branches, and extra tags.

---

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | Application name. Part of the rendered name and the Application tag. | `string` | **Required** | Yes |
| `environment` | Deployment environment name. Lowercase letters, digits, hyphens. | `string` | **Required** | Yes |
| `name` | App name within the application and environment. 1 to 40 lowercase letters, digits, hyphens. | `string` | **Required** | Yes |
| `branches` | Branch names to create. Auto build off. Non-empty. | `set(string)` | **Required** | Yes |
| `domain_associations` | Custom domains keyed by domain. `acm_certificate_arn`, `wait_for_verification` (default true), `sub_domains` map of `{branch_name, prefix}`. | `map(object({...}))` | `{}` | No |
| `custom_rules` | Rewrite and redirect rules, applied in order: `source`, `target`, optional `status`, `condition`. | `list(object({...}))` | `[]` | No |
| `custom_headers` | Custom response headers as an Amplify YAML document. | `string` | `null` | No |
| `tags` | Additional tags. Governance tags win on collision. | `map(string)` | `{}` | No |

---

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | ID of the Amplify app. | No |
| `arn` | ARN of the Amplify app. | No |
| `name` | Rendered name of the Amplify app. | No |
| `default_domain` | Default Amplify domain of the app. | No |
| `branch_arns` | Map of branch name to branch ARN. | No |
| `domain_association_arns` | Map of domain name to domain association ARN. | No |
