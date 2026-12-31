# AWS CloudWatch Account Settings Module

CloudWatch settings that apply to a whole account in one Region: policies for all log groups, cheaper log storage, tags on
metrics and logs, log pipelines, logs as S3 tables, and traces in CloudWatch (Transaction Search).

With only the required inputs it creates nothing. Each input turns on one setting.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `account` |
| Create it | Once for each account and Region |
| Price while idle | None. Each part has a price by size |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `log_policies[*].document` | `analytics/firehose` `arn`, `security/iam/role` `arn` | Sends all logs of the account to one place |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the tables with logs |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

No other module takes an output of this one yet.

## Values by environment

It works on the logs of every environment. `selection_criteria` can leave out log groups by their name, such as those with `-dev-`.

## Architecture & Managed Resources

```mermaid
flowchart LR
  lp[log_policies] --> pol["aws_cloudwatch_log_account_policy.this[label]"] --> lg[All log groups of the Region]
  st[log_storage_tier] --> tier[aws_cloudwatch_log_storage_tier_policy.this] --> lg
  ts[transaction_search] --> trace[aws_xray_trace_segment_destination.this] --> spans[Log group aws/spans]
  te[telemetry_enrichment] --> enr[aws_observabilityadmin_telemetry_enrichment.this]
  ot[otel_enrichment] --> otel[aws_cloudwatch_otel_enrichment.this]
  otel -->|needs| enr
  rm[resource_metrics] --> met["aws_cloudwatch_resource_metrics_configuration.this[label]"]
  pi[pipelines] --> pipe["aws_observabilityadmin_telemetry_pipeline.this[name]"]
  s3[s3_tables] --> tab[aws_observabilityadmin_s3_table_integration.this]
  tab --> src["aws_cloudwatch_log_s3_table_integration_source.this[name/type]"]
  kms[security/kms] -->|kms_key_arn| tab
  role["module.role: security/iam/role"] --> pipe
  role --> tab
  pol -->|metrics| alarms[module.alarms]
  pipe -->|metrics| alarms
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_cloudwatch_log_account_policy.this["<label>"]` | One per entry | `log_policies` |
| `aws_cloudwatch_log_storage_tier_policy.this[0]` | When set | `log_storage_tier` |
| `aws_xray_trace_segment_destination.this[0]` | When set | `transaction_search` |
| `aws_cloudwatch_log_resource_policy.traces[0]` | With `enabled = true`. Lets X-Ray write the traces, only for this account | `transaction_search` |
| `aws_xray_indexing_rule.this[0]` | When set | `transaction_search.indexed_percent` |
| `aws_observabilityadmin_telemetry_enrichment.this[0]` | When asked | `telemetry_enrichment` |
| `aws_cloudwatch_otel_enrichment.this[0]` | When asked | `otel_enrichment` |
| `aws_cloudwatch_resource_metrics_configuration.this["<label>"]` | One per entry | `resource_metrics` |
| `aws_observabilityadmin_telemetry_pipeline.this["<name>"]` | One per entry | `pipelines` |
| `aws_observabilityadmin_s3_table_integration.this[0]` | When asked | `s3_tables`, `encryption`, `kms_key_arn` |
| `aws_cloudwatch_log_s3_table_integration_source.this["<name>/<type>"]` | One per source | `s3_tables.sources` |
| `module.role["<use>"]` (`security/iam/role`) | One for each pipeline with `data_source`, and one for S3 tables | The same inputs |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `module.alarms`: `aws_cloudwatch_metric_alarm` | One per alarm | `alarms` |

### Choosing inputs

| You need | Use | Cost |
| --- | --- | --- |
| Cheaper storage for logs that nobody reads | `log_storage_tier = "INTELLIGENT_TIERING"` | Free to turn on. Logs that nobody read for 30 days, and again after 90 days, cost less |
| Personal data hidden in every log group | `log_policies` with `DATA_PROTECTION_POLICY` | Free for the class Standard, charged for each GB in Infrequent Access |
| All logs sent to one place | `log_policies` with `SUBSCRIPTION_FILTER_POLICY` | The destination costs money |
| Traces of AgentCore agents and other apps, searchable in CloudWatch | `transaction_search = { enabled = true }` | **Charged** for each GB of traces, for all apps of the account that send traces to X-Ray, and for `indexed_percent` above 1 |
| Metrics grouped by your own tags | `telemetry_enrichment` | AWS lists no price for it |
| Metrics of AWS services in PromQL | `otel_enrichment` | **Charged** for each GB that gets a tag |
| Detailed metrics of an ElastiCache group | `resource_metrics` | **Charged** |
| Logs changed or renamed while they arrive | `pipelines` | No charge above the normal price of logs |
| Logs in Athena or Redshift, for as long as the log group keeps them | `s3_tables` | No storage charge. Reading them is charged by S3 |

One log group only? Use `observability/cloudwatch/log-group`.

This module does not turn on logs of other AWS services, such as VPC flow logs or WAF logs. Turn them on in the module of
that service, so each one has its own log group, key and retention.

Most settings exist once for each account and Region, so call this module once for each account and Region.

### Log policies

`document` is JSON, so use `jsonencode`. `selection_criteria` says which log groups are covered. Without it the policy
covers all.

| `type` | `document` | `selection_criteria` | At most |
| --- | --- | --- | --- |
| `DATA_PROTECTION_POLICY` | Two statements, see the [complete example](examples/main.tf) | None | 1 |
| `SUBSCRIPTION_FILTER_POLICY` | `{ DestinationArn, RoleArn, FilterPattern, Distribution }` or `{ OtlpDestination, FilterPattern }` | `LogGroupName NOT IN ["/a", "/b"]` | 1 |
| `FIELD_INDEX_POLICY` | `{ Fields = ["a"], FieldsV2 = { b = { type = "FACET" } } }` | `LogGroupNamePrefix="/a"`, or `DataSourceName` and `DataSourceType` joined by `AND` | 1 for all, or 20 for prefixes and 20 for data sources |
| `TRANSFORMER_POLICY` | `[{ parseJSON = {} }, ...]` | `LogGroupNamePrefix="/a"` | 1 for all, or 20 |
| `METRIC_EXTRACTION_POLICY` | `{ EmbeddedMetricFormat = { Status = "Disabled" } }` | `LogGroupNamePrefix NOT IN ["/a"]`, also `LogGroupName` and `IN` | 1 for all, or 5 |

- **Exclude the log group of the destination from a subscription**, or its own logs go round in circles.
- **`METRIC_EXTRACTION_POLICY` stops Container Insights and Application Signals**, unless you exclude
  `/aws/containerinsights`, `/aws/ecs/containerinsights` and `/aws/application-signals/data`.
- Prefixes of two policies of the same type must not overlap: `/a` and `/a/b` do.
- A log group with its own transformer or index policy ignores the one of the account, except an index policy for a data source. Masking and
  subscriptions add up.

### Pipelines from S3 or another company

A pipeline with `body` that reads from S3, Okta or another company needs a log group that exists and allows it, or AWS drops the logs. Make it
first with `observability/cloudwatch/log-group`, and write its name into the sink. Pipelines for metrics need nothing.

```hcl
producers = {
  pipelines = {
    service     = "telemetry-pipelines.observabilityadmin.amazonaws.com"
    source_arns = ["arn:aws:observabilityadmin:us-east-1:111122223333:telemetry-pipeline/*"]
  }
}
```

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Does not apply: the settings change only their own account |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. The key must be in the same Region |
| Copy it to other Regions | Not supported: AWS has no copy for these settings. Use one call for each Region |

### Argument coverage

Every argument of the eleven resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_cloudwatch_log_account_policy` | `policy_name` | Built from the name and the label |
| | `policy_type`, `policy_document` | `type` and `document` in `log_policies` |
| | `selection_criteria` | Same name in `log_policies` |
| | `scope` | Not an input: `ALL` is the only value |
| `aws_cloudwatch_log_storage_tier_policy` | `storage_tier` | `log_storage_tier` |
| `aws_cloudwatch_otel_enrichment` | `include_filter`, `exclude_filter` | `include` and `exclude` in `otel_enrichment` |
| `aws_xray_trace_segment_destination` | `destination` | `transaction_search.enabled` |
| `aws_xray_indexing_rule` | `name` | Not an input: `Default` is the only rule |
| | `rule` | `transaction_search.indexed_percent` |
| `aws_cloudwatch_log_resource_policy` | `policy_name`, `policy_document` | Built by the module |
| | `resource_arn` | Not used: the policy is for two log groups of the account |
| `aws_observabilityadmin_telemetry_enrichment` | None | `telemetry_enrichment` |
| `aws_cloudwatch_resource_metrics_configuration` | `resource_arn`, `metric_selection` | `resource_arn` and `metrics` in `resource_metrics` |
| `aws_observabilityadmin_telemetry_pipeline` | `name` | Key of `pipelines` |
| | `configuration` | `data_source` and `processors`, or `body`, in `pipelines` |
| `aws_observabilityadmin_s3_table_integration` | `role_arn` | Built by the module |
| | `encryption` | `encryption` and `kms_key_arn` |
| `aws_cloudwatch_log_s3_table_integration_source` | `integration_arn`, `data_source` | `s3_tables.sources` |
| All with tags | `tags` | `tags` |
| All | `region` | Not an input: the Region of the provider |
| All with it | `timeouts` | Not an input: the defaults are enough |

### What this module cannot set

AWS has these settings, but provider 6.75.0 does not.

| Setting | What happens |
| --- | --- |
| `RETENTION_POLICY`, one retention for all log groups | Set `retention_in_days` on each log group |
| Your own key for the traces in `aws/spans` | CloudWatch uses its own key. Set yours by hand after the first apply: `aws logs associate-kms-key --log-group-name aws/spans --kms-key-id <key ARN>`. It counts for new traces |
| How long traces stay | AWS makes the log groups `aws/spans` and `/aws/application-signals/data`. Set the days by hand: `aws logs put-retention-policy --log-group-name aws/spans --retention-in-days 30` |
| Free `otel_enrichment` without tags | AWS uses the charged level with tags |

### What Terraform does not show

- The tables. Before Athena can read them, connect S3 Tables to AWS analytics services and grant access in Lake Formation.

## Security & Compliance Guardrails

- **Nothing is on by default.** Settings for a whole account are easy to turn on and hard to notice.
- **You can extend or limit each role**: `managed_policy_arns` attaches more policies, `permissions_boundary_arn` sets the upper limit. Both
  are fields of a pipeline with `data_source` and of `s3_tables`.
- **Each role is made for one use.** Only CloudWatch Logs can assume it, only for this account, and a pipeline role can only
  change logs of its own data source.
- **The key is checked before anything is created:** enabled, yours, symmetric, and in the same account and Region.
- **A pipeline changes the logs, and the original is lost.** Do not use one on audit logs.
- Do not put secrets in `pipelines`: AWS does not encrypt the configuration with your key and writes it to CloudTrail.

### Rights to turn on traces

The role that runs Terraform needs more than usual for `transaction_search`: `xray:GetTraceSegmentDestination`, `xray:UpdateTraceSegmentDestination`,
`xray:GetIndexingRules`, `xray:UpdateIndexingRule`, `logs:PutResourcePolicy`, `logs:DescribeResourcePolicies`, `logs:DeleteResourcePolicy`,
`application-signals:StartDiscovery`, `cloudtrail:CreateServiceLinkedChannel`, and the rights to make two log groups and one service-linked role. AWS has the
[whole policy](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Enable-TransactionSearch.html).

### Key policy

The key of `s3_tables` must allow two AWS services. The [complete example](examples/main.tf) has both
statements, for `key_policy_statements` of `security/kms`:

| Statement | Needed for |
| --- | --- |
| `system-tables`: service `systemtables.cloudwatch.amazonaws.com`, limited to your account | Writing the tables |
| `table-maintenance`: service `maintenance.s3tables.amazonaws.com`, limited to the table bucket | Tidying up the tables |

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | S3 tables use your key by default. Nothing else here takes a key. |
| Deletion protection | AWS has none for these settings. |
| Backup | Nothing to back up. S3 tables are no backup: a row goes when its log group no longer keeps it, or is deleted. For longer copies send logs to S3 with a subscription. |
| High availability | All settings are Regional and managed by AWS. |
| Logging | Changes are in CloudTrail. |
| Alarms | Off by default: `alarms = { create = true }`. See [Alarms](#alarms). |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | One role for each use. Add rights with `managed_policy_arns`, limit it with `permissions_boundary_arn`, or bring your own with `role`. |
| Public access | Not public. |
| Secrets | None. |
| Cost | `log_storage_tier` makes old logs cheaper. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources was deprecated in the provider, and the module used none of their deprecated arguments.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

Every input and every kind of setting, with the key, bucket, Firehose stream, role and alarm topic they need. All names
and IDs are
placeholders.

**This one costs money:**

| Part | You pay for |
| --- | --- |
| `log_policies.archive`, `archive_stream`, `archive_bucket` | A copy of all logs: delivery, Firehose and storage. Lower it with `FilterPattern` |
| `otel_enrichment` | Each GB that gets a tag |
| `resource_metrics` | The detailed metrics |
| `transaction_search` | Each GB of traces |
| `s3_tables` | Reading the tables |
| `alarms` | Each alarm |
| `kms` | The key, and its use |

`log_storage_tier`, the other log policies and `telemetry_enrichment` cost nothing extra.

Before you use it:

- `payment-metrics` shows a pipeline with your own configuration, here for OpenTelemetry metrics. It needs no role.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. The whole name has at most 155 characters. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `encryption` | Key of the S3 table bucket: `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. Needed exactly when `s3_tables.create` is true and `encryption` is `customer_key`. | `string` | `null` | No |
| `log_policies` | Label to `{ type, document, selection_criteria = null }`. See [Log policies](#log-policies). | `map(object({...}))` | `{}` | No |
| `log_storage_tier` | `STANDARD` or `INTELLIGENT_TIERING`. `null` changes nothing. | `string` | `null` | No |
| `transaction_search` | `enabled` sends the traces of the account to CloudWatch (`true`) or back to X-Ray (`false`). `indexed_percent`, 0 to 100: how many also get a summary in X-Ray; AWS uses 1 when nobody set it. 1 percent is free, above it AWS charges for each span. `null` changes nothing. | `object` | `null` | No |
| `telemetry_enrichment` | Adds the tags of your resources to metrics and logs. | `bool` | `false` | No |
| `otel_enrichment` | `{ create = false, include = {}, exclude = {} }`. Both map a namespace to metric names, `[]` for all. **Costs money.** | `object({...})` | `{}` | No |
| `resource_metrics` | Label to `{ resource_arn, metrics = [] }`. ElastiCache replication groups only. **Costs money.** | `map(object({...}))` | `{}` | No |
| `pipelines` | Name to `{ data_source = { name, type }, processors = "[]", role = null, managed_policy_arns = [], permissions_boundary_arn = null }`, or `{ body }` for your own configuration. At most 100 steps. | `map(object({...}))` | `{}` | No |
| `s3_tables` | `{ create = false, sources = [{ name = "*", type = "*" }], role = null, managed_policy_arns = [], permissions_boundary_arn = null }`. The default sends all logs. The tables keep a log as long as its log group does. | `object({...})` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `log_policy_names` | Label to the name of the log policy. | No |
| `resource_explorer_view_arn` | View that Resource Explorer creates for telemetry_enrichment. Null when off. | No |
| `pipeline_arns` | Pipeline name to its ARN. | No |
| `s3_table_integration_arn` | ARN of the S3 table integration. Null when off. | No |
| `s3_table_bucket_arn` | ARN of the table bucket with the logs. Null when off. | No |
| `role_arns` | Roles that this module creates: s3-tables and `pipeline-<name>`. | No |
| `alarm_arns` | Alarm key to ARN. Empty when alarms are off. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| Label in `log_policies`, or a part of the name | Replaces the entry |
| `type` or `selection_criteria` of a log policy | Replaces the policy. For a moment there is none |
| Name in `pipelines` | Replaces the pipeline |
| `encryption` or `kms_key_arn` | **Replaces the S3 table integration.** Old logs are not copied again |
| `transaction_search` with `enabled = false` | New traces go to X-Ray again. Old ones stay in `aws/spans` |
| `transaction_search` removed, or `terraform destroy`, while it is on | **Do not do this: new traces get lost.** AWS keeps sending traces to CloudWatch, but the right to write them is gone. Set `enabled = false` and apply first |
| `transaction_search.indexed_percent` removed | The last value stays |
| `log_storage_tier` removed | The Region goes back to `STANDARD` |

### Alarms

| You want | Set in `alarms` |
| --- | --- |
| All alarms | `create = true` |
| No alarms | Nothing, or `create = false` |
| All but one | `disabled = ["vpc-flow-ocsf_warnings"]` |
| Another limit | `thresholds = { transformation_errors = 100 }` |
| A message | `sns_topic_arn`. The topic **and its KMS key** must allow `cloudwatch.amazonaws.com`, as in the [complete example](examples/main.tf) |

| Key | Exists with | Goes off when | Default threshold |
| --- | --- | --- | --- |
| `<pipeline>_errors` | Each entry of `pipelines` | This many errors in 5 minutes | 1 |
| `<pipeline>_warnings` | Each entry of `pipelines` | This many warnings, such as too much data, three times in a row | 1 |
| `subscription_delivery_errors` | `SUBSCRIPTION_FILTER_POLICY` | This many log lines did not arrive, in 5 minutes | 1 |
| `subscription_delivery_throttling` | `SUBSCRIPTION_FILTER_POLICY` | The destination is too slow for this many lines, three times in a row | 1 |
| `transformation_errors` | `TRANSFORMER_POLICY` | Transformers of the account could not read this many lines, in 5 minutes | 1 |

The other settings publish no metric for errors.

**AWS allows 200 alarms with a Metrics Insights query in a Region**, for all modules together, and these are such alarms. Turn off what you do not
need with `disabled`.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `ConflictException` | The setting exists already in this account and Region | Import it, or remove it from the other stack |
| Metrics have no tags in PromQL | `otel_enrichment` without `telemetry_enrichment` | Turn on both |
| `Unsupported resource type` | `resource_metrics` for something other than an ElastiCache replication group | Remove it |
| `INTELLIGENT_TIERING` is refused | Bahrain and the UAE do not have it | Leave `log_storage_tier` null there |

### Sandbox test

`tests/sandbox` turns on most settings and turns them off again. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **Use an empty account.** The settings are for the whole account, and the end of the test turns them off, also if somebody
  had turned them on before.
- `otel_enrichment` and `resource_metrics` are not in it.
- The KMS key stays in "Pending deletion" for 7 days.

## AWS References

- Log policies: <https://docs.aws.amazon.com/AmazonCloudWatchLogs/latest/APIReference/API_PutAccountPolicy.html>
- Intelligent Tiering: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/cwl_intelligent_tier.html>
- S3 tables: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/s3-tables-integration.html>
- Pipeline permissions: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/pipeline-iam-reference.html>
- OTel enrichment filters:
  <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-OTelEnrichment-Filtering.html>
- Transaction Search: <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Enable-TransactionSearch.html>
- Prices: <https://aws.amazon.com/cloudwatch/pricing/>
