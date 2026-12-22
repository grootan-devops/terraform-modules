# AWS Batch Module

Creates an AWS Batch setup for Fargate jobs: managed compute environments (on-demand or Spot),
fair-share scheduling policies, job queues, container job definitions, the execution role those jobs
use to pull images, read secrets and write logs, and an encrypted job log group. The module creates
no KMS key, no network and no job role: those are inputs.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0 (unit tests use `mock_provider`).

Specification: [`docs/superpowers/specs/aws/compute-batch.md`](../../../../docs/superpowers/specs/aws/compute-batch.md).

## Managed resources

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_batch_compute_environment.this` | Owned, `for_each` on `compute_environments` | Name `<rendered>-<key>`. Type MANAGED, Fargate only. |
| `aws_batch_scheduling_policy.this` | Owned, `for_each` on `scheduling_policies` | Fair share. |
| `aws_batch_job_queue.this` | Owned, `for_each` on `job_queues` | Compute environments ordered by list position. |
| `aws_batch_job_definition.this` | Owned, `for_each` on `job_definitions` | Container type, `FARGATE` only. |
| `aws_iam_role.execution` | Owned, one per module | ECS task execution role (`ecs-tasks.amazonaws.com`). Not the AWS managed execution policy. |
| `aws_iam_role_policy.execution` | Owned | Scoped to the ECR repositories, secrets and parameters the jobs name. |
| `aws_cloudwatch_log_group.this` | Owned, `this` | `/aws/batch/<rendered>`, encrypted with `kms_key_arn`. |
| Job role | Referenced | `job_definitions[*].job_role_arn`, created by the caller. |
| Service role | Referenced | `compute_environments[*].service_role_arn`, optional. |
| Subnets and security groups | Referenced | Created by the network stack. Default-deny rules are the caller's. |
| KMS key | Referenced | Created by the caller with `security/kms`. |

## Security

- **Encryption at rest.** The job log group is encrypted with `kms_key_arn`. The key is checked inline
  in `data.tf` (standard 03 section 3.3). Fargate task ephemeral storage is not a KMS input of Batch
  (open item O1).
- **Secrets by ARN only.** `job_definitions[*].secrets` maps variable names to Secrets Manager or SSM
  Parameter Store ARNs. Plain values are rejected at plan time. Secret values never reach state.
- **Image pulls** are limited to the ECR repositories named by the images. Images from other registries
  are not granted by the module.
- **Execution role trust** has `aws:SourceAccount`. The `ecr:GetAuthorizationToken` action is on `*`
  because the API requires it.
- **Logs** are on by default with 30 days retention (`logs.retention_in_days`).

## Caller key policy

The module changes no key policy. Put this statement in the key created with `security/kms`:

- **KP1** `logs.<region>.amazonaws.com`: `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`,
  `kms:GenerateDataKey*` and `kms:Describe*`, conditioned on `kms:EncryptionContext:aws:logs:arn`
  equal to `arn:<partition>:logs:<region>:<account>:log-group:/aws/batch/<rendered name>`.

The execution role needs no key-policy statement (root delegation). A key without the root statement
needs the role added as a decrypt-only principal after it exists (standard 05 retry).

## Inputs

| Name | Type | Default | Rule |
| --- | --- | --- | --- |
| `application`, `environment`, `name` | string | required | `environment` is dev, staging or prod. The rendered prefix is at most 86 characters. |
| `kms_key_arn` | string | required, not nullable | Standard KMS block. |
| `tags` | map(string) | `{}` | At most 46. |
| `logs` | object | `{ retention_in_days = 30 }` | 1 to 3653 days. |
| `compute_environments` | map(object) | `{}` | Subnets and security groups are IDs, validated. `fargate_spot` (false), `max_vcpus` (16), `state`, `service_role_arn`. |
| `scheduling_policies` | map(object) | `{}` | `share_decay_seconds` (3600), `share_distribution`. |
| `job_queues` | map(object) | `{}` | `priority` 0 to 1000, `compute_environment_keys` (must exist), `scheduling_policy_key`, `state`. |
| `job_definitions` | map(object) | `{}` | `image`, `command`, `vcpu` and `memory_mib` (a Fargate pair), `ephemeral_storage_gib` (21 to 200), `environment`, `secrets`, `job_role_arn`, `assign_public_ip` (false), `readonly_root_filesystem` (true), `platform_version` (LATEST), `retry_attempts` (1), `timeout_seconds` (3600). |

Cross-checks at plan time: queue compute environment and scheduling policy keys exist; vCPU and memory
form a Fargate pair; secret values are ARNs; ECR image URIs are scoped by the role.

## Outputs

`compute_environment_arns`, `job_queue_arns`, `job_definition_arns`, `scheduling_policy_arns` (maps),
`execution_role_arn`, `log_group_name`, `kms_key_arn`. None sensitive.

## Deferred and gaps

- **EventBridge rules and targets** (the partial module had them) are not in this version. Schedule
  jobs from the caller's EventBridge rules with the queue and definition ARNs, or add a follow-up
  module that owns the scheduler role.
- **Alarms.** None in this version. Job failure and queue backlog signals are better taken from
  EventBridge job state events and the queue metrics; a follow-up adds them through
  `observability/cloudwatch/alarm`.
- **EC2 compute environments** are not supported. Fargate only.
- **Ephemeral storage encryption.** Batch does not take a customer key for Fargate task storage (open
  item O1).
- **Backup.** Exempt: the module is configuration only. Recovery is redeploy from Terraform with the
  same image digests.
- **Quotas.** Account and Fargate vCPU quotas are listed in the AWS Batch quotas page. Not checked at plan.

## Examples

- `examples/minimal`: one queue, one on-demand compute environment, one job from a public image.
- `examples/complete`: on-demand and Spot compute, fair-share policy, a job with secrets and a job role.

## Tests

`tests/unit.tftest.hcl` uses `mock_provider` with `mock_data` for the identity, Region, partition and
key. It checks names, tags, the Fargate type, the key on the log group, the execution role, the
container properties JSON (role, secrets, read-only root), and plan-time rejections (environment, key
alias, Fargate memory pair, plain secret value, unknown compute environment, subnet ID, name length).

## Sources

- AWS Batch user guide: Fargate compute environments, job definitions (container properties for
  Fargate), scheduling policies, job queues, execution role.
- Amazon ECS task size table for the vCPU and memory pairs.
- `hashicorp/aws` v6.75.0: `aws_batch_*` resources and `aws_cloudwatch_log_group`.
- Module standard files 02, 03 (3.3, 3.4), 05, 06, 08, 12.
