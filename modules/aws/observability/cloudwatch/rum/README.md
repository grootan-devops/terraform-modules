# AWS CloudWatch RUM App Monitor Module

Creates one Amazon CloudWatch Real User Monitoring (RUM) app monitor for one web domain. The app monitor
collects client-side telemetry (errors, performance, HTTP) from browsers that load the RUM snippet, using a
Cognito identity pool for guest credentials. The app monitor is named `<application>-<environment>-<name>`.
Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

```text
caller
  |  application, environment, name, domain, identity_pool_arn, telemetry settings
  v
observability/cloudwatch/rum
  `-- aws_rum_app_monitor.this   <application>-<environment>-<name>
        domain                 -> one web domain
        app_monitor_configuration
          identity_pool_id     -> derived from identity_pool_arn
          guest_role_arn       -> optional
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_rum_app_monitor.this` | Owned | Always created. |
| Cognito identity pool | Referenced | Caller-owned. The module does not create one. |
| Guest IAM role | Referenced | Optional, caller-owned. |
| Web domain | Referenced | Named by input only. |

Alarms are not created in this release (standard 03 section 3.1 deferred). Backup is not applicable
because the module owns no data store (standard 03 section 3.2).

### Security & Compliance Guardrails

- **No default identity pool.** The caller passes `identity_pool_arn`. The module creates no pool and no role.
- **Encryption at rest.** The app monitor resource has no customer managed key argument, so this module takes
  no `kms_key_arn` (standard 03 section 3.3 exception by service capability). RUM events are stored by the
  service in CloudWatch Logs.
- **Guest access.** A guest role is optional. Grant it only the RUM put-events permission the snippet needs.
- **Client-side data.** Telemetry can include page URLs and error text. Use `excluded_pages` for pages that
  carry personal data.
- **Plan-time checks.** Domain shape (no scheme or path), identity pool ARN shape, guest role ARN shape,
  session sample rate 0 to 1, telemetry values, environment set, tag limits.
- Reference: [CloudWatch RUM user guide](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CW-RUM.html).

### Quotas

App monitors per account and events per second are AWS quotas. Check the RUM quota page for your Region; the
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
| domain | Host name, no scheme or path. | `string` | **Required** | Yes |
| identity_pool_arn | Cognito identity pool ARN. | `string` | **Required** | Yes |
| guest_role_arn | IAM role ARN for guests. | `string` | `null` | No |
| session_sample_rate | 0 to 1. | `number` | `0.1` | No |
| telemetries | Subset of `errors`, `performance`, `http`. | `set(string)` | `["errors", "performance"]` | No |
| enable_xray | Trace with X-Ray. | `bool` | `false` | No |
| cw_log_enabled | Send events to CloudWatch Logs. | `bool` | `true` | No |
| allow_cookies | Allow session cookies. | `bool` | `true` | No |
| included_pages | URL patterns to monitor. | `list(string)` | `[]` | No |
| excluded_pages | URL patterns to exclude. | `list(string)` | `[]` | No |
| tags | Additional tags. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| id | App monitor ID (`app_monitor_id` in the plan). | No |
| arn | App monitor ARN. | No |
| name | Rendered app monitor name. | No |

[Documentation index](../../../../../docs/README.md)
