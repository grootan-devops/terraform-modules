# AWS CloudWatch Observability Settings Module

Manages the account-level CloudWatch Observability Admin settings for one AWS account: telemetry
evaluation (the switch that lets telemetry rules run, once per account) and telemetry rules (for
example VPC flow logs or EKS audit logs sent to CloudWatch Logs). Each rule is a map entry, so a
stack can add or remove one rule without touching the others.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

- `aws_observabilityadmin_telemetry_evaluation` (one per account, when `evaluation.create = true`).
  Optional Region list (`evaluation.regions` or `evaluation.all_regions`).
- `aws_observabilityadmin_telemetry_rule` (one per `rules` key). Each rule is named
  `<application>-<environment>-<name>-<key>` and carries the four governance tags.

Owned: the evaluation (when created here) and the rules. Referenced: the destination log groups,
which are created by the caller (for example with `observability/cloudwatch/log-group`).

Not in this module:

- Cross-account sharing (OAM sink, sink policy and link). That is `observability/cloudwatch/cross-account-observability`.
- CloudWatch dashboards and metric streams (deferred).
- Organization-wide centralization rules (`aws_observabilityadmin_centralization_rule_for_organization`).
  They need the organization management account and take an optional customer managed key for
  encrypted log groups. Deferred until the key input is designed.
- Source-specific parameter blocks (WAF, CloudTrail, ELB, MSK, VPC flow log parameters beyond the
  destination). Rules that need them are not expressible yet.

### Security & Compliance Guardrails

- **Encryption (standard 3.3 exemption).** Telemetry rules and evaluation have no customer managed
  KMS key argument in provider 6.75.0, so this module takes no `kms_key_arn`. Encrypt the
  destination log groups with a customer managed key in the log-group module (`kms_key_arn`).
- **No key is created.** The module creates no KMS key, grant or policy.
- **Account singleton.** Telemetry evaluation is account-wide. Create it in exactly one stack per
  account (`evaluation.create = true`). Destroying it stops every rule in the account. Stacks that
  only add rules set `create = false`; when the evaluation is not created here, the caller must have
  enabled it first, or the rule apply fails.
- **Drift remediation is opt-in.** `allow_field_updates` (supported for `AWS::EC2::VPC` only) defaults
  to `false`.
- **Retention is an input.** `destination.retention_in_days` has no default; the service default
  applies when it is null. Set it to match your audit requirement.
- Logging: the module's own outputs carry no secrets. Telemetry data itself goes to the destination
  the caller names.
- Source: [CloudWatch Observability Admin](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-Observability-Admin.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

## Usage Examples

### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf). It enables evaluation and one VPC flow log
rule. Replace `<version>` with the release tag your stack pins.

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf). It adds a regional EKS audit rule, a
Region list for evaluation, and a 365-day retention for flow logs.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | Application label. Rendered name and tag value. Letters, digits, `_`, `.`, `-`. | `string` | **Required** | Yes |
| environment | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| name | Component name. Letters, digits, `_`, `.`, `-`. Rendered name `<application>-<environment>-<name>` must be 60 characters or fewer. | `string` | **Required** | Yes |
| tags | Additional tags. Governance tags are merged last. | `map(string)` | `{}` | No |
| evaluation | `create` (false), `all_regions` (false), `regions` (empty set). `all_regions` and `regions` are mutually exclusive. | `object({...})` | `{}` | No |
| rules | Map of key to rule: `telemetry_type` (Logs, Metrics, Traces), `resource_type`, `telemetry_source_types`, `all_regions`, `regions`, `allow_field_updates`, `scope`, `selection_criteria`, `destination` (`destination_type`, `destination_pattern`, `retention_in_days`). | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| rule_names | Map of rule key to telemetry rule name. Empty when `rules` is empty. | No |
| evaluation_status | Telemetry evaluation status when this module creates it. Null otherwise. | No |

The module has no single primary resource, so the baseline `id`, `arn` and `name` outputs (file 04)
are not exported.

## Plan-time Validation

- `telemetry_type` must be Logs, Metrics or Traces.
- `allow_field_updates` requires `resource_type = "AWS::EC2::VPC"`.
- `all_regions` and `regions` are mutually exclusive, both per rule and for evaluation.
- Rule keys are 1 to 39 characters, so the rule name stays within 100 characters.
- The rendered name is 60 characters or fewer.
- A Logs rule with a destination uses `cloud-watch-logs`.
- Account quotas on telemetry rules are not checked at plan time (file 08 section 8.9).

## Lifecycle and Known Caveats

- Changing `name`, `application`, `environment` or a rule key renames the rule, which recreates it.
- Telemetry evaluation can take time to reach `RUNNING`; a rule created before that fails until it does.
  Re-run the apply after the status is `RUNNING`.
- Replacing a rule does not delete the log group it wrote to. Delete log groups in their own module.
