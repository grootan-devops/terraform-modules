# AWS Lambda Function Module

Creates one Lambda function `<application>-<environment>-<name>` with `publish = true`, encrypted
with the caller's KMS key, from a caller-supplied package (local zip, S3 object or private ECR
image). Around it the module owns the execution role (through `security/iam/role`) with
least-privilege inline policies generated from the integration inputs, the log group
`/aws/lambda/<function>` (through `observability/cloudwatch/log-group`), event source mappings for
SQS queues, DynamoDB streams and Kinesis streams, asynchronous invocation settings with failure and
success destinations, recursion detection, an alias (`live`) with optional provisioned concurrency,
an optional function URL, resource-based invoke permissions, a default-deny security group for VPC
functions, and optional CloudWatch alarms (through `observability/cloudwatch/alarm`). It is the
compute unit of event-driven stacks such as `patterns/async-worker`.

### Architecture & Managed Resources

This table stands in for the architecture diagram from the standard 11 template.

| Resource | File | Created when |
| --- | --- | --- |
| `aws_lambda_function.this` (`publish = true`, `kms_key_arn`, `source_kms_key_arn` for Zip, `logging_config.log_group` = the module's log group, delete timeout 60 minutes) | `lambda.tf` | Always |
| `aws_lambda_function_recursion_config.this` (`Terminate` by default) | `lambda.tf` | Always |
| `aws_lambda_runtime_management_config.this` | `lambda.tf` | `function.runtime_management` set |
| `aws_lambda_function_scaling_config.this` (qualifier `$LATEST.PUBLISHED`) | `lambda.tf` | `capacity_provider.scaling` set |
| `aws_lambda_alias.this` | `alias.tf` | `alias.create` (default `true`) |
| `aws_lambda_provisioned_concurrency_config.this` (on the alias) | `concurrency.tf` | `provisioned_concurrency.executions` set |
| `aws_lambda_event_source_mapping.this[<key>]` | `event_source.tf` | One per `event_sources` key |
| `aws_lambda_function_event_invoke_config.this["latest"]`, `["alias"]` | `invoke_config.tf` | Always (`alias` only with the alias) |
| `aws_lambda_permission.invoker[<key>]` | `permission.tf` | One per `invokers` key |
| `aws_lambda_permission.function_url[<kind>-<principal>]` | `permission.tf` | `function_url.create`: two per invoker (`AWS_IAM`) or two public statements (`NONE`); statement IDs in Inputs (`function_url`) |
| `aws_lambda_function_url.this` | `function_url.tf` | `function_url.create` (default `false`) |
| `aws_security_group.this` (no ingress, no egress by default) | `security_group.tf` | `network` set |
| `aws_vpc_security_group_egress_rule.this[<key>]` | `security_group.tf` | One per `network.egress_rules` key |
| `module.role` (`security/iam/role`, role `<rendered>-exec`, exclusive inline policies and attachments) and `terraform_data.role_identity` | `iam.tf` | Always |
| `module.log_group` (`observability/cloudwatch/log-group`, `/aws/lambda/<rendered>`, no resource policy) | `log_group.tf` | Always |
| `module.alarms` (`observability/cloudwatch/alarm`) | `alarms.tf` | `alarms.create` (default `false`) |
| `data.aws_kms_key.this`, `aws_caller_identity`, `aws_partition`, `aws_region`, `aws_subnet.network` | `data.tf` | Always (subnets with `network`) |

Referenced, never created: the KMS key, the event source queues and streams, the failure and
success destinations, layers, the ECR repository, the VPC and subnets, additional and replacement
security groups, the EFS access point, a Lambda Managed Instances capacity provider and a code
signing configuration. Not created at all: a KMS key, alias, key policy or grant; a deployer or CI
role; layer versions; account-wide or Region-wide Lambda settings (account concurrency); a
CloudWatch log resource policy; `aws_lambda_resource_policy` (it replaces every
`aws_lambda_permission` statement); `aws_lambda_invocation`; Lambda MicroVMs, Web Functions and
network connectors (separate products); Application Auto Scaling resources. Provisioned-concurrency
autoscaling is deferred until plan row 1.10 (`management/auto-scaling`) exists and will arrive as an
additive change; today `provisioned_concurrency` takes a fixed `executions` only.

The function depends on the log group (it is created after the group and destroyed before it) and
on every role policy (Lambda checks them when it creates the function, a mapping or an invoke
config).

### Security & Compliance Guardrails

- **Encryption at rest, one key.** `kms_key_arn` (key ARN or key ID; aliases and AWS managed keys
  fail at plan) encrypts environment variables and SnapStart snapshots (`kms_key_arn`), the Zip
  source package (`source_kms_key_arn`; not set for images, which ECR encrypts), durable execution
  state (`durable_config.kms_key_arn`), every event source mapping's filter criteria
  (`kms_key_arn`) and the log group. There is no AWS owned or AWS managed fallback. The module
  never creates a key, key policy, alias or grant.
- **Inline key check** (`data.tf`, standard 3.3). Postconditions on `data.aws_kms_key.this`:
  enabled; `key_manager = CUSTOMER`; `key_spec` in `["SYMMETRIC_DEFAULT"]`; `key_usage =
  ENCRYPT_DECRYPT`; key in the caller's account; and, specific to this module, the key's Region and
  partition equal the function's (the log group and durable state need a same-Region key; a
  multi-Region key in this Region passes). The key ID form is resolved to the ARN, which is what
  every resource receives. When the key is created in the same apply, Terraform reads the data
  source, and evaluates these checks, at apply. No data source returns a key policy, so the module
  cannot verify the statements in [Caller key policy statements](#caller-key-policy-statements).
- **Least-privilege execution role.** One inline policy per concern (see
  [Execution role policies](#execution-role-policies)), each scoped to exact ARNs. No AWS managed
  policy is attached. The trust policy allows `lambda.amazonaws.com` only, with no source condition
  (spec OQ-14; the sandbox test S3 checks the conditions). `permissions_boundary_arn` is passed to
  the role. The role is exclusive: inline policies and managed attachments not passed through
  `role` are removed on apply.
- **Resources with `*`** (standard 3.4). Only where AWS offers no resource scoping:
  the six `ec2` actions of the `vpc` policy (`CreateNetworkInterface`, `DescribeNetworkInterfaces`,
  `DescribeSubnets`, `DeleteNetworkInterface`, `AssignPrivateIpAddresses`,
  `UnassignPrivateIpAddresses`; the VPC guide says to allow them on all resources);
  `xray:PutTraceSegments` and `xray:PutTelemetryRecords` (not resource-scoped, as in
  `AWSXRayDaemonWriteAccess`); `dynamodb:ListStreams` (no resource type in the Service
  Authorization Reference). No generated action contains a wildcard. The `Resource: "*"` in the key
  policy statements below means the key itself.
- **Public exposure is opt-in.** No function URL by default; the URL defaults to `AWS_IAM`;
  `authorization_type = "NONE"` is the explicit public opt-in and is the only case with principal
  `*`. Review public URLs with IAM Access Analyzer. `invokers` rejects `*`, and service principals
  need `source_arn` or `source_account` (S3 and SES need `source_account`) against confused-deputy
  use.
- **Default-deny network.** The module's security group has no ingress rule ever and no egress
  rule unless `network.egress_rules` adds one (the provider removes AWS's default allow-all egress
  rule). A VPC function with no egress cannot reach AWS APIs; add TCP 443 to your VPC endpoint
  prefix list or CIDR.
- **Recursion and loops.** `recursive_loop = "Terminate"` (the AWS default) is pinned so an
  out-of-band `Allow` shows as drift. A failure or success destination may not be an event source
  of the function or the function itself (V40).
- **Secrets.** `function.environment_variables`, `event_sources.*.filter_patterns` and
  `role.inline_policies` are stored in Terraform state and shown in plans: configuration only.
  Fetch secrets at runtime by ARN (for example `security/secrets-manager` with this module's
  `role_arn` in `reader_role_arns`). No Lambda argument has a write-only (`_wo`) form. The key
  protects values at rest in AWS, not in state.
- **Code integrity.** Terraform owns the code reference (no `ignore_changes`); pin images by
  `@sha256:` digest and S3 objects by `s3_object_version`. `code_signing_config_arn` references an
  existing configuration for Zip packages.
- **No guardrails.** No SCP, RCP or deny statements; no setting depends on `environment`.
- AWS security best practices for Lambda:
  <https://docs.aws.amazon.com/lambda/latest/dg/lambda-security.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` (`capacity_provider_config`, `durable_config`, `publish_to`, `aws_lambda_function_scaling_config`, `invoked_via_function_url`) |

Validated against `hashicorp/aws` **6.75.0** with Terraform 1.16.0 (`terraform validate`, unit
and composition tests with mock providers; no live AWS run). The module declares no `provider`
block and no `region` input; the calling stack's provider sets the Region. Child modules:
`security/iam/role`, `observability/cloudwatch/log-group`, `observability/cloudwatch/alarm` (same
repository and release). No `archive` provider.

## Usage Examples

### Minimal Working Example

```hcl
module "worker" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "worker"
  kms_key_arn = module.kms.arn

  package = {
    s3_bucket = "shop-artifacts"
    s3_key    = "worker/1.0.0.zip"
    runtime   = "python3.13"
    handler   = "app.handler"
  }
}
```

### Complete Production Example

```hcl
module "worker" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application              = "shop"
  environment              = "prod"
  name                     = "worker"
  kms_key_arn              = module.kms.arn
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-prod-boundary"
  tags                     = { Team = "payments" }

  package = {
    s3_bucket         = "shop-artifacts"
    s3_key            = "worker/1.4.2.zip"
    s3_object_version = "3HL4kqtJlcpXroDTDmJ.rmSpXd3dIbrHY"
    runtime           = "python3.13"
    handler           = "app.handler"
  }

  function = {
    architecture                   = "arm64"
    memory_size                    = 512
    timeout                        = 60
    reserved_concurrent_executions = 50
    tracing_mode                   = "Active"
    environment_variables          = { LOG_LEVEL = "INFO" }
  }

  network = {
    vpc_id     = module.vpc.id
    subnet_ids = module.vpc.subnet_ids["private"]
    egress_rules = {
      https = { from_port = 443, to_port = 443, prefix_list_id = "pl-0123456789abcdef0" }
    }
  }

  logging = { retention_in_days = 30, application_log_level = "INFO" }

  event_sources = {
    orders = { arn = module.orders_queue.arn, batch_size = 20, maximum_batching_window_in_seconds = 5, report_batch_item_failures = true }
    stream = { arn = module.orders_table.stream_arn, report_batch_item_failures = true }
  }

  failure_destination     = { arn = module.worker_failures.arn }
  provisioned_concurrency = { executions = 5 }

  function_url = {
    create       = true
    invoker_arns = ["arn:aws:iam::111122223333:role/shop-prod-frontend"]
  }

  invokers = {
    nightly = { principal = "events.amazonaws.com", source_arn = "arn:aws:events:us-east-1:111122223333:rule/shop-prod-nightly" }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
  }
}
```

The runnable versions are in `examples/minimal` and `examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the function name and the `Application` tag. Letters, digits, `_`, `-`. Must not start with `sg-` when `network` is set. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Last part of the function name. Letters, digits, `_`, `-`. `<application>-<environment>-<name>` at most 64 characters (validated, not truncated). | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN or key ID (no alias, no AWS managed key) in the caller's account, Region and partition. Encrypts everything the module creates. | `string` | **Required** | Yes |
| `package` | Exactly one of `image_uri` (private ECR URI, tag or `@sha256` digest, function Region), `filename`, `s3_bucket` (with `s3_key`, optional `s3_object_version`). Zip needs `runtime` and `handler`; Image rejects them. `image_config` (`command`, `entry_point`, `working_directory`) Image only; `source_code_hash` Zip only. | `object({...})` | **Required** | Yes |
| `tags` | Additional tags, at most 46. Governance tags win. | `map(string)` | `{}` | No |
| `permissions_boundary_arn` | IAM policy ARN set as the execution role's permissions boundary. | `string` | `null` | No |
| `function` | `description` (null), `architecture` (`x86_64`; or `arm64`), `memory_size` (`128`; 128 to 10240, or 2048 to 32768 with `capacity_provider`), `timeout` (`30`; 1 to 1800, or 5400 with `capacity_provider`), `ephemeral_storage_mb` (`512`; to 10240), `environment_variables` (`{}`; non-secret, 4 KB), `layers` (`[]`; at most 5 layer version ARNs), `reserved_concurrent_executions` (`-1`), `tracing_mode` (`PassThrough`; or `Active`), `snap_start` (`false`), `recursive_loop` (`Terminate`; or `Allow`), `runtime_management` (null or `{ update_runtime_on = "Auto", runtime_version_arn }`, Zip only), `durable` (null or `{ execution_timeout, retention_period = 14 }`), `file_system` (null or `{ access_point_arn, local_mount_path }`; needs `network`). | `object({...})` | `{}` | No |
| `network` | Null = no VPC. `vpc_id`, `subnet_ids` (1 to 16), `additional_security_group_ids` (`[]`, at most 4), `ipv6_allowed_for_dual_stack` (`false`), `egress_rules` (`{}`; key to `{ ip_protocol = "tcp", from_port, to_port, exactly one of cidr_ipv4, cidr_ipv6, prefix_list_id, referenced_security_group_id, description }`), `replacement_security_group_ids` (`[]`). | `object({...})` | `null` | No |
| `ha` | `multi_az` (`true`): a VPC function needs subnets in at least two AZs. | `object({...})` | `{}` | No |
| `logging` | `retention_in_days` (`14`), `log_group_class` (`STANDARD` or `INFREQUENT_ACCESS`), `deletion_protection_enabled` (`false`), `log_format` (`JSON` or `Text`), `application_log_level` (null; `TRACE` to `FATAL`), `system_log_level` (null; `DEBUG`, `INFO`, `WARN`); levels JSON only. | `object({...})` | `{}` | No |
| `role` | `inline_policies` (`{}`; name to JSON, not a reserved name), `managed_policy_arns` (`{}`; key to IAM policy ARN). | `object({...})` | `{}` | No |
| `event_sources` | Key (`^[a-z][a-z0-9]{0,31}$`) to `{ arn, enabled = true, batch_size, maximum_batching_window_in_seconds, filter_patterns = [] (at most 5 JSON objects), report_batch_item_failures = false, kms_key_arn (source key), metrics = [] (EventCount, ErrorCount) }`; SQS only `maximum_concurrency` (2 to 1000); streams only `starting_position` (`TRIM_HORIZON`), `starting_position_timestamp`, `bisect_batch_on_function_error` (`true`), `maximum_retry_attempts` (`5`), `maximum_record_age_in_seconds` (`86400`), `parallelization_factor`, `tumbling_window_in_seconds`, `on_failure_destination_arn`. Type from the ARN. | `map(object({...}))` | `{}` | No |
| `failure_destination` | `{ arn (standard SQS queue or SNS topic), kms_key_arn (null = kms_key_arn) }`. Async on-failure destination and default for stream mappings. | `object({...})` | `null` | No |
| `async_invoke` | `maximum_event_age_in_seconds` (`21600`; 60 to 21600), `maximum_retry_attempts` (`2`; 0 to 2), `on_success_arn` (null; standard SQS, standard SNS, Lambda function or EventBridge bus ARN). | `object({...})` | `{}` | No |
| `invokers` | Key (statement ID) to `{ principal (service principal, account ID or role ARN), source_arn, source_account }`. | `map(object({...}))` | `{}` | No |
| `alias` | `create` (`true`), `name` (`live`), `description` (null), `additional_version_weights` (`{}`; at most one version to 0.0 to 1.0). | `object({...})` | `{}` | No |
| `provisioned_concurrency` | `executions` (null; at least 1, at most reserved concurrency when that is 0 or more; needs the alias; not with SnapStart). | `object({...})` | `{}` | No |
| `function_url` | `create` (`false`), `authorization_type` (`AWS_IAM`; `NONE` is public), `invoke_mode` (`BUFFERED` or `RESPONSE_STREAM`), `invoker_arns` (`[]`; account IDs or role ARNs, `AWS_IAM` only), `cors` (null or `{ allow_origins, allow_credentials = false, allow_headers = [], allow_methods = [], expose_headers = [], max_age = 0 }`). Permission statement IDs: with `AWS_IAM`, `UrlInvoke<h>` (`lambda:InvokeFunctionUrl`) and `UrlInvokeFunction<h>` (`lambda:InvokeFunction`, `invoked_via_function_url = true`) per invoker, where `<h>` is the first 12 hex characters of `sha1(<invoker ARN or account ID>)`, so IDs stay stable when `invoker_arns` is reordered; with `NONE`, `UrlInvokePublic` and `UrlInvokeFunctionPublic`. | `object({...})` | `{}` | No |
| `capacity_provider` | Null, or `{ arn, execution_environment_memory_gib_per_vcpu, per_execution_environment_max_concurrency, scaling = null or { min_execution_environments, max_execution_environments } }`. Not with `network`. | `object({...})` | `null` | No |
| `code_signing_config_arn` | Existing code signing configuration ARN; Zip packages only. | `string` | `null` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (null), `disabled` (set of keys), `thresholds` (key to number). Keys in [Alarms](#alarms). | `object({...})` | `{}` | No |

Defaults are the same in every environment. Design-choice defaults (spec OQ-16): `timeout` 30
(AWS default 3), `tracing_mode` `PassThrough`, `logging.retention_in_days` 14,
`deletion_protection_enabled` false, stream retries 5, record age 86400 seconds, `TRIM_HORIZON`,
bisect on, `report_batch_item_failures` false (the code must return `batchItemFailures` when you
turn it on), `iterator_age` threshold 300000 ms.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Function ID (the function name). | No |
| `arn` | Unqualified function ARN. | No |
| `name` | Function name `<application>-<environment>-<name>`. | No |
| `role_arn` | Execution role ARN. | No |
| `role_name` | Execution role name (hash-truncated above 64 characters). | No |
| `invoke_arn` | API Gateway invoke ARN of the alias when it exists, else of the function; the target `invokers` authorize. | No |
| `qualified_arn` | ARN of the latest published version; changes on every code or configuration change. | No |
| `alias_arn` | Alias ARN; null when `alias.create = false`. | No |
| `version` | Latest published version number. | No |
| `function_url` | HTTPS function URL; null when `function_url.create = false`. | No |
| `log_group_name` | `/aws/lambda/<function name>`. | No |
| `log_group_arn` | Log group ARN without `:*`. | No |
| `security_group_id` | The module's security group; null without `network`. | No |
| `event_source_mapping_arns` | `event_sources` key to mapping ARN; `{}` when none. | No |
| `kms_key_arn` | The caller's key ARN, read back by the inline key check. Never null. | No |
| `alarm_arns` | Alarm key to ARN; `{}` when alarms are off. | No |

There is no `endpoint` (the function URL is `function_url`) and no `backup_plan_arn` (exempt, see
[Recovery](#recovery)).

## Caller key policy statements

The module never changes the key policy. Add these when you create the key with `security/kms` at
the root of the stack. `Resource` is `"*"` (the key). Build the function ARN from the naming
formula, `arn:<partition>:lambda:<region>:<account>:function:<application>-<environment>-<name>`,
not from this module's output, or the key and the function form a cycle. The execution role ARN
(`arn:<partition>:iam::<account>:role/<application>-<environment>-<name>-exec`) may only be named
after the role exists (see [IAM eventual consistency](#known-caveats-and-recreation-risks)).

| # | Principal | Actions | Conditions | `security/kms` input |
| --- | --- | --- | --- | --- |
| K1 | The role that runs Terraform (creates or updates the function) | `kms:CreateGrant`, `kms:Encrypt`, `kms:DescribeKey` | none documented; `security/kms` adds `kms:GrantIsForAWSResource = true` to `CreateGrant` | `grant_user_arns` and `key_user_arns`. Lambda creates a grant for the execution role, so the role needs no key statement for environment variables. |
| K1b | Principals that view environment variables or function configuration | `kms:Decrypt` | none | `decrypt_only_arns` |
| K2 | `lambda.amazonaws.com` (Zip packages, `source_kms_key_arn`) | `kms:GenerateDataKey`, `kms:Decrypt` | `kms:EncryptionContext:aws:lambda:FunctionArn` = the function ARN (`security/kms` renders `StringEquals` on the exact ARN) | `service_principals` with `encryption_context = { "aws:lambda:FunctionArn" = "<function ARN>" }`. Lambda adds no grant; without this the package cannot be read. |
| K3 | `logs.<region>.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | `kms:EncryptionContext:aws:logs:arn` = `arn:<partition>:logs:<region>:<account>:log-group:/aws/lambda/<function name>` | `service_principals` with `encryption_context` |
| K4 | `lambda.<region>.amazonaws.com` (event source mapping filter criteria) | `kms:Decrypt` | `aws:SourceArn` like `arn:<partition>:lambda:<region>:<account>:event-source-mapping:*`, `aws:SourceAccount` = account. The encryption-context keys AWS also shows are omitted (spec OQ-4). | `service_principals` with `source_arns` and `source_accounts` |
| K4b | The role that runs Terraform (mappings with a key) | `kms:DescribeKey`, `kms:GenerateDataKey`, `kms:Decrypt` | AWS suggests `kms:ViaService = lambda.<region>.amazonaws.com`; `key_user_arns` has no such condition, so the grant is broader | `key_user_arns` |
| K5 | `lambda.amazonaws.com`, only with `function.durable` | `kms:GenerateDataKey`, `kms:Decrypt` | `aws:SourceAccount` = account, `aws:SourceArn` = the function ARN, `kms:EncryptionContext:aws:lambda:FunctionArn` = the function ARN | `service_principals` with `source_accounts`, `source_arns`, `encryption_context` |
| K5b | Durable functions: the execution role (reads state), the function author (`kms:DescribeKey`, `kms:GenerateDataKey`, `kms:Decrypt`), operators (`kms:Decrypt`) | as listed | AWS scopes them with `kms:ViaService` and the function encryption context; `security/kms` role lists cannot, so they are broader | `decrypt_only_arns`, `key_user_arns` |
| K6 | The execution role, on each source key (SQS queue key, Kinesis stream key, DynamoDB table key when set) | `kms:Decrypt` | none | The module writes the identity side. A same-account role needs no key policy edit (the `security/kms` root statement delegates to IAM); a cross-account role must be named in that key's policy. |
| K7 | The execution role, on the failure and success destination keys | SQS: `kms:GenerateDataKey`, `kms:Decrypt`; SNS: `kms:GenerateDataKey`, `kms:Decrypt` | none | The module writes the identity side; the destination module's README lists the key statement (`integration/dlq` producer of type `iam_role`). |

If the key is created in the same apply as the function, the inline key check runs at apply.

## Execution role policies

Generated as inline policies of the role child, one per concern; the names are reserved in
`role.inline_policies`.

| Policy | Present when | Actions | Resource |
| --- | --- | --- | --- |
| `logs` | always | `logs:CreateLogStream`, `logs:PutLogEvents` | `<log group ARN>:*` (no `CreateLogGroup`: the group is pre-created; sandbox S2) |
| `vpc` | `network` set | the six `ec2` network interface actions | `*` |
| `tracing` | `tracing_mode = "Active"` | `xray:PutTraceSegments`, `xray:PutTelemetryRecords` | `*` |
| `event_sources` | any source | SQS: `sqs:ReceiveMessage`, `sqs:DeleteMessage`, `sqs:GetQueueAttributes`. DynamoDB: `dynamodb:DescribeStream`, `GetRecords`, `GetShardIterator`, plus `dynamodb:ListStreams` on `*`. Kinesis: `kinesis:DescribeStream`, `DescribeStreamSummary`, `GetRecords`, `GetShardIterator`, `ListShards`. Each source also gets `kms:Decrypt` on its key: `event_sources.<key>.kms_key_arn`, default `kms_key_arn` for SQS and Kinesis, none for DynamoDB unless set (spec OQ-5). Statement IDs `Source<key>` and `Source<key>Key`. | each source ARN and key |
| `failure_destination` | `failure_destination` or a stream `on_failure_destination_arn` set | `sqs:SendMessage` or `sns:Publish`, plus `kms:GenerateDataKey`, `kms:Decrypt` on `failure_destination.kms_key_arn` (default `kms_key_arn`) | each destination ARN and key |
| `async_success` | `async_invoke.on_success_arn` set | `sqs:SendMessage`, `sns:Publish`, `lambda:InvokeFunction` or `events:PutEvents`; SQS and SNS also `kms:GenerateDataKey`, `kms:Decrypt` on `kms_key_arn` | the destination ARN and key |
| `ecr_pull` | `package.image_uri` set | `ecr:BatchGetImage`, `ecr:GetDownloadUrlForLayer` | repository ARN built from the URI |
| `durable` | `function.durable` set | `lambda:CheckpointDurableExecution`, `lambda:GetDurableExecutionState` | `<function ARN>:*` |

`ChangeMessageVisibility` and Kinesis `SubscribeToShard` (enhanced fan-out) are not granted. To
add more, pass `role.inline_policies` (for example `integration/sqs` `consumer_policy_json`) or
`role.managed_policy_arns` (for example the Lambda Insights policy with its layer in
`function.layers`).

## Alarms

Created through `observability/cloudwatch/alarm` when `alarms.create = true`. Namespace
`AWS/Lambda`, dimension `FunctionName` = the function name, period 300 seconds, one evaluation
period, `GreaterThanOrEqualToThreshold`, `treat_missing_data = "notBreaching"`. Alarm names are
`<application>-<environment>-<name>-<key>`. `disabled` and `thresholds` accept all eight keys; a
key whose condition does not hold creates nothing.

| Key | Metric (statistic) | Present when | Default threshold | Action in the description |
| --- | --- | --- | --- | --- |
| `errors` | `Errors` (Sum) | always | 1 | Check the log group and the failure destination. |
| `throttles` | `Throttles` (Sum) | always | 1 | Raise reserved concurrency or check the account quota. |
| `duration` | `Duration` (p95) | always | `floor(0.8 * timeout * 1000)` ms | Raise the timeout or memory, or fix the slow dependency. |
| `async_events_dropped` | `AsyncEventsDropped` (Sum) | always | 1 | Inspect the failure destination; check for reserved concurrency 0. |
| `destination_delivery_failures` | `DestinationDeliveryFailures` (Sum) | a failure or success destination, or a stream source | 1 | Check role permissions, FIFO destinations, size limits and the destination key. |
| `recursive_invocations_dropped` | `RecursiveInvocationsDropped` (Sum) | `recursive_loop = "Terminate"` | 1 | Inspect triggers and destinations. |
| `iterator_age` | `IteratorAge` (Maximum) | a DynamoDB or Kinesis source | 300000 ms | Check errors, `parallelization_factor`, shard count. |
| `concurrent_executions` | `ConcurrentExecutions` (Maximum) | `reserved_concurrent_executions >= 1` | `ceil(0.8 * reserved)` | Raise reserved concurrency or find the traffic source. |

Not alarmed: `ProvisionedConcurrencyUtilization` and per-mapping metrics (spec OQ-15).

## Plan-time validation

Every rule below has a negative unit test. "Late" checks are preconditions or postconditions that
run at plan when their inputs are known and at apply otherwise (for example when an ARN comes from
a resource created in the same apply).

| # | Rule | Where |
| --- | --- | --- |
| V01 | `application`, `name` match `[A-Za-z0-9_-]+`; `environment` in `dev`, `staging`, `prod` | variables |
| V02 | Function name at most 64 characters | `name` |
| V03 | At most 46 tags | `tags` |
| V04 to V08 | Exactly one package source; `s3_key` with `s3_bucket`, `s3_object_version` only with it; Zip needs `runtime` and `handler`, Image rejects both; `image_config` Image only, `source_code_hash` Zip only; private ECR URI | `package` |
| V09 | Image repository in the function's Region | function precondition (late) |
| V10 to V21 | Memory, timeout, storage, architecture, layers, environment keys (letter first, 2+ characters, not reserved) and 4,096-character total, reserved concurrency, tracing and recursion values, SnapStart on a Zip runtime Java 11+, Python 3.12+ or .NET 8+, or on a container image (runtime not checked), without extra storage or EFS, durable ranges, runtime management (Zip only, version ARN exactly with `Manual`), EFS access point, `/mnt/` path and `network` | `function` |
| V22 | VPC, subnet and group IDs; at most 16 subnets and 4 extra groups; one destination per egress rule; ports unless `-1`; CIDR and ID shapes | `network` |
| V23, V25 | Subnets in `network.vpc_id`; dual-stack subnets for IPv6 | `data.aws_subnet` postconditions (late) |
| V24 | Two AZs with `ha.multi_az` | function precondition (late) |
| V26, V28 | Not with `network`; capacity provider ARN (shape inferred from the Lambda Managed Instances security page, spec OQ-9); scaling min at most max | `capacity_provider` |
| V27 | Security group name does not start with `sg-` | `application` |
| V29 | Retention value, log class, format and levels | `logging` |
| V30 to V38 | Key format; ARN is exactly one of SQS queue, DynamoDB stream, Kinesis stream (the error names the key); no cross-type fields; SQS FIFO batch at most 10 and no window, standard at most 10,000, batch over 10 needs a window; stream batch and window; at most 5 JSON filters; `maximum_concurrency` 2 to 1000; stream ranges; starting position (AT_TIMESTAMP Kinesis only, RFC 3339); metrics | `event_sources` |
| V39 | Failure destinations are standard SQS or SNS (no FIFO); key ARNs | `failure_destination`, `event_sources` |
| V40 | Destinations are not an event source of the function (variables) or the function itself (function precondition, late) | `failure_destination`, `async_invoke`, function |
| V41, V42 | Success destination type; event age and retry ranges | `async_invoke` |
| V43 | Alias name; at most one weighted version | `alias` |
| V44 | Executions at least 1, needs the alias, at most reserved concurrency, not with SnapStart | `provisioned_concurrency` |
| V45 | URL auth and mode; invokers only with `AWS_IAM`; CORS sizes | `function_url` |
| V46 | Invoker principal and source rules; never `*` | `invokers` |
| V47 | Code signing ARN; Zip only | `code_signing_config_arn` |
| V48, V49 | Reserved policy names, JSON policies, policy ARNs; boundary ARN | `role`, `permissions_boundary_arn` |
| V50 | Known alarm keys | `alarms` |
| V51 | Key ARN or key ID form | `kms_key_arn` |
| V52 | Every ARN input in the current partition (an inference, as in the iam-role module); an SQS source in the function's Region (spec OQ-10) | function and mapping preconditions (late) |

Not validated (AWS enforces at apply): the 20 KB resource policy size, the 10,240-character inline
role policy total, concurrency and storage quotas, the queue visibility timeout against the
function timeout, DynamoDB and Kinesis source Regions, and the runtime list itself.

## Integration

| Consumer or producer | Wiring | Policy it needs |
| --- | --- | --- |
| `integration/sqs` (trigger) | its `arn` into `event_sources`; this `role_arn` into its `event_sources` | queue policy written by `integration/sqs`; identity side here |
| `integration/dlq` (failure destination) | its `arn` into `failure_destination.arn`; this `role_arn` into its `producers` | `sqs:SendMessage` in its queue policy; key statement K7 |
| `database/dynamodb`, Kinesis | `stream_arn` / stream ARN into `event_sources` | identity side here; reader maps on the source module if it has one |
| `security/secrets-manager` | `role_arn` into `reader_role_arns`; or `arn` as the rotation function with an `invokers` entry for `secretsmanager.amazonaws.com` | |
| API Gateway, EventBridge, SNS, S3, CloudWatch Logs subscriptions, Cognito, AppSync, Step Functions | `invoke_arn` or `alias_arn`; an `invokers` entry with the service principal and `source_arn` (S3 also `source_account`) | |
| `compute/ecr` | `repository_url` into `package.image_uri`; `role_arn` into its pull principals | cross-account pulls need both sides |
| `storage/efs` | access point ARN into `function.file_system`; `role_arn` into its client roles | file system policy `ClientMount`, `ClientWrite` |

An S3 bucket module that writes its own `aws_lambda_permission` and an `invokers` entry here can
coexist (additive statements with different IDs). Never manage the function's policy with
`aws_lambda_resource_policy`; it replaces these statements.

## Recovery

AWS Backup does not support Lambda (AWS Backup feature availability page), so the module creates
no vault (standard 3.2 exemption). Recovery is the Terraform code plus the artifact: published
versions stay until you delete them, S3 objects are pinned by `s3_object_version` and images by
digest. Restore procedure: point the alias at a known-good published version
(`alias.additional_version_weights` for a gradual shift), or apply an earlier
`package.s3_object_version` or image digest. Log retention is controlled by
`logging.retention_in_days` (default 14).

## High availability and network

Lambda runs in several AZs of the Region without a setting. For a VPC function, `ha.multi_az`
(default `true`) requires subnets in at least two AZs (Lambda resilience guide). Deleting a VPC
function can leave its network interfaces for up to 45 minutes, which blocks the security group
delete: set `network.replacement_security_group_ids` (for example the VPC default group) so the
provider swaps groups before destroy. The function delete timeout is 60 minutes.

## Known caveats and recreation risks

- **Recreation triggers.** Changing `application`, `environment` or `name` replaces the function,
  role, log group, alias and mappings. `package_type` (switching between Zip and Image) and adding
  or removing `function.durable` replace the function. A mapping's `arn` and `starting_position`
  replace the mapping; a recreated stream mapping replays from `starting_position` (duplicates
  with `TRIM_HORIZON`).
- **Role re-creation.** If the execution role is re-created, the KMS grant Lambda made for the old
  role is stale and invocations fail with `KMSAccessDeniedException`. `terraform_data.role_identity`
  tracks the role's unique ID and the function is replaced with the role.
- **IAM eventual consistency** (standard 5). A function created right after its role can fail with
  "role cannot be assumed", and a key policy that names a new role can fail with an invalid
  principal. Re-run the apply; name the role in a key or queue policy only after it exists.
- **Exclusive role.** Policies attached to the role outside this module are removed on apply.
- **Drift.** Code deployed outside Terraform (`update-function-code`) is reverted on the next apply
  (spec OQ-7). Each change publishes a version that counts toward the code storage quota.
- **Late log group.** If the function runs after its log group is deleted, Lambda re-creates
  `/aws/lambda/<function>` without a key or retention and the next apply fails with "already
  exists"; delete that group by hand.
- **SQS triggers.** Set the queue visibility timeout to at least six times the function timeout and
  the redrive `maxReceiveCount` to at least 5. AWS rejects a mapping whose function timeout exceeds
  the visibility timeout at create, but not when the timeout grows later.
- **Stream retries are finite** (5 retries, 1 day, bisect on) and failed batch metadata goes to the
  failure destination; with no destination those records are dropped after the limits.
- **Destinations replace the function DLQ.** The old `dead_letter_config` is not used; failure
  records are JSON invocation records (request, response, error), not the original event with
  attributes (spec OQ-6).
- **SnapStart with container images** is allowed (AWS supports SnapStart for Zip and container
  images). The base image must be Java 11 or later, Python 3.12 or later or .NET 8 or later; an
  image package has no `runtime`, so the module cannot check this at plan (what Lambda does with
  an unsupported base image is unconfirmed; sandbox S6 covers it). The storage, EFS and
  provisioned-concurrency checks apply to images too.
- **Unconfirmed combinations** (spec OQ-3, OQ-18): versions, aliases, provisioned concurrency,
  SnapStart and durable functions on a capacity provider, and durable functions outside their
  Regions are not blocked at plan; sandbox S6 tries them.
- **ECR keys.** Whether a CMK-encrypted ECR repository needs key access for the execution role is
  unconfirmed (spec OQ-20).

## Quotas and limits

Not checked at plan (standard 8.9); see
<https://docs.aws.amazon.com/lambda/latest/dg/gettingstarted-limits.html>: concurrent executions
(1,000 by default per Region, 100 must stay unreserved), 15 control-plane requests per second
across Lambda APIs, 300 GB code storage (every published version counts), 5 layers, 4 KB
environment variables, 6 MB synchronous and 1 MB asynchronous payloads, 20 KB function resource
policy, 10,240 characters of inline role policy, 3,000 network interfaces per VPC, 1,000 capacity
providers per account. Values as read by discovery on 2026-12-17.

## AWS references

- Environment variables and their KMS encryption: <https://docs.aws.amazon.com/lambda/latest/dg/configuration-envvars.html>, <https://docs.aws.amazon.com/lambda/latest/dg/configuration-envvars-encryption.html>
- Zip package encryption (`source_kms_key_arn`): <https://docs.aws.amazon.com/lambda/latest/dg/encrypt-zip-package.html>
- Event filtering and filter criteria encryption: <https://docs.aws.amazon.com/lambda/latest/dg/invocation-eventfiltering.html>
- Durable execution encryption and security: <https://docs.aws.amazon.com/lambda/latest/dg/durable-encryption.html>, <https://docs.aws.amazon.com/lambda/latest/dg/durable-security.html>
- Quotas and limits: <https://docs.aws.amazon.com/lambda/latest/dg/gettingstarted-limits.html>
- Asynchronous invocation destinations and record format: <https://docs.aws.amazon.com/lambda/latest/dg/invocation-async-retain-records.html>
- Recursive loop detection: <https://docs.aws.amazon.com/lambda/latest/dg/invocation-recursion.html>
- Provisioned and reserved concurrency: <https://docs.aws.amazon.com/lambda/latest/dg/provisioned-concurrency.html>, <https://docs.aws.amazon.com/lambda/latest/dg/configuration-concurrency.html>
- VPC access and network interfaces: <https://docs.aws.amazon.com/lambda/latest/dg/configuration-vpc.html>
- SnapStart supported runtimes, package types (Zip and container images) and unsupported features: <https://docs.aws.amazon.com/lambda/latest/dg/snapstart.html>
- Function URL authorization and configuration (both permissions per invoker): <https://docs.aws.amazon.com/lambda/latest/dg/urls-auth.html>, <https://docs.aws.amazon.com/lambda/latest/dg/urls-configuration.html>
- Resource-based policies (`invokers`): <https://docs.aws.amazon.com/lambda/latest/dg/access-control-resource-based.html>
- SQS event sources, visibility timeout and partial batch responses: <https://docs.aws.amazon.com/lambda/latest/dg/services-sqs-configure.html>, <https://docs.aws.amazon.com/lambda/latest/dg/with-sqs.html>
- DynamoDB stream event sources: <https://docs.aws.amazon.com/lambda/latest/dg/services-dynamodb-eventsourcemapping.html>
- Kinesis event sources: <https://docs.aws.amazon.com/lambda/latest/dg/services-kinesis-create.html>
- Container images: <https://docs.aws.amazon.com/lambda/latest/dg/images-create.html>
- EFS file systems: <https://docs.aws.amazon.com/lambda/latest/dg/configuration-filesystem-efs.html>
- Code signing: <https://docs.aws.amazon.com/lambda/latest/dg/configuration-codesigning.html>
- Logging, log groups and log levels: <https://docs.aws.amazon.com/lambda/latest/dg/monitoring-cloudwatchlogs.html>, <https://docs.aws.amazon.com/lambda/latest/dg/monitoring-cloudwatchlogs-loggroups.html>, <https://docs.aws.amazon.com/lambda/latest/dg/monitoring-cloudwatchlogs-log-level.html>
- Metrics used by the alarms: <https://docs.aws.amazon.com/lambda/latest/dg/monitoring-metrics-types.html>, <https://docs.aws.amazon.com/lambda/latest/dg/monitoring-metrics-view.html>
- Resilience (multi-AZ): <https://docs.aws.amazon.com/lambda/latest/dg/security-resilience.html>
- X-Ray tracing: <https://docs.aws.amazon.com/lambda/latest/dg/services-xray.html>
- Execution role: <https://docs.aws.amazon.com/lambda/latest/dg/lambda-intro-execution-role.html>
- Lambda Managed Instances, capacity providers, quotas, security, scaling and deployments: <https://docs.aws.amazon.com/lambda/latest/dg/lambda-managed-instances.html>, <https://docs.aws.amazon.com/lambda/latest/dg/lambda-managed-instances-capacity-providers.html>, <https://docs.aws.amazon.com/lambda/latest/dg/lambda-managed-instances-quotas.html>, <https://docs.aws.amazon.com/lambda/latest/dg/lambda-managed-instances-security.html>, <https://docs.aws.amazon.com/lambda/latest/dg/lambda-managed-instances-scaling.html>, <https://docs.aws.amazon.com/lambda/latest/dg/lambda-managed-instances-deployments.html>
- Lambda API: function, event source mapping, function URL and CORS, alias routing, invoke config, durable config: <https://docs.aws.amazon.com/lambda/latest/api/API_CreateFunction.html>, <https://docs.aws.amazon.com/lambda/latest/api/API_CreateEventSourceMapping.html>, <https://docs.aws.amazon.com/lambda/latest/api/API_CreateFunctionUrlConfig.html>, <https://docs.aws.amazon.com/lambda/latest/api/API_Cors.html>, <https://docs.aws.amazon.com/lambda/latest/api/API_AliasRoutingConfiguration.html>, <https://docs.aws.amazon.com/lambda/latest/api/API_PutFunctionEventInvokeConfig.html>, <https://docs.aws.amazon.com/lambda/latest/api/API_DurableConfig.html>
- Generated role actions, from the AWS managed policies (none is attached): <https://docs.aws.amazon.com/aws-managed-policy/latest/reference/AWSLambdaBasicExecutionRole.html>, <https://docs.aws.amazon.com/aws-managed-policy/latest/reference/AWSLambdaSQSQueueExecutionRole.html>, <https://docs.aws.amazon.com/aws-managed-policy/latest/reference/AWSLambdaDynamoDBExecutionRole.html>, <https://docs.aws.amazon.com/aws-managed-policy/latest/reference/AWSLambdaKinesisExecutionRole.html>, <https://docs.aws.amazon.com/aws-managed-policy/latest/reference/AWSLambdaVPCAccessExecutionRole.html>, <https://docs.aws.amazon.com/aws-managed-policy/latest/reference/AWSXRayDaemonWriteAccess.html>
- DynamoDB actions and resource types (`dynamodb:ListStreams` on `*`): <https://docs.aws.amazon.com/service-authorization/latest/reference/list_amazondynamodb.html>
- DynamoDB stream encryption: <https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/encryption.howitworks.html>
- Kinesis consumer key permissions: <https://docs.aws.amazon.com/streams/latest/dev/permissions-user-key-KMS.html>
- Security group creation (the module's group carries no ingress rule and no egress rule unless `network.egress_rules` adds one): <https://docs.aws.amazon.com/AWSEC2/latest/APIReference/API_CreateSecurityGroup.html>
- AWS Backup feature availability (Lambda not listed, read 2026-12-17): <https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html>
