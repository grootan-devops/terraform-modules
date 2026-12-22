## 8a. Reference sources and service references

Modules are written against these sources, in this order of authority:

1. **Provider argument reference.** The `hashicorp/aws` provider docs are published from the provider
   source repository: `website/docs/r/<resource>.html.markdown` and `website/docs/d/<data>.html.markdown`
   on GitHub. The registry page (`registry.terraform.io/providers/hashicorp/aws/latest/docs/...`) is
   rendered client-side, so fetching it directly returns an empty shell. Read the source file or the
   registry JSON API instead.
2. **Provider schema of the pinned version.** `terraform providers schema -json` after `terraform init`
   with the version in `versions.tf`. This is the final check for argument names and types.
3. **Official AWS documentation** for behaviour, limits, HA, and security: `docs.aws.amazon.com`.

A module records the provider version it was validated against in its README.

**Latest resources only.** Modules are designed against the latest AWS provider release and the
latest AWS product for the service. Use the current resources (for example
`aws_eventbridgev2_event_bus` for the current custom event bus), not deprecated or legacy ones.
A legacy resource is allowed only when the latest one cannot do the job, and the module's spec
names it with the reason. Scope is not labelled "v1", "phase 1" or similar.

### 8a.0 Procedure for any service

Every module, whatever the service, is built in this order. The SQS section below is the worked
example. Do not skip a step, and record the output of each step in the module README.

1. **Scope the module.** Name the resource family and the one primary resource. Write the
   resources that are out of scope (for example, an ALB module does not create the target group's
   targets or the VPC).
2. **Read the provider argument reference** for each resource in the family. Use the provider
   source file `website/docs/r/<resource>.html.markdown`. Record each argument's type, range,
   default, and whether it is deprecated.
3. **Read the pinned provider schema** (`terraform providers schema -json`) and confirm the names and
   types match step 2. The schema wins on any mismatch.
4. **Map the dependency graph.** List every related resource, and for each one whether the module
   creates it, accepts it as an input, or leaves it to the caller. Stateful resources owned by
   another module are inputs, not outputs of this module.
5. **Read the official AWS guidance** for the service's security, resilience, quotas and failure
   modes. Record the page URL for each claim in the module README.
6. **Decide the baseline** using section 3: a switch for each optional resource (alarms), alarms
   and their keys, backup or native recovery, `kms_key_arn` (section 3.3), the HA input, and the
   output contract (section 4).
7. **Decide the triggers and integrations** as contracts (consumers, producers, target ARNs,
   security group IDs). Write the least-privilege IAM and resource policies they require.
8. **Check for region and multi-region needs.** A few services are regional constraints, such as
   CloudFront-scoped WAFv2 in `us-east-1`. Those become preconditions, not a `region` variable.
9. **Write tests and examples** (section 7) and run the verification gate.

Examples of the same procedure for services not yet built:

- **WAFv2** (`aws_wafv2_web_acl`, `aws_wafv2_ip_set`, `aws_wafv2_rule_group`,
  `aws_wafv2_web_acl_association`, logging configuration). Scope is `REGIONAL` or `CLOUDFRONT`.
  `CLOUDFRONT` must be in `us-east-1`, which becomes a precondition under step 8. The association
  depends on an ALB, API Gateway or CloudFront resource that the module does not own.
- **Application Load Balancer** (`aws_lb`, `aws_lb_target_group`, `aws_lb_listener`,
  `aws_lb_listener_rule`, `aws_lb_target_group_attachment`). Also check the Classic ELB and Network
  Load Balancer families, which have separate resources. Targets, certificates (ACM) and security
  groups are inputs. Access logs go to an S3 bucket owned elsewhere. Deletion protection is a
  caller input, not derived from `environment` (standard 02: environment is a label only). Check that a Network Load Balancer can use the same module family, because it does
  not support every ALB option.

Neither of these has been read yet. Running step 2 to step 5 for each is the next task before either
module is written.

### 8a.1 SQS (`modules/aws/integration/sqs`)

**Resource family and dependencies** (from the provider docs):

| Resource | Role | Required when |
| --- | --- | --- |
| `aws_sqs_queue` | Source queue | Always |
| `integration/dlq` (separate module) | Dead-letter queue, its redrive allow policy and its alarms | Always, when a queue has a DLQ (see the `dlq` module) |
| `aws_sqs_queue_redrive_policy` | Attaches the DLQ to the source queue | Always (the DLQ ARN is an input) |
| `aws_sqs_queue_policy` | Resource policy for producers (for example EventBridge or SNS) | Any producer besides the owner account |
| `aws_cloudwatch_metric_alarm` | Alarms (see 3.1) | `alarms.create = true` (off by default) |
| `aws_kms_key` and `aws_caller_identity` (data sources) | The inline key check (file 03 3.3): checks the caller's `kms_key_arn` (customer managed, enabled, spec, usage, account) | Always. The module creates no key, alias or key policy |
| `aws_iam_policy_document` | Consumer and producer statements | Integration inputs are set |

Use the separate `aws_sqs_queue_redrive_policy` resource (source queue) and `aws_sqs_queue_redrive_allow_policy` (in `integration/dlq`). The
inline `redrive_policy` and `redrive_allow_policy` arguments drift-detect only when configured, and the
provider docs recommend the separate resources.

**Arguments that matter to the pilot** (from the provider docs):

- `name`: 1 to 80 characters, letters, digits, underscore and hyphen. FIFO names must end in `.fifo`.
- `fifo_queue`, `content_based_deduplication`, `deduplication_scope`, `fifo_throughput_limit`:
  FIFO-only. The DLQ must match the source queue's FIFO setting.
- `visibility_timeout_seconds`: 0 to 43200. Set it above the consumer's worst-case processing time.
- `message_retention_seconds`: 60 to 1209600 (14 days). The module default is 7 days, and the
  caller can change it up to the 14-day cap. The DLQ is created by `integration/dlq`, which
  takes its own retention. The `sqs` module checks the DLQ ARN it receives and does not create one.
- `receive_wait_time_seconds`: 0 to 20. Default 0 (short polling). The module defaults to 20 for
  long polling, which reduces empty receives.
- `delay_seconds`: 0 to 900.
- `max_message_size`: 1024 to 1048576 bytes.
- `kms_master_key_id` and `kms_data_key_reuse_period_seconds` (60 to 86400, default 300): encryption.
  `kms_master_key_id` is always the caller's required `kms_key_arn`, on the queue and the DLQ.
  `sqs_managed_sse_enabled` is never set; SQS-managed encryption is not an option.
- `policy`: the provider docs warn that a queue policy without `"Version": "2012-10-17"` can hang
  create or update. The module always sets the version.

**Triggers and integrations** (inputs, not owned resources):

- `event_sources`: a map of consumer IAM role ARNs (Lambda or ECS). The module writes a consumer
  policy with `sqs:ReceiveMessage`, `DeleteMessage`, `GetQueueAttributes` and `ChangeMessageVisibility`,
  plus `kms:Decrypt` on the caller's key. The module does not attach the policy to any role, because
  `security/iam/role` removes policies it did not create. The module outputs `consumer_policy_json` and
  adds one `ConsumerRoles` statement to the queue policy. The caller attaches the JSON to each consumer role,
  in any account.
- `producers`: a map of ARNs. The type comes from the ARN: an SNS topic (`sns`), an EventBridge rule
  (`eventbridge`), an S3 bucket (`s3`) or an IAM role (`iam_role`). S3 cannot send to FIFO queues. A
  queue cannot send to another queue, so queues are not producer types. The module writes the queue
  policy, grants only `sqs:SendMessage`. The README lists the matching key policy statements, which the
  caller adds when it creates the key with `security/kms`.
- `queue_policy_statements`: extra queue policy statements for services or accounts that are not
  producers or consumers. The TLS-only deny is always present and cannot be replaced.

**AWS guidance applied** (AWS docs; search results from the AWS documentation tool):

- **Dead-letter queues.** Set `maxReceiveCount` high enough for real retries. The default of 3 is
  the minimum. The redrive allow policy supports `byQueue` (up to 10 source queues), `allowAll` and
  `denyAll`. The module defaults to `byQueue` with the single source queue.
- **Alarms.** Alarm on messages arriving in the DLQ, and on `ApproximateAgeOfOldestMessage` for the
  source queue. The AWS Compute Blog describes an alarm on DLQ arrivals as the way to catch
  consumer failures early.
- **Encryption.** Encryption with the caller's customer managed key is mandatory. It encrypts the
  message body only, not metadata or metrics. Producers need
  `kms:GenerateDataKey` and `kms:Decrypt`. Consumers need `kms:Decrypt`. A customer managed key's
  policy must grant those to each producer and consumer. Cross-account access requires a customer
  managed key, not the AWS managed `alias/aws/sqs` key.
- **Key policy (least privilege).** The module creates no key policy. Its README lists the
  statements the caller puts in the key policy (through `security/kms` `service_principals`,
  `key_user_arns` and `decrypt_only_arns`): the SNS, EventBridge and S3 services when they are
  producers, with `kms:GenerateDataKey` and `kms:Decrypt` scoped with `aws:SourceAccount` and
  `aws:SourceArn`; IAM-role producers as key users; and consumers `kms:Decrypt` only.
  `kms_data_key_reuse_period_seconds` trades KMS cost against refresh frequency; the module
  default is 300 seconds.
- **Resilience.** The provider exposes no multi-AZ setting for `aws_sqs_queue`. For this module the
  HA controls are the DLQ, the alarms and the retention window. I did not verify the AWS
  regional-redundancy wording in this pass, so check it against the SQS developer guide before
  citing it in a client document.
- **Region.** The provider docs list a per-resource `region` argument on `aws_sqs_queue`. This
  standard still does not expose it (see [Region and providers](06-provider-terraform-secrets.md#region-and-providers)). The stack
  sets the region through its provider.

**Status in `modules/aws/integration/sqs`** (the pilot). Resolved there: `create` switch (removed,
replaced by per-object switches), alarms object (`disabled`, off by default), the DLQ always created with `dlq.message_retention_seconds`, ARN-only `producers` and
`event_sources` with types derived from the ARN, `queue_policy_statements`, and no environment-driven
defaults. Open against the KMS rule (section 3.3): the sample's `kms` object must be replaced by a
required `kms_key_arn` checked with the inline key check (file 03 3.3), and the SQS-managed encryption
option removed. The old `modules/aws/integration/sqs` still has the previous shape and is replaced by the
sample when the pilot is promoted.
