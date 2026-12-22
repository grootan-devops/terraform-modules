# AWS CloudWatch Internet Monitor Module

Creates one Amazon CloudWatch Internet Monitor monitor that measures internet performance and
availability for an explicit list of VPCs. The monitor is named `<application>-<environment>-<name>`.
Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

```text
caller
  |  application, environment, name, resources (VPC ARNs), optional s3 delivery
  v
observability/cloudwatch/internet-monitor
  `-- aws_internetmonitor_monitor.this   <application>-<environment>-<name>
        resources                -> listed VPCs only
        internet_measurements    -> caller-owned S3 bucket (optional)
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_internetmonitor_monitor.this` | Owned | Always created. |
| S3 log bucket | Referenced | Caller-owned. The module never creates or policies it. |
| VPCs | Referenced | Listed by ARN. |

Alarms are not created in this release (standard 03 section 3.1 deferred). Backup is not applicable
because the module owns no data store (standard 03 section 3.2).

### Security & Compliance Guardrails

- **Scope.** The monitor covers only the VPC ARNs in `resources`. `resources` must be non-empty, so the
  module never builds an account-wide monitor.
- **Encryption at rest.** The monitor resource has no customer managed key argument, so this module takes
  no `kms_key_arn` (standard 03 section 3.3 exception by service capability). Measurement logs written to
  S3 are encrypted by the bucket the caller owns.
- **No secrets.** The module handles no credentials.
- **Plan-time checks.** VPC ARN shape, traffic percentage 1-100, `max_city_networks_to_monitor` at least 1,
  status `ACTIVE` or `INACTIVE`, S3 bucket name shape, log delivery status, environment set, tag limits.
- Reference: [Internet Monitor user guide](https://docs.aws.amazon.com/internet-monitor/latest/userguide/what-is-internet-monitor.html).

### Quotas

Monitors per account and VPCs per monitor are AWS quotas. Check the Internet Monitor quota page for your
Region; the module does not read quotas at plan time (standard 8.9).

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
| resources | VPC ARNs to monitor. Non-empty. | `set(string)` | **Required** | Yes |
| tags | Additional tags. | `map(string)` | `{}` | No |
| traffic_percentage_to_monitor | 1 to 100. | `number` | `null` | No |
| max_city_networks_to_monitor | Minimum 1. | `number` | `null` | No |
| status | `ACTIVE` or `INACTIVE`. | `string` | `null` | No |
| internet_measurements_s3 | `bucket_name`, `bucket_prefix`, `log_delivery_status` (`ENABLED` or `DISABLED`). | `object({...})` | `null` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| id | Monitor name. | No |
| arn | Monitor ARN. | No |
| name | Rendered monitor name. | No |

[Documentation index](../../../../../docs/README.md)
