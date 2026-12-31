# AWS CloudWatch Cross-Account Observability Module

Shows the metrics, logs and traces of many accounts in one **monitoring account**, so that nobody has to switch accounts to
find a problem. It uses the CloudWatch Observability Access Manager (OAM).

- The monitoring account has a **sink**. It says who may share, and what.
- Every other account has a **link** to that sink. It says what this account shares.

Two more parts **copy** logs, for when seeing them is not enough:

- `log_receivers`: a stream here takes log lines that other accounts and organizations send, each account for itself.
- `central_logs`: one rule copies the logs of a whole organization, from many Regions, into one account.

With only the required inputs it creates nothing. With `sink` and `links` the data stays in its own account.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `account` |
| Create it | The sink, receivers and central logs once in the account that looks, a link in each other account |
| Price while idle | None |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `links[*].sink_arn` | `observability/cloudwatch/cross-account-observability` `sink_arn` | The sink of the monitoring account |
| `log_receivers[*].target_arn` | `analytics/firehose` `arn`, `analytics/kinesis` `arn` | Where log lines of other accounts go |
| `log_receivers[*].kms_key.arn` | `security/kms` `arn` | Writes to the encrypted stream |
| `central_logs[*].kms_key_arn` | `security/kms` `arn` | Encrypts the copies. The key is in the account and Region that gets them |

## Used by

| Output | Goes to |
| --- | --- |
| `log_receiver_arns` | `observability/cloudwatch/log-group` `subscription_filters[*].destination_arn` |
| `sink_arn` | `observability/cloudwatch/cross-account-observability` `links[*].sink_arn` |

## Values by environment

Give lower and higher environments an own sink when not everybody who sees dev may see the logs of prod.

## Architecture & Managed Resources

```mermaid
flowchart LR
  subgraph source[Account that shares]
    data[Metrics, logs, traces] --> link["aws_oam_link.this[label]"]
  end
  subgraph monitoring[Monitoring account]
    sink["aws_oam_sink.this[0]"]
    policy["aws_oam_sink_policy.this[0]"] -->|allowed_sources, share| sink
    sink --> view[Dashboards, alarms, Logs Insights]
  end
  linksin[links] --> link
  sinkin[sink] --> sink
  sink -->|sink_arn| linksin
  link --> sink
  filter["subscription_filters of log-group, in another account"] -->|log lines| receiver["aws_cloudwatch_log_destination.this[label]"]
  receiver --> stream[Your Firehose or Kinesis stream]
  org[Log groups of the organization] --> rule["aws_observabilityadmin_centralization_rule_for_organization.this[label]"] --> copy[Log groups in one account]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_oam_sink.this[0]` | When asked | `sink` |
| `aws_oam_sink_policy.this[0]` | With the sink | `sink.allowed_sources`, `sink.share` |
| `aws_oam_link.this["<label>"]` | One per entry | `links` |
| `aws_cloudwatch_log_destination.this["<label>"]` and its policy | One per entry | `log_receivers` |
| `module.receiver_role[0]` (`security/iam/role`) | With `log_receivers`, without `receiver_role.role` | `log_receivers`, `receiver_role` |
| `terraform_data.region` | Always. It remembers the Region for the name of the role. Nothing in AWS | - |
| `aws_observabilityadmin_centralization_rule_for_organization.this["<label>"]` | One per entry | `central_logs` |

The sink is named `<application>-<environment>-<name>`.

### Choosing inputs

In the **monitoring account** set `sink`. AWS recommends an account of its own for this.

| Who may share | `sink.allowed_sources` |
| --- | --- |
| Some accounts | `["444455556666", "777788889999"]` |
| The whole organization, also new accounts | `["o-a1b2c3d4e5"]` |
| One OU and the OUs below it, also new accounts | `["o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/"]`. The `/` at the end is needed |

In **every other account** set `links`.

| You need | Set in an entry of `links` |
| --- | --- |
| To share metrics and logs | Only `sink_arn` |
| To share more | `share`, see the table below |
| Only some log groups | `log_group_filter = "LogGroupName LIKE '/orders/%'"` |
| Only some metrics | `metric_filter = "Namespace IN ('AWS/SQS', 'Orders')"` |
| Another name in the monitoring account | `account_label`. `$AccountName`, `$AccountEmail` and `$AccountEmailNoDomain` work too |
| Two monitoring accounts, such as operations and security | Two entries, at most 5 |

What you can put in `share`, on both sides:

| Value | Shares |
| --- | --- |
| `metrics` | CloudWatch metrics |
| `logs` | Log groups |
| `traces` | X-Ray traces |
| `application_signals` | Services and service level objectives. Share `metrics`, `logs` and `traces` too, or a part stays empty |
| `application_insights` | Applications of Application Insights. Share `metrics`, `logs` and `traces` too |
| `internet_monitors` | Internet monitors of `network-monitoring`. Share `metrics` and `logs` too |

- **The sink must allow everything that a link shares**, or AWS refuses the whole link. Add it to the sink first.
- A filter takes `=`, `!=`, `IN`, `NOT IN`, `LIKE` and `NOT LIKE`, joined by at most five `AND` or `OR`. `LIKE` finds
  only the
  start of a name, so `%` comes at the end.
- **A link does not come by itself.** `allowed_sources` with an organization only allows it. Call the module in each
  account, or
  let AWS CloudFormation StackSets create the link in new accounts.

### See logs, receive them, or copy all

| You need | Use | Works for |
| --- | --- | --- |
| To look at logs and metrics of other accounts | `sink` and `links`. Nothing is copied | Accounts, units and organizations, in one Region |
| Log lines in a bucket or a tool, as they arrive | `log_receivers`, and `subscription_filters` there | Any account and **several organizations**. Call the module once in each Region that has logs: the receiver must be there, and its stream may be in another Region |
| A copy of all logs in one account, without work in each account | `central_logs` | **One organization**, many Regions |

**Receive logs.** Give the output `log_receiver_arns` to the other accounts. They set it as `destination_arn` in `subscription_filters` of
[`log-group`](../log-group/README.md). An account that is allowed only through `organization_ids` also needs `role_arn` there: a role of its
own that `logs.amazonaws.com` may assume, and that may use `logs:PutLogEvents` on the ARN of **its own log group** with `:*` at the end.

**Copy all logs.** Call it in the management account, or in the account that is the delegated administrator for CloudWatch. Turn on trusted
access for CloudWatch once in the console: then AWS also makes the role it needs. Only new log lines are copied, not old ones.

- The key must be in the account and Region that get the copy, let `logs.<region>.amazonaws.com` use it, and have the tag `LogsManaged = true`.
- `log_group_name` can use `${source.accountId}`, `${source.region}`, `${source.logGroup}` and `${source.org.id}`. In Terraform write them with
  two dollar signs. Without it, groups with the same name in two accounts become one.
- **Masked data arrives unmasked**, see [Private data in the copies](#private-data-in-the-copies).
- **Set an end date for the copies yourself.** AWS makes their log groups, this module cannot set one, and by default a log group keeps logs for ever.
  Run this in the account that gets the copies, once for each Region, with at least 30 days:

```bash
aws logs put-account-policy --policy-name central --policy-type RETENTION_POLICY \
  --policy-document '{"retentionInDays": 90, "enforcementMode": "RETROACTIVE"}' \
  --selection-criteria 'LogGroupNamePrefix="/central/"'
```

#### Private data in the copies

`data_protection` of a log group hides private data only when somebody reads it. `central_logs` copies the original line, so `***` at the source is readable text in the central account.
AWS can keep the mask on the copies, but provider 6.75.0 has no input for it. **Until then:**

1. Best: write no private data into logs.
2. **Set the same mask in the account that gets the copies**, in every Region that gets some. Use `log_policies` of [`account-settings/cloudwatch`](../../../account-settings/cloudwatch/README.md) with
   `DATA_PROTECTION_POLICY` and the same data identifiers, before you turn on `central_logs`: a mask hides only lines that arrive after it. It also counts for log groups that AWS makes
   later. **Try it with one test line first:** AWS does not say that it also masks copied lines.
3. Give `logs:Unmask` to nobody there, and let only a few people read these logs.
4. Leave log groups with private data out: `log_groups = "LogGroupName NOT LIKE '/orders/%'"`.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | That is what the module does: `sink` and `links` to look, `log_receivers` and `central_logs` to copy. Several organizations: list them in `sink.allowed_sources` and `log_receivers[*].organization_ids` |
| Create it in another Region | One call for each Region, for the sink and the links: `providers = { aws = aws.<alias> }`. AWS allows one sink for each account and Region |
| Copy it to other Regions | `central_logs` copies logs out of many Regions, and `backup` keeps a second copy. A link works inside one Region, but dashboards can show several |

### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_oam_sink` | `name` | Built from the name |
| `aws_oam_sink_policy` | `sink_identifier` | The sink of the module |
| | `policy` | `sink.allowed_sources` and `sink.share` |
| `aws_oam_link` | `sink_identifier` | `links[*].sink_arn` |
| | `resource_types` | `links[*].share` |
| | `label_template` | `links[*].account_label` |
| | `link_configuration` | `links[*].log_group_filter` and `.metric_filter` |
| `aws_cloudwatch_log_destination` | `name`, `target_arn`, `role_arn` | The label, `log_receivers[*].target_arn`, `receiver_role` |
| `aws_cloudwatch_log_destination_policy` | `destination_name`, `access_policy`, `force_update` | `log_receivers[*].account_ids` and `.organization_ids` |
| `aws_observabilityadmin_centralization_rule_for_organization` | `rule_name` | The label |
| | `source`: `scope`, `regions`, `source_logs_configuration`, `source_metrics_configuration` | `central_logs[*].from`, `.from_regions`, `.log_groups`, `.include_encrypted`, `.metrics` |
| | `data_source_selection_criteria` | Not an input: `log_groups` does it |
| | `destination`: `account`, `region`, `logs_encryption_configuration`, `backup_configuration`, `log_group_name_configuration` | `central_logs[*].to_account_id`, `.to_region`, `.encryption`, `.kms_key_arn`, `.backup`, `.log_group_name` |
| | `tag_propagation_configuration` | Not an input: it needs one more role, and tags are on the source |
| All with tags | `tags` | `tags` |
| All | `region`, `timeouts` | Not an input: the Region of the provider and the defaults |

### What Terraform does not show

- Which accounts are linked. Look in the monitoring account under CloudWatch, Settings, or use
  `aws oam list-attached-links --sink-identifier <ARN>`.
- Old metric names. A metric appears in the monitoring account after its first new value.

## Security & Compliance Guardrails

- **Nobody can link without permission.** `allowed_sources` takes accounts, an organization or an OU, never everybody.
- **Both sides limit what is shared.** `share` on the sink is the most, `share` on the link is what the account gives. The
  default on both is only metrics and logs.
- **Logs can hold personal data.** Everybody who may read logs in the monitoring account then reads them. Use
  `log_group_filter`, and `data_protection` of `log-group`, which does not mask the copies of `central_logs`.
- The monitoring account can only read. It cannot change anything in the other accounts.
- `Resource = "*"` in the policy means the sink that the policy is on. AWS writes it this way.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | A sink and a link store no data. The copies of `central_logs` need your key, `central_logs[*].kms_key_arn`, or `encryption = "aws_key"`. A receiver uses the key of its stream. |
| Deletion protection | AWS has no such switch. It refuses to delete a sink that still has links. |
| Backup | Not applicable: the code is the only copy that is needed. |
| High availability | Managed by AWS in the Region. |
| Logging | The module creates no log group. CloudTrail records the calls. |
| Alarms | None. OAM publishes no metric. Alarms on metrics of other accounts are in the [complete example](examples/main.tf). |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | The policies of the sink and of the receivers name who may connect. The role of the receivers may only write into their streams. |
| Public access | Only the accounts or organization that you name. |
| Secrets | None. |
| Cost | Looking is free for metrics and logs, and the first copy of traces is free. `log_receivers` costs what the stream costs. `central_logs`: the first copy is free, you pay for storage, which grows until you set an end date, and for `backup` as a second copy. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources or arguments was deprecated in the provider.

Sharing metrics, logs and Application Signals costs nothing extra, and the first copy of the traces is free. Queries and
alarms
in the monitoring account have their normal [price](https://aws.amazon.com/cloudwatch/pricing/).

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

Four accounts in one Region. All IDs are placeholders.

| Module | Account | Does |
| --- | --- | --- |
| `monitoring` | Platform, `111122223333` | Allows one OU and one more account to share everything |
| `security_monitoring` | Security, `222233334444` | Allows the whole organization to share logs |
| `orders` | `444455556666`, in the OU | Shares a part with the platform, and its audit logs with security |
| `payments` | `777788889999`, outside the OU | Shares all metrics and logs with the platform |
| `log_archive` | Security | Takes log lines of two organizations, and copies the logs of all functions of one organization. The role that writes has a boundary |
| `dashboard`, `alarms` | Platform | Use metrics of the other accounts, with `account_id` |

- The SNS topic, the Firehose stream and the key must exist already.
- Here one Terraform run reaches all accounts. With one state for each account, pass the `sink_arn` as a variable.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `sink` | Only in the monitoring account: `{ allowed_sources, share = ["metrics", "logs"] }`. | `object({...})` | `null` | No |
| `links` | Only in an account that shares: label to `{ sink_arn, share = ["metrics", "logs"], account_label = "$AccountName", log_group_filter = null, metric_filter = null }`. At most 5. | `map(object({...}))` | `{}` | No |
| `log_receivers` | Only in an account that collects logs: label to `{ target_arn, account_ids = [], organization_ids = [], kms_key = { arn } }`. | `map(object({...}))` | `{}` | No |
| `receiver_role` | `{ role = { arn }, managed_policy_arns = [], permissions_boundary_arn }` for the role that writes into these streams. | `object({...})` | `{}` | No |
| `central_logs` | Only in the management account or the delegated administrator: label to `{ from, from_regions, to_account_id, to_region, log_groups = "*", include_encrypted = true, log_group_name, encryption = "customer_key", kms_key_arn, backup = { region, kms_key_arn }, metrics = false }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `sink_arn` | ARN of the sink, or null. Used by `links` in the other accounts. | No |
| `link_arns` | Label to the ARN of the link. | No |
| `log_receiver_arns` | Label to the ARN of the destination, for `subscription_filters` in the other accounts. | No |
| `central_log_rule_arns` | Label to the ARN of the rule. | No |

`sink_arn` is ready only after the policy is on the sink.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name` in the monitoring account | **Replaces the sink.** AWS refuses it while a link exists |
| `sink.allowed_sources` | In place, for new links and changes. Remove the link too, to stop an account that is already linked |
| `sink_arn`, `account_label` or a label of `links` | Replaces the link. The data is missing for a moment |
| Taking `log_group_filter` or `metric_filter` away | Set it to `"*"` and apply, then remove the line. Removing it at once may leave the filter in AWS |
| Everything else | In place |

To remove everything, delete the links first, then the sink.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| A link is refused | The account is not in `allowed_sources`, or the link shares something that the sink does not allow | Change the sink first, then apply the link |
| Access denied for `logs:Link`, `cloudwatch:Link` and similar | The role that runs Terraform in the sharing account needs one such action for each kind of data | Allow `cloudwatch:Link`, `logs:Link`, `xray:Link`, `application-signals:Link`, `applicationinsights:Link` or `internetmonitor:Link` |
| A second sink is refused | AWS allows one for each account and Region | Import the old one, or delete it |
| The sink cannot be deleted | An account is still linked | Remove the links in those accounts |
| Somebody sees nothing in the monitoring account | Their role may not read OAM | Allow `oam:Get*` and `oam:List*`, and the normal CloudWatch read rights |

### Sandbox test

`tests/sandbox` creates a sink in one account and a link with both filters in a second one. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Set `sandbox_source_role_arn` to a role in the second account that you may assume, with
  `-var sandbox_source_role_arn=<ARN>`.
- **The first account must not have a sink in this Region**, because AWS allows only one.
- It costs nothing and leaves nothing behind. It does not test an organization or an OU.

## AWS References

- Cross-account observability:
  <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-Unified-Cross-Account.html>
- Set it up, and the filters:
  <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-Unified-Cross-Account-Setup.html>
- Sink policy: <https://docs.aws.amazon.com/OAM/latest/APIReference/API_PutSinkPolicy.html>
- Link: <https://docs.aws.amazon.com/OAM/latest/APIReference/API_CreateLink.html>
