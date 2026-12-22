# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

Breaking rewrite of `compute/lambda` to the AWS module standard. Bump the major version (the minor
version while pre-1.0). No `moved` or `removed` blocks are provided: every resource address
changes, so every resource is recreated. Plan the upgrade as a new deployment.

### Breaking changes

- Provider floor `hashicorp/aws >= 6.75.0`, no upper bound (was `>= 6.0.0, < 7.0.0`). The
  `hashicorp/archive` provider is no longer required.
- `name` is required (it was optional with a null default) and the function name is always
  `<application>-<environment>-<name>`, at most 64 characters (validated, not truncated).
  `application` and `name` accept letters, digits, `_` and `-`. `environment` accepts only `dev`,
  `staging` or `prod`.
- Governance tags (`Application`, `Environment`, `Name`, `ManagedBy = "Terraform"`) are merged last
  and win over caller tags; `ManagedBy` is new. `ignore_changes` on `tags` is gone.
- `kms_key_arn` is required (key ARN or key ID) and checked inline: enabled, customer managed,
  `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account, same Region and partition. It also sets
  `source_kms_key_arn` for Zip packages, durable state and every event source mapping. The
  `source_kms_key_arn` input is removed.
- Package inputs `package_type`, `image_uri`, `runtime`, `handler`, `filename`, `s3_bucket`,
  `s3_key` move into one required `package` object (exactly one of `image_uri`, `filename`,
  `s3_bucket`; the package type is derived). `ignore_changes` on the code arguments is gone:
  Terraform owns the code reference and reverts out-of-band deploys.
- The generated bootstrap package (`bootstrap_message`, `bootstrap_status_code`, the
  `archive_file`) is removed; code is always caller-supplied.
- `architectures`, `memory_size`, `timeout`, `reserved_concurrent_executions`,
  `tracing_config_mode`, `environment_variables`, `additional_layers`,
  `runtime_management_config` and `durable_config` move into the `function` object
  (`architecture` is a string, `layers`, `tracing_mode`, `runtime_management`, `durable`).
- `vpc_config` becomes `network`. The module now creates its own default-deny security group
  (no ingress, no egress unless `network.egress_rules` adds rules); pass existing groups in
  `network.additional_security_group_ids`. A VPC function needs subnets in two AZs while
  `ha.multi_az` (default `true`).
- `secret_arns` is removed. Grant secret access with `security/secrets-manager`
  `reader_role_arns = [module.<lambda>.role_arn]` or `role.inline_policies`.
- `dead_letter_config_target_arn` and `async_invoke_config` are replaced by `failure_destination`
  and `async_invoke`. Failed asynchronous events now go to an on-failure destination, whose
  messages are JSON invocation records (request payload, response, error), not the original event
  with `RequestID`, `ErrorCode` and `ErrorMessage` attributes. Update DLQ consumers.
- `sqs_event_sources` becomes `event_sources`, which also accepts DynamoDB and Kinesis stream ARNs
  (type derived from the ARN). The default `maximum_concurrency = 2` is gone (AWS default).
- `cloudwatch_logs` becomes `logging`. The log group is created by
  `observability/cloudwatch/log-group`; `deletion_protection_enabled` now defaults to `false`; the
  per-group `kms_key_id` override is removed (one key); retention stays 14 days.
- `custom_iam_policies` (list of ARNs) becomes `role.managed_policy_arns` (map). The execution role
  is created by `security/iam/role`, is named `<application>-<environment>-<name>-exec`, and is
  exclusive: inline policies and attachments not passed through `role` are removed on apply. The
  customer managed policy and the AWS managed X-Ray attachment are replaced by generated inline
  policies.
- The deployer role (`create_deployer_role`, `deployer_role_name`,
  `deployer_principal_arn_patterns`, `artifact_bucket_arn`, `artifact_prefix`) is removed. Create a
  CI role with `security/iam/role`.
- `enable_application_signals` and `enable_lambda_insights` are removed (they hard-coded a layer
  ARN). Pass the layer in `function.layers` and the policy in `role.managed_policy_arns`.
- The fixed `ephemeral_storage { size = 512 }`, `skip_destroy = false` and
  `replace_security_groups_on_destroy = false` become `function.ephemeral_storage_mb` (default
  512), a fixed `skip_destroy = false` and `network.replacement_security_group_ids` (setting it
  turns on the replacement on destroy); `publish = true` stays fixed.
- `alias_name` and `provisioned_concurrency` become the `alias` object (`create` default `true`,
  `name` default `live`) and the `provisioned_concurrency` object (`executions`).
  Provisioned-concurrency autoscaling is deferred until plan row 1.10 (`management/auto-scaling`)
  exists and will arrive as an additive change.
- Outputs `function_arn`, `function_name` are replaced by `arn`, `name` and `id`; `alias_arn`,
  `role_arn` and `role_name` stay. New: `invoke_arn`, `qualified_arn`, `version`, `function_url`,
  `log_group_name`, `log_group_arn`, `security_group_id`, `event_source_mapping_arns`,
  `kms_key_arn`, `alarm_arns`.

### Added

- Event source mappings for SQS, DynamoDB streams and Kinesis with least-privilege statements per
  source ARN and source key, finite stream retry defaults and failure destinations.
- Asynchronous invocation config on the function and the alias, with failure (SQS or SNS) and
  success (SQS, SNS, Lambda, EventBridge bus) destinations.
- `aws_lambda_function_recursion_config` driven by `function.recursive_loop` (default `Terminate`).
- Optional function URL (`AWS_IAM` default, `NONE` as an explicit public opt-in) with both
  required permissions per invoker; `invokers` for resource-based invoke permissions on the alias.
- Optional Lambda Managed Instances capacity provider reference and scaling config, code signing
  configuration reference, EFS access point, SnapStart (Zip, or a container image whose base
  image is Java 11+, Python 3.12+ or .NET 8+) and durable execution.
- `terraform_data.role_identity`: re-creating the execution role replaces the function so Lambda
  renews its KMS grant.
- Alarms through `observability/cloudwatch/alarm` (keys `errors`, `throttles`, `duration`,
  `async_events_dropped`, `destination_delivery_failures`, `recursive_invocations_dropped`,
  `iterator_age`, `concurrent_executions`), off by default.
- Plan-time validation of every input (V01 to V52 in the README) and the inline key check.

### Recreation on upgrade

- The function moves from `aws_lambda_function.this` with the old role and log group to new
  addresses and a new role; it is replaced. With the same `application`, `environment` and `name`
  the function name is unchanged, so the old function must be deleted first (destroy the old
  module instance, then apply the new one): a create before delete fails with "already exists".
- The log group `/aws/lambda/<function>` keeps its name but moves into a child module and is
  replaced; its log data is deleted with the old group. Export logs you need first. The old module
  defaulted `deletion_protection_enabled = true`: set it to `false` on the old module and apply
  before the destroy, or the delete fails.
- The execution role is renamed (`-exec` suffix) and replaced; key policies, queue policies and
  secret policies that name the old role ARN must be updated (see the README caller key policy
  statements and the IAM retry note).
- SQS mappings are replaced; stream mappings are new and replay from `starting_position`.
- The alias, provisioned concurrency config, invoke configs and recursion config are replaced; the
  function version numbering restarts at 1.
- Invoke permissions created outside the module on the old function are lost with it.
