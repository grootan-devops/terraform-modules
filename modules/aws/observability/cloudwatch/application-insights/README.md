# AWS CloudWatch Application Insights Module

Creates one Amazon CloudWatch Application Insights application over an existing resource group (or
over the whole account when `grouping_type = "ACCOUNT_BASED"`). Application Insights then scans the
group's resources, sets up recommended monitoring when asked, and can open OpsCenter OpsItems and
notify an SNS topic. The module does not create the resource group, the topic or the alarms.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

- `aws_applicationinsights_application` (one per call). Named by `resource_group_name`; the
  rendered name `<application>-<environment>-<name>` is used for the Name tag.

Owned: the application. Referenced: the resource group (input) and the SNS topic (input).

Created by Application Insights, not by this module: CloudWatch alarms, dashboards and log groups for
the group's resources, and the service-linked role. They appear once the application is configured
and are removed by the service when the application is deleted.

### Security & Compliance Guardrails

- **Encryption: no customer key (standard 3.3 exemption).** The application resource has no customer
  managed KMS key argument in provider 6.75.0. The module therefore takes no `kms_key_arn`. The
  resources the service creates are not encrypted with a caller key. This is a documented gap, not an
  omission. Where a caller key is required, put the log groups and the notification topic under
  their own modules (`observability/cloudwatch/log-group`, `integration/sns`) and accept the service's
  own encryption for Application Insights data.
- **No automatic configuration by default.** `auto_config_enabled`, `auto_create`, `cwe_monitor_enabled`
  and `ops_center_enabled` default to `false`. Turning them on is an explicit caller decision.
- **No IAM role is created.** Application Insights uses its service-linked role. The module attaches
  nothing to any role.
- **Account-based grouping is explicit.** `grouping_type = "ACCOUNT_BASED"` builds the application
  from every resource in the account. Use it only when that scope is intended.
- **Topic validation.** `ops_item_sns_topic_arn` is accepted only with `ops_center_enabled = true`.
- Source: [Application Insights](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/cloudwatch-application-insights.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

## Usage Examples

### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf). It monitors an existing resource group with
no automatic configuration. Replace `<version>` with the release tag your stack pins.

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf). It applies recommended configuration,
enables CloudWatch Events monitoring and sends OpsItem updates to a caller-owned SNS topic.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | Application label. Letters, digits, `_`, `.`, `-`. | `string` | **Required** | Yes |
| environment | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| name | Component name. Letters, digits, `_`, `.`, `-`. | `string` | **Required** | Yes |
| tags | Additional tags. Governance tags are merged last. | `map(string)` | `{}` | No |
| resource_group_name | Existing resource group, 1 to 128 characters. Required, including for `ACCOUNT_BASED`. | `string` | **Required** | Yes |
| auto_config_enabled | Configure unmonitored resources in the group. | `bool` | `false` | No |
| auto_create | Apply recommended configuration to every resource in the group. | `bool` | `false` | No |
| cwe_monitor_enabled | Listen to CloudWatch Events for the application's resources. | `bool` | `false` | No |
| grouping_type | `null` (resource group) or `ACCOUNT_BASED`. | `string` | `null` | No |
| ops_center_enabled | Create OpsCenter OpsItems for detected problems. | `bool` | `false` | No |
| ops_item_sns_topic_arn | SNS topic for OpsItem updates. Requires `ops_center_enabled`. | `string` | `null` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| arn | ARN of the Application Insights application. | No |
| id | Resource group name (the provider sets the ID to it). | No |
| name | Resource group name. | No |

## Plan-time Validation

- `environment` is one of dev, staging or prod.
- `grouping_type` is null or `ACCOUNT_BASED`.
- `ops_item_sns_topic_arn` is an SNS ARN and requires `ops_center_enabled = true`.
- `resource_group_name` is 1 to 128 characters of letters, digits, `_`, `.` and `-`.
- Account quotas on Application Insights applications are not checked at plan time (file 08 section 8.9).

## Lifecycle and Known Caveats

- Application Insights runs its discovery after apply. The first configuration can take several
  minutes and may not report every resource at once.
- Deleting the application does not delete the resource group or the SNS topic. Check the account
  after a destroy for CloudWatch resources that Application Insights created.
- Required standard gaps: no alarm child module (Application Insights makes its own alarms), no IAM
  role (service-linked role), and no customer managed key (see Security).
