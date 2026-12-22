# AWS CloudWatch Evidently Module

Creates one Amazon CloudWatch Evidently project and its feature flags and evaluation segments. A
feature has typed variations (boolean, long, double or string) and a default variation that users
receive when no launch or experiment is running. Launches and experiments are not created by this
module; they are added in another stack or by the application team.

> **Deprecated upstream.** In `hashicorp/aws` v6.75.0 every `aws_evidently_*` resource is marked
> deprecated ("Use AWS AppConfig feature flags instead"). This module is built as planned (row 5.22)
> and validates with warnings. Before adopting it for new work, confirm with the team whether to
> move the flags to `management/appconfig` (row 5.15) instead.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0 (with the deprecation warnings).

### Architecture & Managed Resources

- `aws_evidently_project` (one per call), named `<application>-<environment>-<name>`, with optional
  `data_delivery` to one CloudWatch Logs log group or one S3 bucket.
- `aws_evidently_feature` (one per `features` key). Variations, default variation, evaluation
  strategy and entity overrides are passed through after validation.
- `aws_evidently_segment` (one per `segments` key). The pattern is a JSON string.

Owned: the project, its features and its segments. Referenced: the evaluation log group or S3 bucket
(inputs, created by the caller).

### Security & Compliance Guardrails

- **Encryption: no customer key (standard 3.3 exemption).** Evidently projects, features and segments
  have no customer managed KMS key argument in provider 6.75.0. The module takes no `kms_key_arn`.
  Evaluation events are encrypted by the destination: for a log group, create it with
  `observability/cloudwatch/log-group` and its `kms_key_arn`; for S3, use a bucket with SSE-KMS
  under the caller's own module.
- **No key is created**, and the module attaches nothing to any role.
- **Evaluation events are opt-in.** Without `data_delivery`, Evidently keeps events only for
  experiment results and does not store them.
- **Feature values are validated.** Each variation holds exactly one typed value, all variations of
  a feature share a type, and default and override names must exist.
- Source: [CloudWatch Evidently](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-Evidently.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.9.0 |
| aws | >= 6.75.0 |

## Usage Examples

### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf). One boolean flag and no event storage.
Replace `<version>` with the release tag your stack pins.

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf). Evaluation events go to a caller-owned
log group, with a boolean feature (entity override), a long feature and a segment.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | Application label. Letters, digits, `_`, `.`, `-`. | `string` | **Required** | Yes |
| environment | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| name | Component name. Rendered project name `<application>-<environment>-<name>`, 127 characters or fewer. | `string` | **Required** | Yes |
| tags | Additional tags. Governance tags are merged last. | `map(string)` | `{}` | No |
| description | Project description. | `string` | `null` | No |
| data_delivery | One destination: `cloudwatch_logs_log_group`, or `s3_bucket` with optional `s3_prefix`. | `object({...})` | `null` | No |
| features | Map of feature name to `description`, `default_variation`, `evaluation_strategy` (`ALL_RULES` or `DEFAULT_VARIATION`), `entity_overrides` and `variations` (map of name to exactly one typed value). | `map(object({...}))` | `{}` | No |
| segments | Map of segment name to `description` and `pattern` (JSON string). | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| id | Project ARN (the provider sets the ID to it). | No |
| arn | ARN of the Evidently project. | No |
| name | Rendered project name. | No |
| feature_arns | Map of feature name to feature ARN. | No |
| segment_arns | Map of segment name to segment ARN. | No |

## Plan-time Validation

- `environment` is one of dev, staging or prod.
- Rendered project name is 127 characters or fewer, and each part is letters, digits, `_`, `.` or `-`.
- `data_delivery` names exactly one destination, and `s3_prefix` only with `s3_bucket`.
- Each variation sets exactly one typed value, and one feature uses one value type.
- `default_variation` and `entity_overrides` values name existing variations.
- `evaluation_strategy` is `ALL_RULES` or `DEFAULT_VARIATION`.
- Segment patterns are valid JSON.
- Account quotas on projects and features are not checked at plan time (file 08 section 8.9).

## Lifecycle and Known Caveats

- Renaming a feature or segment key replaces it. Evaluation clients that use the old name must be
  updated in the same change.
- Removing a feature while clients still call it makes evaluations fall back to their own defaults.
  Remove a feature only after the application stops evaluating it.
