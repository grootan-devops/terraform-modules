# AWS Lambda Module

One function that runs your code when something happens: with its role, its logs, a fixed address for callers and everything that starts it.

With only the required inputs you get a function on `arm64` with 128 MB, a small starter code, logs for 3 days, your key, and a role that may only write its logs. Nobody else may call it.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | One for each function |
| Price while idle | None. `provisioned_concurrency`, a capacity provider and `pollers` have a price by the hour, and `snap_start` for Python and .NET one for each stored snapshot |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `network.subnet_ids` | `network/vpc` `subnet_ids` | Only when it needs something private, such as a database |
| `network.security_group_ids` | `network/security-group` `id` | Where it may connect to |
| `secrets[*].arn` | `security/secrets-manager` `arn` | Gives the function the ARN, and the right to read the value |
| `inline_policies` | `database/dynamodb` `writer_policy_json`, `integration/sqs` `producer_policy_json`, `integration/sns` `publisher_policy_json`, `integration/ses/sending` `sender_policy_json`, `database/rds/aurora` `connect_policy_json`, `storage/s3/standard` `writer_policy_json` | What the code may use. Any output that ends with `_policy_json` fits |
| `event_sources[*].arn` | `integration/sqs` `arn`, `analytics/kinesis` `arn`, `database/dynamodb` `stream_arn` | What starts it, and it adds the rights by itself |
| `event_sources[*].on_failure.arn` | `integration/sqs` `arn` | Events that failed again and again |
| `async.on_failure.arn` | `integration/sqs` `arn` | The same for calls that wait for no answer |
| `file_system.arn` | `storage/efs` `access_point_arns`, `storage/s3/files` `access_point_arns` | Files that several functions share |
| `code.image.uri` | `compute/ecr` `repository_urls` | The code as a container |
| `deployer.principal_arns` | `security/iam/role` `arn` | The pipeline that may bring new versions |
| `code.s3.bucket` | `storage/s3/standard` `name` | Where your pipeline puts the code |
| `deployer.artifacts.bucket_arn` | `storage/s3/standard` `arn` | The pipeline may write there |
| `deployer.repository_arn.arn` | `compute/ecr` `arns` | The pipeline may push images there |
| `file_system.bucket_arn` | `storage/s3/standard` `arn` | Reads big files of S3 Files directly from the bucket |
| `file_system.bucket_kms_key_arn` | `security/kms` `arn` | The key of this bucket. Without it AWS reads the slow way, and says nothing |
| `kms_key_arn` | `security/kms` `arn` | Encrypts code, settings and logs |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a failed release |

## Used by

| Output | Goes to |
| --- | --- |
| `alias_arn` | 24 inputs of other modules, such as `ai/agentcore/agent` `gateway.targets[*].lambda.arn`, `ai/agentcore/gateway` `interceptors.request.function_arn`, `ai/agentcore/gateway` `targets[*].lambda.arn`, `analytics/athena` `data_catalogs[*].function_arn`, `analytics/firehose` `processing.lambda.arn`, `analytics/pipeline` `stages[*].steps[*].lambda.arn`, `integration/api-gateway/http` `routes[*].lambda.arn`, `integration/api-gateway/rest` `functions[*].arn`. All are in `catalog.json` |
| `arn` | `analytics/redshift` `data_access.function_arns`, `integration/step-functions` `access.functions`, `management/appconfig` `profiles[*].validator_function.arn`, `network/client-vpn` `client_connect.lambda_arn` |
| `role_arn` | `analytics/kinesis` `consumers[*].principal_arns`, `integration/ses/sending` `senders[*].arns`, `storage/efs` `clients[*].role_arns` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `logs.retention_in_days` | `3` | `14` | `30` | `90` |
| `tracing` | `false` | `true` | `true` | `true` |
| `alarms.create` | `false` | `true` | `true` | `true` |

`memory_size` and `timeout` are the same in preprod and prod. `reserved_concurrency` in dev stops a loop from becoming expensive, but a new account has a low limit and AWS may refuse it. `release` with a canary in preprod and prod. `provisioned_concurrency` only in prod, when the first call is too slow.

## Architecture & Managed Resources

```mermaid
flowchart LR
  key[security/kms] -->|kms_key_arn| fn
  pipe[Your pipeline] -->|deployer role| fn
  fn[aws_lambda_function] -->|new version| alias["alias live"]
  src[Queues, streams, Kafka, MQ, DocumentDB] --> esm["aws_lambda_event_source_mapping.this[label]"]
  esm --> alias
  callers[EventBridge, SNS, S3, API Gateway] -->|alias_arn| alias
  url["aws_lambda_function_url.this"] --> alias
  role[module.role] --> fn
  fn --> logs[module.log_group]
  alias -->|async.on_failure| target[Queue, topic or bucket]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_lambda_function.pipeline`, `aws_lambda_alias.pipeline` | By default | `code.managed_by = "pipeline"` |
| `aws_lambda_function.terraform`, `aws_lambda_alias.terraform` | In place of the two above | `code.managed_by = "terraform"` |
| `module.role` ([`security/iam/role`](../../security/iam/role/README.md)), `terraform_data.region` | Always | The inputs that need rights, `managed_policy_arns`, `inline_policies` |
| `module.log_group` ([`observability/cloudwatch/log-group`](../../observability/cloudwatch/log-group/README.md)) | Always | `logs` |
| `aws_lambda_function_recursion_config.this` | Always | `allow_recursion` |
| `aws_lambda_event_source_mapping.this["<label>"]` | Off | `event_sources` |
| `aws_lambda_function_event_invoke_config.this` | Off | `async` |
| `aws_lambda_permission.invoke["<label>"]` | Off | `invoke_permissions` |
| `aws_lambda_resource_policy.this` | Off | `resource_policy` |
| `aws_lambda_function_url.this`, `aws_lambda_permission.url`, `aws_lambda_permission.url_invoke` | Off | `function_url` |
| `aws_lambda_layer_version.this["<label>"]`, `aws_lambda_layer_version_permission.this` | Off | `layers` |
| `aws_lambda_provisioned_concurrency_config.this`, or `.scaled` with scaling | Off | `provisioned_concurrency` |
| `aws_appautoscaling_target.this`, `aws_appautoscaling_policy.this`, `aws_appautoscaling_scheduled_action.this["<label>"]` | Off | `provisioned_scaling` |
| `terraform_data.scaling_switch`, `terraform_data.scaling_limits` | With `provisioned_concurrency` | They only set the order of changes. Nothing in AWS |
| `aws_lambda_runtime_management_config.this` | Off | `runtime_updates` |
| `aws_lambda_invocation.this` | Off | `invocation` |
| `aws_lambda_capacity_provider.this`, `module.operator_role`, `module.capacity_log_group` | Off | `capacity_provider.create` |
| `aws_lambda_function_scaling_config.this` | Off | `capacity_provider.min_copies`, `max_copies` |
| `aws_codedeploy_app.this`, `aws_codedeploy_deployment_group.this`, `aws_codedeploy_deployment_config.this`, `module.release_role` | Off | `release` |
| `module.deployer_role` | Off | `deployer` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | Off | `alarms` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | Off | `alerts` |

### Who releases the code

| | `managed_by = "pipeline"` (default) | `managed_by = "terraform"` |
| --- | --- | --- |
| First code | A starter, or `file`, `s3` or `image` | `file`, `s3` or `image` |
| New code | Your pipeline | Change `file`, `s3` or `image` here |
| The alias moves | Your pipeline moves it | Terraform moves it at each change |
| **A new memory size, setting or layer goes live** | **With the next release of your pipeline** | At once |
| Go back | The pipeline moves the alias to the old version | Take the old code here |

A release by the pipeline, with the role in `deployer_role_arn`:

```bash
aws lambda update-function-code --function-name shop-prod-orders --s3-bucket shop-prod-code --s3-key shop-prod-orders/1.2.0.zip \
  --source-kms-key-arn arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e   # your key. Left out, AWS encrypts the code with a key of its own
aws lambda wait function-updated-v2 --function-name shop-prod-orders
version=$(aws lambda publish-version --function-name shop-prod-orders --query Version --output text)
aws lambda wait published-version-active --function-name shop-prod-orders --qualifier "$version"
aws lambda update-alias --function-name shop-prod-orders --name live --function-version "$version"
```

- The starter code fails on purpose with `No code released yet`. If it said OK, messages of a queue would be deleted without being used. Leave `event_sources[*].enabled = false` until the first release.
- Terraform cannot switch `ignore_changes` with an input. So there are two resources, and only one of them exists. To change `managed_by` later without a new function, first run `terraform state mv` for the function and the alias, from `.pipeline[0]` to `.terraform[0]` or back.
- With `capacity_provider` there is no alias. The pipeline then ends with `aws lambda publish-version --publish-to LATEST_PUBLISHED`.
- With zip code, plan and apply must run in the same folder, because the starter is written to `.terraform` during the plan.
- **A zip that Terraform makes itself**, with `archive_file`, needs `file_hash = data.archive_file.<name>.output_base64sha256`. When something in it is only known after the apply, such as an ARN, the file does not
  exist during the plan, and the plan would fail without the hash.

### Canary, linear and blue/green releases

Off by default: your pipeline moves the alias, and all calls go to the new version at once. With `release`, [CodeDeploy](https://docs.aws.amazon.com/codedeploy/latest/userguide/deployment-steps-lambda.html) moves them step by step and
goes back by itself when the release fails or an alarm fires.

| `type` | What happens | Fields |
| --- | --- | --- |
| `canary` (default) | A small part of the calls first, the rest later | `canary_percent = 10`, `wait_minutes = 10` |
| `linear` | The same share again and again | `step_percent = 20`, `wait_minutes = 10` |
| `blue_green` | All calls at once, with tests before and after | - |

There is no rolling release, because Lambda has no servers. `release` needs `code.managed_by = "pipeline"` and does not work with `capacity_provider`. The pipeline replaces the last line above, `update-alias`, with:

```bash
name=shop-prod-orders
current=$(aws lambda get-alias --function-name "$name" --name live --query FunctionVersion --output text)
content=$(printf '{"version":0.0,"Resources":[{"app":{"Type":"AWS::Lambda::Function","Properties":{"Name":"%s","Alias":"live","CurrentVersion":"%s","TargetVersion":"%s"}}}]}' \
  "$name" "$current" "$version")
input=$(jq -nc --arg name "$name" --arg content "$content" \
  '{applicationName: $name, deploymentGroupName: $name, revision: {revisionType: "AppSpecContent", appSpecContent: {content: $content}}}')
id=$(aws deploy create-deployment --cli-input-json "$input" --query deploymentId --output text)
aws deploy wait deployment-successful --deployment-id "$id"
```

- **First release:** the old version is the starter code, which always fails. Add `--deployment-config-name CodeDeployDefault.LambdaAllAtOnce`, so that no caller waits for the first real code. The deployer may use it.
- **While one of `alarm_names` fires, CodeDeploy stops every release, also the one with the repair.** Then a person with `codedeploy:UpdateDeploymentGroup` starts it, with the same command and
  `--override-alarm-configuration enabled=false,ignorePollAlarmFailure=true`. The deployer cannot do it, because this right could also turn off the way back. The first release can need it too, when somebody called the starter code.
- With `provisioned_concurrency` two versions share the warm copies during a release. Some calls can start cold and the alarm `provisioned_spillover` can fire, so do not put it into `alarm_names`.
- The wait of the AWS CLI ends with an error after 30 minutes. For a longer release ask `aws deploy get-deployment` again, or do not wait.
- The deployer role can then only release through CodeDeploy and no longer move the alias itself. To stop a running release, a person uses the console or `aws deploy stop-deployment`: AWS cannot limit this right to one function.
- `alarm_names`: the alarm must exist. The own alarm of the module is `<application>-<environment>-<name>-lambda-errors`, with `alarms = { create = true }`. It watches all versions together.
- `hook_arns`: functions that test the new version. Name them in the content after `Resources`: `"Hooks":[{"BeforeAllowTraffic":"<name>"},{"AfterAllowTraffic":"<name>"}]`. Each one must answer with `codedeploy:PutLifecycleEventHookExecutionStatus`
  within one hour, so its own role needs this right.
- `alerts` sends a message to an SNS topic when a release fails, is stopped or goes back. CodeDeploy sends it with the role of the release, so an encrypted topic needs its `kms_key_arn` here.
- All waits together take at most 48 hours. AWS sends calls to a version by chance, so with few calls the real share differs.

### Runtimes

`runtime` takes every runtime of AWS. The ones that AWS has deprecated are refused: Node.js 20 and older, Python 3.10 and older, Java 8 on Amazon Linux 1, .NET 8 and older, Ruby 3.2 and older, Go 1.x and `provided.al2`. This list was checked on 2026-12-25. Look at the [current list](https://docs.aws.amazon.com/lambda/latest/dg/lambda-runtimes.html) once a year. An image is not checked. `durable` needs Node.js 22, Python 3.13, Java 17, .NET 10 or later, and the durable SDK in your code, [list](https://docs.aws.amazon.com/lambda/latest/dg/durable-supported-runtimes.html).

`arm64` costs less than `x86_64`. Take `x86_64` when a library or layer exists only for it.

### What starts the function

| You want | Use |
| --- | --- |
| A schedule or an event of AWS | [`integration/eventbridge/scheduler`](../../integration/eventbridge/scheduler/README.md) or [`rules`](../../integration/eventbridge/rules/README.md), with `alias_arn` |
| SNS, S3, API Gateway, a load balancer, Cognito | Their module, with `alias_arn` or `invoke_arn` |
| A queue or a stream | `event_sources` |
| An HTTPS address without API Gateway | `function_url` |
| Another account or service | `invoke_permissions` |
| Once after it is made, such as to fill a table | `invocation`, best with `code.managed_by = "terraform"` |

**Always give `alias_arn` to callers, not `arn`.** `arn` runs the newest code, also when it is not released yet.

**With `durable`:**

- A run from `function_url`, `invocation` or `event_sources` can take at most 30 minutes, so `execution_timeout` is at most 1800, or 5400 for `event_sources` with `capacity_provider`. Start longer runs with a call that does not wait for the answer.
- AWS has no destinations for it, only a dead-letter queue. `async.on_failure` is then this queue: a standard SQS queue or SNS topic, set on the function for all its versions. It gets the event as it was sent. `async.on_success` and `event_sources[*].on_failure` are refused.

### Event sources

| `type` | Needs | Also takes |
| --- | --- | --- |
| `sqs` | `arn` | `max_concurrency` or `pollers`, `partial_failures`, `metrics` |
| `dynamodb`, `kinesis` | `arn` | `start`, `split_on_error`, `retries`, `max_age_seconds`, `parallel`, `tumbling_window_seconds`, `on_failure`, `partial_failures`, `metrics` |
| `msk` | `arn`, `topic` | `login` (`IAM` by default) with `secret_arn`, `consumer_group_id`, `start`, `on_failure`, `metrics`, `pollers`, and with `pollers` also `split_on_error`, `retries`, `max_age_seconds`, `partial_failures`, `schema_registry` |
| `kafka` | `brokers`, `topic`, `login`, `secret_arn` | `subnet_ids` with `security_group_ids`, `root_ca_secret_arn`, `consumer_group_id`, and the same from `start` on as `msk` |
| `mq` | `arn`, `queue`, `secret_arn` | `virtual_host` for RabbitMQ |
| `documentdb` | `arn`, `database`, `secret_arn` | `collection`, `full_document`, `start` |

All take `enabled`, `batch_size`, `window_seconds`, `filters`, `kms_key_arn` (the key of the source) and `secret_kms_key_arn`.

- **`partial_failures` is on** for `sqs`, `dynamodb` and `kinesis`, and off for `msk` and `kafka`: your code may return `batchItemFailures` with the messages that failed. If it does not, a batch fails only when the code throws an error.
- **Without `on_failure` a stream repeats a failed batch until it expires**, so nothing is lost, but the stream stands still. With `on_failure` it gives up after 5 retries, for `msk` and `kafka` after 10. **A queue or topic gets only a note, and a bucket also the records.**
- For `sqs` set the visibility timeout of the queue to at least 6 times `timeout`, and a dead-letter queue on the queue.
- `msk`, `mq`, `documentdb` and `kafka` in a VPC are read from the subnets of the source, not of the function. These need a NAT gateway, or endpoints for `lambda`, `sts`, `secretsmanager` and the service of `on_failure` (`sqs`, `sns` or `s3`).

**`schema_registry`** checks each message of Kafka against its schema, and turns Avro and Protobuf into JSON for you. It needs `pollers`, because AWS has it only there.

| Field | Default | Meaning |
| --- | --- | --- |
| `uri` | - | ARN of a Glue schema registry in the same account and Region, or the `https://` address of a Confluent one |
| `validate` | `["VALUE"]` | `KEY`, `VALUE` or both |
| `format` | `JSON` | `SOURCE` gives your code the original bytes. AWS recommends it for Java and .NET |
| `login`, `secret_arn` | - | Only for Confluent: `BASIC_AUTH`, `CLIENT_CERTIFICATE_TLS_AUTH` or `OAUTHBEARER_AUTH`, and the secret |
| `root_ca_secret_arn` | - | Only for Confluent with a private certificate authority |

**Set `on_failure` with it:** without a target AWS drops each message that it cannot read. The network of the Kafka cluster must reach the registry. [AWS docs](https://docs.aws.amazon.com/lambda/latest/dg/services-consume-kafka-events.html).

### Permissions or a full policy

| | `invoke_permissions` (default) | `resource_policy` |
| --- | --- | --- |
| You write | One entry for each caller | The full JSON |
| Permissions of other modules | Stay | **Are deleted** |

These modules add their own permission to the function: `secrets-manager`, `cognito`, `config`, `appsync`, `sns`, `s3/standard`, `eventbridge/rules`, `api-gateway`, `load-balancer`, `cloudfront`, `vpc-lattice` and `appconfig`. With `resource_policy` on the same function, the two overwrite each other at each apply. Then write their statements into the policy, and do not use these modules with this function.

### Servers of your own

With `capacity_provider` the function runs on EC2 servers that Lambda manages. That is good for a steady high load, for more than 10 GB of memory, for runs of up to 90 minutes and for a GPU. It takes Java 21, Python 3.13, Node.js 22, .NET 10 and later, and `provided.al2023`. You pay for the servers all the time, also without calls.

- One copy runs many calls at the same time, so the code must be ready for it.
- **All functions on one capacity provider must trust each other.** One can serve many functions: make it once with `create`, and give `capacity_provider_arn` to the others as `arn`.
- The subnets and security groups are those of the servers. `network`, `file_system`, `snap_start`, `provisioned_concurrency` and `tenant_isolation` do not work with it.

### Scaling

**Lambda scales by itself**: each call gets a copy of the function, up to `reserved_concurrency` or the limit of the account. You need nothing for that.

Only the **warm copies** of `provisioned_concurrency` are a fixed number. `provisioned_scaling` changes it:

| You want | Set |
| --- | --- |
| Always the same number | Only `provisioned_concurrency` |
| More copies when many are busy | `provisioned_scaling = { max = 20 }`. AWS keeps `target_percent` (70) of them busy |
| More copies at some times of the day | `schedules`, each with a new `min` and `max` |
| Only by time | `by_load = false` and `schedules` |
| A schedule only for some weeks, such as a sale | `start_time` and `end_time` in the schedule, in UTC |
| Fewer changes when the load goes up and down | `wait_after_removing_seconds`, such as 300. AWS does not wait without it |

- `provisioned_concurrency` is then the smallest number, and the one to start with.
- **AWS needs about 3 minutes of high load before it adds copies.** For short peaks use a schedule. Calls above the warm copies still work, but start cold.
- **Without calls AWS gets no numbers and does not take copies away.** Add a schedule that lowers `max` in the evening, or you pay for them all night.
- `min` cannot be 0. AWS would then remove the setting, and the next apply would make it again.
- Terraform does not set the number back. A change of `provisioned_concurrency` or `max` starts again with these limits, until the next schedule runs. With only
  schedules, the number itself can stay until then (not confirmed).
- Turning scaling on or off takes the warm copies away for some minutes. Calls go on, but start cold.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | `invoke_permissions` or `function_url.principals`. The other account must also allow its role to call it. Layers: `layers[*].accounts` |
| Create it in another Region | `providers = { aws = aws.<alias> }`, with a key, code and image of that Region |
| Copy it to other Regions | Not supported by AWS. Make one in each Region |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Self-managed S3 code storage (`S3ObjectStorageMode`) | AWS CLI | Only when the 300 GB for code are full |
| Queue mode for your own Kafka (`ConsumptionMode`) | AWS CLI | - |
| Direct reads of S3 Files (`DirectS3Read`) | AWS CLI | `AUTO` of AWS is good. It needs `bucket_arn` and 512 MB of memory |
| Tags of a capacity provider on its servers (`PropagateTags`) | AWS CLI | - |

Not covered: a dead-letter queue (`dead_letter_config`) without `durable`, because `async.on_failure` does more there; Kinesis consumers with their own speed; logs straight to S3 or Firehose, use `subscription_filters` of the log group module.

| Argument left out | Reason |
| --- | --- |
| `customized_metric_specification`, `step_scaling_policy_configuration` | `provisioned_scaling` aims at a share of busy copies, which is the metric that AWS made for this |
| `predictive_scaling_policy_configuration` | AWS supports it only for ECS |
| `resource_label` | Only for metrics of a load balancer |
| `disable_scale_in` | Copies would never go away again, and you pay for them all the time |
| `suspended_state` | A pause for an incident. Set it with the AWS CLI |
| `minimum_healthy_hosts`, `zonal_config`, `autoscaling_groups`, `blue_green_deployment_config`, `ec2_tag_filter`, `ec2_tag_set`, `on_premises_instance_tag_filter`, `outdated_instances_strategy`, `termination_hook_enabled`, `load_balancer_info`, `ecs_service` | Releases to servers and ECS. Lambda moves its alias |
| `ignore_poll_alarm_failure` | A release would go on without knowing its alarms |
| `code_sha256` | `code.file_hash` does it, also for a zip that does not exist yet |
| `skip_destroy` of the function and of the warm copies | They would stay in AWS after a destroy, outside Terraform, and warm copies cost money. For layers there is `keep_old_versions` |
| `use_resource_timeout_for_propagation` | The 10 minutes of the provider are enough |
| `terraform_key` | Only the name of the field that `every_change` adds to the input. It is `tf` |
| `statement_id_prefix` | The label in `invoke_permissions` is the fixed ID |
| `event_source_token` | Only for skills of Alexa |

## Security & Compliance Guardrails

- The role trusts only Lambda. Each right is there only while you use the feature, and only for the ARNs that you gave.
- `*` is used only where AWS has no other way: network cards in a VPC, X-Ray, `dynamodb:ListStreams`, the `Describe` calls of DocumentDB, `glue:GetSchemaVersion` with a Glue schema registry, and the ECR login of the deployer. EFS uses all file systems of the Region, but only through your access point.
- The scanner `trivy` reports `AWS-0066` (no traces), and the code skips it: X-Ray costs money by use, so it is off by default. Turn it on with `tracing`.
- Nobody may call the function without an entry. A service needs `source_arn` or `source_account`.
- Secrets are only named. The code reads them, for example with the [Parameters and Secrets extension](https://docs.aws.amazon.com/secretsmanager/latest/userguide/retrieving-secrets_lambda.html) in `layer_arns`. **Never write one into `environment_variables`**, which are in the Terraform state.
- The deployer may release code, but not change settings or the role, and not delete the function. The role of `release` may only move the alias, read alarms, call the functions in `hook_arns` and send to the topics in `alerts`.

### Key policy

The key must allow Lambda and CloudWatch Logs. The complete example has all of it.

| Who | Actions | Condition | When |
| --- | --- | --- | --- |
| `lambda.amazonaws.com` | `kms:GenerateDataKey`, `kms:Decrypt` | `kms:EncryptionContext:aws:lambda:FunctionArn` is the function | Zip code and `durable` |
| `logs.<region>.amazonaws.com` | The actions in the example | `kms:EncryptionContext:aws:logs:arn` is the log group. With `capacity_provider.create` also `/aws/lambda/capacity-provider/<name of the function>` | Always |
| `lambda.<region>.amazonaws.com` | `kms:Decrypt` | `aws:SourceAccount`, `aws:SourceArn` | `filters` |
| The role that runs Terraform | `kms:CreateGrant`, `kms:Encrypt`, `kms:Decrypt`, `kms:GenerateDataKey`, `kms:DescribeKey` | - | Always |

Which rights the disks of a capacity provider need on your key is not in the AWS docs. Test it first, or use `encryption = "aws_key"`.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by Lambda. Old versions stay until somebody deletes them. |
| Backup | Not supported by Lambda. The code is in your repository. |
| Encryption | Settings, zip code, snapshots, logs, filters and the history of durable runs, with your key by default. `encryption = "aws_key"` uses keys of AWS. |
| Encryption in transit | Always. Lambda takes only TLS. |
| Logging | Always on, because Lambda always writes logs. The module makes the log group first, with your key and 3 days, also the one that Lambda uses for the servers of `capacity_provider.create`. |
| Alarms | Off. See [Alarms](#alarms) and [Alerts](#alerts). |
| IAM | One role with only the rights that the inputs need. More with `managed_policy_arns` and `inline_policies`. |
| Public access | None. `function_url.public = true` opens an address to everybody. |
| High availability | Lambda uses several zones. `network` asks for two, `multi_az = false` allows one. |
| Secrets | None in the state, and none is created. |
| Cost | See [Cost](#cost). |

### Cost

You pay for each call and for memory by time, [prices](https://aws.amazon.com/lambda/pricing/). These cost money also without calls: `provisioned_concurrency`, `capacity_provider`, `pollers` and the stored snapshots of `snap_start` for Python and .NET. These cost extra by use: `durable`, `tenant_isolation`, `ephemeral_storage` above 512, `tracing`, `insights_layer_arn`, `application_signals_layer_arn` and `metrics`.

Lambda Insights writes to the log group `/aws/lambda-insights`, which AWS makes without an end date and without your key. Set both there once for the account.

### Layers of AWS

The account and the version are different in each Region, so the module does not guess them.

| Input | Find the ARN |
| --- | --- |
| `insights_layer_arn` | [x86_64](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Lambda-Insights-extension-versionsx86-64.html), [arm64](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Lambda-Insights-extension-versionsARM.html) |
| `application_signals_layer_arn` | [Application Signals](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-Application-Signals-Enable-LambdaMain.html) |

### Alarms

| Alarm | Exists with | Fires at |
| --- | --- | --- |
| `errors`, `throttles` | Always | 1 in 5 minutes |
| `duration` | Always | A run of 80 percent of `timeout` |
| `async_dropped` | Always | 1 event that is given up |
| `delivery_failures` | `async.on_failure` or `on_success`, or `on_failure` of a `dynamodb` or `kinesis` source | 1 result or record that did not reach its target |
| `recursion_stopped` | `allow_recursion = false` | 1 |
| `iterator_age` | `dynamodb`, `kinesis` or `documentdb` | 5 minutes behind (300000 ms) |
| `concurrency` | `reserved_concurrency` | 80 percent of it |
| `provisioned_spillover` | `provisioned_concurrency` | 1 |
| `url_errors` | `function_url` | 1 answer with 5xx |

### Alerts

Lambda sends events only for durable runs: `RUNNING`, `SUCCEEDED`, `STOPPED`, `FAILED`, `TIMED_OUT`, `PAUSING` and `PAUSED`, and one when a paused run goes on, which has the status `RUNNING`. Without `events` you get `FAILED` and `TIMED_OUT`.

### Lifecycle and Recreation

| Change | What happens |
| --- | --- |
| `application`, `environment`, `name`, `tenant_isolation`, zip to image or back, adding or removing `durable`, `capacity_provider` or `gpu_memory` | A new function. **With a pipeline it starts with the first code**, so release again |
| `code.managed_by` | A new function, unless you move the state first |
| `release` on, off or changed | The function and the alias stay. Do it while no release runs |
| `architecture` with a pipeline | Terraform loads the first code again as the newest code. The alias stays on your release. Release again |
| `encryption` or `kms_key_arn` with a pipeline | The settings and logs get the new key at once. The code gets it with your next release, in `--source-kms-key-arn` |
| `arn`, `start`, `topic`, `brokers` or `schema_registry` of a source | A new mapping. With `TRIM_HORIZON` it reads the stream from its start |
| `logs.infrequent` | Nothing on a log group that exists. `terraform apply -replace` on the log group makes a new one and deletes the logs |
| `runtime_updates.mode = "Manual"` | Blocks a new `runtime`. Set `Auto` first |
| A layer | A new version, and the old one is deleted. Functions that use it go on, but nobody can choose it any more. `keep_old_versions = true` keeps it: apply this before the next change of the layer. Old versions then stay until you delete them |

- A function in a VPC can take up to 45 minutes to delete, because AWS removes its network cards late. Its security groups wait too, unless `network.security_group_ids_on_destroy` was applied before.
- If somebody deletes and makes the role again by hand, Lambda cannot read the settings any more (`KMSAccessDeniedException`). Replace the function.
- After `function_url.public` the open permission stays on the function when you remove the address. Delete the statements `FunctionURLAllowPublicAccess` and `FunctionURLAllowInvokeAction` with `aws lambda remove-permission`.

### If something fails

| You see | Reason | Do |
| --- | --- | --- |
| `No code released yet` | The starter code runs | Release your code |
| Your new setting has no effect | The alias is on an older version | Release again, see [Who releases the code](#who-releases-the-code) |
| `The role defined for the function cannot be assumed` | The new role is not everywhere yet | Apply again |
| `KMS` with `AccessDenied` | The key does not allow Lambda | [Key policy](#key-policy) |
| A call to the internet ends in a timeout | `network` without a NAT gateway | Add one, or endpoints of `network/vpc-endpoint` |
| `ResourceConflictException` for a log group | The function ran before and made its group | Import or delete the group |

Quotas: 1,000 runs at the same time for each account and Region, 5 layers, 250 MB of code, 4 KB of settings, 6 MB for each call that waits and 1 MB for each that does not. [All of them](https://docs.aws.amazon.com/lambda/latest/dg/gettingstarted-limits.html).

### Sandbox test

A person runs it by hand in a sandbox account. It uses `us-east-1`, makes a key, a queue, a topic, a VPC and functions, and deletes them. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It covers the defaults, triggers and destinations, warm copies with `provisioned_scaling` and a `release` with `alerts`, code with `file_hash` for tenants with one call, a durable function, and a function in a VPC with `security_group_ids_on_destroy`.
- One warm copy costs money while it runs. The account needs a quota of more than 100 runs at the same time: AWS keeps 100 free.
- **The end can take up to 45 minutes.** Lambda gives the addresses in the subnets back late. The group of the function must be gone long before: that is what `security_group_ids_on_destroy` is for.
- Not covered: `schema_registry` and all Kafka sources, because a cluster and its pollers are expensive; `capacity_provider`; images; and a release by a pipeline, so no message of `alerts` is sent.
- The key stays in "Pending deletion" for 7 days.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |
| archive (`hashicorp/archive`) | `>= 2.7.1`, for the starter code |

Checked on 2026-12-25: no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf). The event sources of `orders` are off there until the first release.

1. `orders`: a function in a VPC, with a queue, a stream, warm copies, layers, an address, a canary release and a role for the pipeline.
2. `approval`: a durable run that waits for days, with alerts.
3. `clicks`: Kafka with a schema registry, on servers that Lambda manages.
4. `tenants`: one copy for each tenant, and a first call after it is made.
5. `vpn_check`: a name that another service wants, a snapshot, a key of AWS and a full policy.

These cannot be together in one function: `snap_start` with `provisioned_concurrency` or `file_system`; `capacity_provider`, `tenant_isolation` or `durable` with the inputs that their description names; `resource_policy` with `invoke_permissions`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the function name `<application>-<environment>-<name>`. A change makes a new function. | `string` | `**Required**` | Yes |
| `environment` | sandbox, dev, test, qa, uat, staging, preprod or prod. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the function name `<application>-<environment>-<name>`, which has at most 64 characters. A change makes a new function. | `string` | `**Required**` | Yes |
| `function_name` | Own full name of the function, for services that accept only a fixed start, such as `AWSClientVPN-...` for `client_connect` of `network/client-vpn`. Null (default) is `<application>-<environment>-<name>`. A change makes a new function. | `string` | `null` | No |
| `tags` | Extra tags. Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `description` | What the function does. Null uses its name. | `string` | `null` | No |
| `code` | The code. managed_by says who releases it: pipeline (Terraform makes the function once and then ignores its code and the alias) or terraform (each change of the code here is a release). One of file (path of a .zip or .jar, with file_hash when Terraform makes the zip itself), s3 (bucket, key, version) or image (uri of a private ECR image in the Region of the function, command, entry_point, working_directory). Without one, the module makes a small starter function for nodejs and python. Changing between zip and image, or changing managed_by, makes a new function. | `object({...})` | `{}` | No |
| `runtime` | Language and version, such as nodejs24.x, python3.14, java25 or provided.al2023. Needed for zip code, not allowed for an image. | `string` | `null` | For zip code |
| `handler` | File and function that Lambda calls. Null uses index.handler for nodejs and lambda_function.handler for python. Other runtimes need it. | `string` | `null` | No |
| `architecture` | arm64 (cheaper) or x86_64. Libraries and layers in the code must be built for it. | `string` | `"arm64"` | No |
| `memory_size` | Memory in MB, 128 to 10240, or 2048 to 32768 with capacity_provider. More memory also gives more CPU. | `number` | `128` | No |
| `timeout` | Longest run in seconds, 1 to 1800, or to 5400 with capacity_provider. | `number` | `30` | No |
| `ephemeral_storage` | Size of /tmp in MB, 512 to 10240. | `number` | `512` | No |
| `environment_variables` | Settings for the code, together at most 4 KB. Never a secret: they are in the Terraform state. Use secrets. | `map(string)` | `{}` | No |
| `secrets` | Label to a secret that the function may read: arn of a secret in Secrets Manager or of a parameter in SSM, and kms_key_arn if it has another key than the module. The module gives only the right. The code reads the value. | `map(object({...}))` | `{}` | No |
| `reserved_concurrency` | Most runs at the same time, kept free for this function. 0 stops it. Null sets no limit. | `number` | `null` | No |
| `alias` | The alias that callers use: name, description, and other_versions (one version number to its share of the calls, 0 to 1, only with code.managed_by terraform). Not used with capacity_provider. | `object({...})` | `{}` | No |
| `provisioned_concurrency` | Copies of the function that are always warm, on the alias. Costs money all the time. Null turns it off. | `number` | `null` | No |
| `provisioned_scaling` | Changes the number of warm copies by itself: `{ max, by_load = true, target_percent = 70, wait_after_adding_seconds, wait_after_removing_seconds, schedules = { <label> = { expression, timezone = "UTC", min, max, start_time, end_time } } }`. See [Scaling](#scaling). Null keeps the number fixed. | `object` | `null` | No |
| `snap_start` | Starts new copies from a snapshot. Only Java 11, Python 3.12 and .NET 10 and later. | `bool` | `false` | No |
| `durable` | Runs that can wait and go on for up to a year: execution_timeout in seconds (1 to 31622400) and retention_days (1 to 90) of their history. With function_url, invocation or event_sources execution_timeout is at most 1800, or 5400 for event_sources with capacity_provider. Adding or removing it makes a new function. | `object({...})` | `null` | No |
| `tenant_isolation` | Never shares a copy of the function between tenants. Each call then needs a tenant ID. A change makes a new function. | `bool` | `false` | No |
| `allow_recursion` | Lets the function call itself through SQS, SNS or S3. False stops such a loop after about 16 rounds. | `bool` | `false` | No |
| `runtime_updates` | When AWS moves the function to a new patch of the runtime: mode Auto, FunctionUpdate (only with your next release) or Manual with version_arn. Null leaves Auto. | `object({...})` | `null` | No |
| `code_signing_config_arn` | ARN of an existing code signing configuration. Only signed zip code can then be released. | `string` | `null` | No |
| `layers` | Label to a layer that the module makes: file (path of a zip) or s3, description, runtimes, license, and who else may use it: accounts, or organization_id for a whole organization. A change makes a new version and deletes the old one; keep_old_versions = true keeps them, for functions that still name them. | `map(object({...}))` | `{}` | No |
| `layer_arns` | ARNs of existing layer versions. A function has at most 5 layers together with layers, insights_layer_arn and application_signals_layer_arn. | `list(string)` | `[]` | No |
| `insights_layer_arn` | ARN of the Lambda Insights layer for your Region and architecture. It adds metrics for memory, disk and network, for a price. Null turns it off. | `string` | `null` | No |
| `application_signals_layer_arn` | ARN of the OpenTelemetry layer of AWS for your Region and language. It turns on CloudWatch Application Signals, for a price. Null turns it off. | `string` | `null` | No |
| `tracing` | Sends traces to X-Ray, for a price. | `bool` | `false` | No |
| `network` | Puts the function into a VPC: subnet_ids (1 to 16), security_group_ids (1 to 5), ipv6, and multi_az, which asks for two zones. It then has no internet without a NAT gateway. security_group_ids_on_destroy (up to 5) take the place of the groups just before the function is deleted, so that its own groups can be deleted at once. Null runs it outside a VPC. | `object({...})` | `null` | No |
| `file_system` | Mounts one file system: arn of an access point of EFS or of S3 Files, path below /mnt/, read_only, and for S3 Files bucket_arn and bucket_kms_key_arn, for fast reads directly from the bucket. Needs network. | `object({...})` | `null` | No |
| `capacity_provider` | Runs the function on EC2 servers that Lambda manages (Lambda Managed Instances), which cost money all the time. arn of an existing capacity provider, or create to make one: subnet_ids, security_group_ids, max_vcpus (2 to 15000), instance_types or excluded_instance_types, and cpu_target in percent. memory_per_vcpu (2 to 8 GiB), max_concurrency for each copy, min_copies, max_copies, and gpu_memory in GiB. Adding it makes a new function. | `object({...})` | `null` | No |
| `event_sources` | Label to a source that Lambda reads for you. type: sqs, dynamodb, kinesis, msk, kafka (your own servers), mq or documentdb. See Event sources in the README for the fields of each type. | `map(object({...}))` | `{}` | No |
| `async` | What happens to calls that do not wait for an answer: max_age_seconds (60 to 21600), retries (0 to 2), on_failure and on_success, each with arn and, if it has another key than the module, kms_key_arn. Both take a standard SQS queue, a standard SNS topic, a function or an event bus, and on_failure also a bucket. With durable, on_failure is the dead-letter queue of the function and takes only a queue or a topic, and on_success is not possible. Null leaves what AWS does. | `object({...})` | `null` | No |
| `invoke_permissions` | Label to somebody who may call the function: principal (a service such as events.amazonaws.com, an account ID, or the ARN of a role or user), source_arn and source_account (a service needs one of them), or organization_id with principal * for a whole organization. The modules of this repository that call functions add their own permission. | `map(object({...}))` | `{}` | No |
| `resource_policy` | A full policy as JSON in place of invoke_permissions. It replaces every permission on the alias, also those of other modules. Null turns it off. | `string` | `null` | No |
| `function_url` | Gives the function its own HTTPS address. principals (label to account ID or ARN of a role or user) may call it with a signature of IAM. public = true lets everybody on the internet call it. stream sends the answer in parts. cors for calls from a browser. Null makes none. | `object({...})` | `null` | No |
| `invocation` | Calls the function once after it is made: input as JSON, and triggers, whose change calls it again. every_change = true also calls it at each change and before it is destroyed. tenant_id is the tenant of the call, needed with tenant_isolation. The answer is in the Terraform state, so it must hold no secret. Null calls nothing. | `object({...})` | `null` | No |
| `release` | Moves the traffic to a new version with AWS CodeDeploy, when your pipeline releases the code. type: canary (canary_percent of the calls first, 10 by default, and the rest after wait_minutes), linear (step_percent more, 20 by default, after each wait_minutes) or blue_green (all at once). wait_minutes is 10 by default. It goes back when it fails or when one of alarm_names fires, unless auto_rollback = false. hook_arns: functions that your pipeline calls as a test before or after. alerts: label to an SNS topic (sns_topic_arn, and kms_key_arn of its key) that hears of events: failed, stopped and rolled_back by default, and started and succeeded. Null lets the pipeline move the alias by itself. | `object({...})` | `null` | No |
| `deployer` | Makes a role for your pipeline that may only release code of this function. principal_arns: roles that may take it. artifacts: bucket_arn, prefix (the name of the function without it) and kms_key_arn of the bucket. repository_arn: the ECR repository to push images to. managed_policy_arns: more policies. Null makes none. | `object({...})` | `null` | No |
| `managed_policy_arns` | More policies for the role of the function. Add new ones at the end. | `list(string)` | `[]` | No |
| `inline_policies` | Name to JSON of own policies for the role of the function. The name lambda is taken. | `map(string)` | `{}` | No |
| `permissions_boundary_arn` | Permissions boundary for the roles that the module makes. | `string` | `null` | No |
| `encryption` | customer_key uses your key for the settings, the zip code, the logs, filters and the history of durable runs. aws_key uses keys of AWS. Lambda has no off. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN or ID of your KMS key in the Region of the function. Needed with customer_key. Make it with security/kms. | `string` | `null` | With `customer_key` |
| `logs` | Lambda always writes logs. retention_in_days, infrequent (cheaper class, without alarms on the text, read only when the log group is made), format JSON or Text, and with JSON the least important level that is kept: app_level (TRACE to FATAL) and system_level (DEBUG, INFO, WARN). | `object({...})` | `{}` | No |
| `alarms` | CloudWatch alarms, off by default: set create = true. Keys: errors, throttles, duration (80 percent of timeout), and with the feature that they watch: async_dropped, delivery_failures, recursion_stopped, iterator_age, concurrency, provisioned_spillover and url_errors. disabled skips single keys, thresholds changes them. | `object({...})` | `{}` | No |
| `alerts` | Label to a message about durable runs, to an SNS topic that allows events.amazonaws.com. events: FAILED and TIMED_OUT by default, and RUNNING, SUCCEEDED, STOPPED, PAUSING and PAUSED. enabled = false pauses it. Needs durable. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the function. | No |
| `arn` | ARN of the function without a version, for policies. To call it, use alias_arn. | No |
| `alias_arn` | ARN that callers use, for integration/eventbridge/rules, integration/sns, storage/s3 and all other modules that call a function. It is the ARN of the alias, or of the function with capacity_provider. | No |
| `invoke_arn` | Address of the alias for API Gateway, for integration/api-gateway/rest and http. | No |
| `function_url` | HTTPS address of the function, for network/cloudfront. Null without function_url. | No |
| `role_arn` | ARN of the role of the function, for policies of buckets, queues, keys and secrets. | No |
| `deployer_role_arn` | ARN of the role for your pipeline. Null without deployer. | No |
| `release_name` | Name of the CodeDeploy application and of its deployment group, for the release command of your pipeline. Null without release. | No |
| `capacity_provider_arn` | ARN of the capacity provider that the module made, for capacity_provider.arn of other functions. Null without one. | No |
| `layer_arns` | Label to ARN of the layers that the module made, for layer_arns of other functions. | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm. | No |
