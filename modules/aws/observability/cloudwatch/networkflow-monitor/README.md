# AWS CloudWatch Network Flow Monitor Module

Creates one Amazon CloudWatch Network Flow Monitor monitor for a VPC or subnet, with optional local and
remote resource scopes. The monitor is named `<application>-<environment>-<name>`. Validated against
Terraform 1.17.3 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

```text
caller
  |  application, environment, name, scope_arn (VPC or subnet), optional local/remote resources
  v
observability/cloudwatch/networkflow-monitor
  `-- aws_networkflowmonitor_monitor.this   <application>-<environment>-<name>
        scope_arn         -> VPC or subnet
        local_resources   -> listed resource ARNs
        remote_resources  -> listed resource ARNs
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_networkflowmonitor_monitor.this` | Owned | Always created. |
| Scope VPC or subnet | Referenced | Listed by ARN. |
| Local and remote resources | Referenced | Listed by ARN. |

Alarms are not created in this release (standard 03 section 3.1 deferred). Backup is not applicable
because the module owns no data store (standard 03 section 3.2).

### Security & Compliance Guardrails

- **Scope.** `scope_arn` is required and must be a VPC or subnet ARN. No account-wide monitor.
- **Encryption at rest.** The monitor resource has no customer managed key argument in this release, so the
  module takes no `kms_key_arn`. Confirm against the provider schema before relying on it (plan row marked K).
- **Plan-time checks.** Scope ARN shape, resource types prefixed `AWS::`, non-empty identifiers,
  environment set, tag limits.
- Reference: [Network Flow Monitor user guide](https://docs.aws.amazon.com/network-flow-monitor/latest/userguide/what-is-network-flow-monitor.html).

### Quotas

Monitors per account and resources per monitor are AWS quotas. Check the quota page for your Region; the
module does not read quotas at plan time (standard 8.9).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

## Usage Examples

### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf). Pin the release with `?ref=<version>` (a stable SemVer tag).

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf).

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | Application label. | `string` | **Required** | Yes |
| environment | `dev`, `staging` or `prod`. | `string` | **Required** | Yes |
| name | Component name. | `string` | **Required** | Yes |
| scope_arn | VPC or subnet ARN. | `string` | **Required** | Yes |
| local_resources | `{ type, identifier }` list. | `list(object({...}))` | `[]` | No |
| remote_resources | `{ type, identifier }` list. | `list(object({...}))` | `[]` | No |
| tags | Additional tags. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| id | Monitor ID. | No |
| arn | Monitor ARN. | No |
| name | Rendered monitor name. | No |

[Documentation index](../../../../../docs/README.md)
