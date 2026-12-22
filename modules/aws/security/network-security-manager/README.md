# AWS Network Security Manager Module

Creates Network Security Manager objects for one application and environment: scopes that name the
VPCs to protect (from `network/vpc`), rules, templates that group rules, policies that point at a
template or a rule, and deployments that bind policies to a scope. Remediation and cross-account
visibility are off by default.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

```text
network/vpc (arn) --> scopes[*].vpc_arns
                          |
rules[*] -> templates[*] -> policies[*] (template_key or rule_key)
                                 |
                       deployments[*] (scope + policies)
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_networksecuritymanager_scope.this` | Owned | One per key of `scopes`. Explicit VPC ARNs. |
| `aws_networksecuritymanager_rule.this` | Owned | One per key of `rules`. |
| `aws_networksecuritymanager_template.this` | Owned | One per key of `templates`. Rule ARNs from `rule_keys`. |
| `aws_networksecuritymanager_policy.this` | Owned | One per key of `policies`. |
| `aws_networksecuritymanager_deployment.this` | Owned | One per key of `deployments`. |
| VPCs | Referenced | Created by `network/vpc`. This module takes their ARNs. |

Out of scope: `aws_networksecuritymanager_admin_account` (organization delegation, owned by the
management account) and the policy `igw_firewall_config` and `waf_config` blocks.

### Security & Compliance Guardrails

- **Scope is explicit.** A scope lists VPC ARNs. The ARN form is checked at plan time, so a subnet
  or any other ARN is rejected.
- **Remediation off by default.** Enable `remediation_enabled` and `resources_clean_up` only on purpose.
- **Cross-account visibility off by default.** It exposes deployment data across the organization.
- **References are checked.** Templates, policies and deployments must name keys that exist.
- **No encryption input.** The service has no encryption-at-rest setting for these objects.

### Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | >= 1.17.0 |
| hashicorp/aws | >= 6.75.0 |

### Usage Examples

Examples reference the public Git source with `?ref=<version>`.

#### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf).

#### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf). It takes the VPC ARN from `network/vpc`.

### Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | Application name, part of every object name. | `string` | **Required** | Yes |
| environment | `dev`, `staging` or `prod`. | `string` | **Required** | Yes |
| scopes | Scopes: `vpc_arns`, `resource_type`, optional `account_ids` and `organizational_units`. | `map(object({...}))` | `{}` | No |
| rules | Rules: `firewall_type`, `type`, `configuration`, `description`. | `map(object({...}))` | `{}` | No |
| templates | Templates: `firewall_type`, `rule_keys`, `description`. | `map(object({...}))` | `{}` | No |
| policies | Policies: `firewall_type`, `priority`, one of `template_key` or `rule_key`, remediation flags. | `map(object({...}))` | `{}` | No |
| deployments | Deployments: `scope`, `policies`, `enable_cross_account_visibility`, `description`. | `map(object({...}))` | `{}` | No |
| tags | Caller tags, at most 46. | `map(string)` | `{}` | No |

### Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| scope_arns | Map of scope key to ARN. | No |
| rule_arns | Map of rule key to ARN. | No |
| template_arns | Map of template key to ARN. | No |
| policy_arns | Map of policy key to ARN. | No |
| deployment_arns | Map of deployment key to ARN. | No |

### Known caveats

- Enumerations for `firewall_type`, rule `type` and `resource_type` are not validated against a
  list. Check them against the AWS user guide before production use.
- Object quotas per account are not checked at plan time.
