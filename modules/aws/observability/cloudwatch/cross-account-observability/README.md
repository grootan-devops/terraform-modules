# AWS CloudWatch Cross-Account Observability Module

Shares CloudWatch metrics, log groups, X-Ray traces, Application Insights applications and Internet Monitor monitors from source accounts into one monitoring account. The module creates an OAM sink with a sink policy in the monitoring account, and an OAM link in each source account. Each call runs in one account.

### Architecture & Managed Resources

- `aws_oam_sink` (monitoring account, when `sink.create = true`).
- `aws_oam_sink_policy` (monitoring account, when the sink has at least one source account or organization ID). It allows `oam:CreateLink` and `oam:UpdateLink`.
- `aws_oam_link` (source account, when `link.create = true`). It names the sink ARN and the resource types to share, with an optional log group filter and metric filter.

Topology: apply once in the monitoring account with `sink.create = true`. Apply once in each source account with `link.create = true` and `link.sink_arn` set to the sink ARN. The module does not create the source-side resources (metrics, log groups, traces).

Owned: the sink, its policy, and the link. Referenced: the sink ARN (from the monitoring stack) and the source accounts' IDs (inputs).

Decisions:

- No org-wide sink by default. `sink.source_org_id` is opt-in and renders `aws:PrincipalOrgID` on the policy.
- Source accounts are listed by ID. Each is rendered as `arn:<partition>:iam::<id>:root`.
- Resource types are a fixed set (five OAM types); unknown types fail at plan time.
- Filters are passed through; their syntax is AWS's. A filter requires its type in `resource_types`.

Sources:

- [CloudWatch cross-account observability](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-Unified-Cross-Account.html)
- [OAM sink policy and link actions](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-Unified-Cross-Account-Sharing.html)
- [Terraform aws_oam_sink, aws_oam_sink_policy, aws_oam_link](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)

### Security & Compliance Guardrails

- **Encryption (standard 3.3 exemption).** OAM sinks and links have no customer managed KMS key argument, so this module takes no `kms_key_arn`. Metric and log data is encrypted by CloudWatch and CloudWatch Logs in the monitoring account. Set the log group KMS key on the log groups themselves, in their own modules.
- **No IAM users, roles or keys are created.** The module writes only the sink policy, which grants link creation to the listed principals.
- **Least privilege.** The policy grants only `oam:CreateLink` and `oam:UpdateLink`. A source account can then create its own link; it cannot read the sink's data without the sink's own policy and the link's resource types.
- **Organization sharing is opt-in.** Without `source_org_id`, only listed accounts can link.
- **Wildcard resource.** The sink policy uses `Resource: "*"`, the form AWS documents for sink policies. The sink ARN is the only resource the policy can name.
- The link needs `oam:*` permissions in the source account for the caller applying the module. This module does not write those.

### Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

### Usage Examples

#### Minimal Working Example

```hcl
module "observability_sink" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "monitoring"

  sink = {
    create             = true
    source_account_ids = ["111122223333", "444455556666"]
  }
}
```

#### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf): an organization-wide sink in the monitoring account, and a source-account link that shares metrics, log groups and X-Ray traces.

### Failure modes and operations

- A link fails with an authorization error if its account is not in `sink.source_account_ids` and the organization is not in `sink.source_org_id`. Add the account, then re-apply the source stack.
- Deleting the sink removes the policy and breaks every link to it. Destroy links first in the source accounts.
- Account quotas (links per sink, sinks per account) are not checked at plan time. See the AWS CloudWatch quota page.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| application | Application label, first part of the rendered name and the Application tag. | `string` | **Required** | Yes |
| environment | Environment label: dev, staging or prod. | `string` | **Required** | Yes |
| name | Component name. The sink is named `<application>-<environment>-<name>`. | `string` | **Required** | Yes |
| tags | Caller tags merged under the mandatory tags. At most 46. | `map(string)` | `{}` | No |
| sink | Monitoring-account sink: `create`, `source_account_ids`, `source_org_id`. | `object({...})` | `{}` | No |
| link | Source-account link: `create`, `sink_arn`, `resource_types`, `label_template`, `log_group_filter`, `metric_filter`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| id | Sink ARN, or null when `sink.create` is false. | No |
| arn | Sink ARN, or null. | No |
| name | Sink name, or null. | No |
| sink_arn | Sink ARN to pass to `link.sink_arn`. | No |
| link_arns | Map of source account ID to link ARN. Empty when `link.create` is false. | No |
