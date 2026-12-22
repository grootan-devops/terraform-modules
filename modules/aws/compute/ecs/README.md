# AWS ECS Module

Creates an Amazon ECS cluster on Fargate with its capacity providers, and one or more services. Each
service owns its task definition, a service with the circuit breaker on, its task and execution
roles, a default-deny security group, and a container log group. Exec session logs go to a module
log group. Everything is encrypted with the caller's customer managed KMS key.

Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0 (unit tests use `mock_provider`).

Specification: [`docs/superpowers/specs/aws/compute-ecs.md`](../../../../docs/superpowers/specs/aws/compute-ecs.md).
This version implements a subset of that spec. See **Deferred** below.

## Managed resources

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_ecs_cluster.this` | Owned | `<application>-<environment>-<name>`. Container Insights, Exec configuration, Fargate ephemeral storage encryption. |
| `aws_ecs_cluster_capacity_providers.this` | Owned | FARGATE and FARGATE_SPOT (flags), with the default strategy. |
| `aws_cloudwatch_log_group.exec` | Owned | `/ecs/<rendered>/exec`, encrypted. |
| `aws_cloudwatch_log_group.service` | Owned, `for_each` on `services` | `/ecs/<rendered>/<key>`, encrypted. |
| `aws_ecs_task_definition.this` | Owned, `for_each` | Family `<rendered>-<key>`. Fargate, awsvpc, LINUX. `skip_destroy` keeps old revisions. |
| `aws_ecs_service.this` | Owned, `for_each` | Fixed `desired_count`. Circuit breaker with rollback, force new deployment, SERVICE tags. |
| `aws_security_group.this` | Owned, `for_each` | Inline rules only. An empty list leaves no egress. |
| `aws_iam_role.execution`, `aws_iam_role_policy.execution` | Owned, `for_each` | Pulls the named ECR repositories and reads the named secrets. |
| `aws_iam_role.task`, `aws_iam_role_policy.task` | Owned, `for_each` | Exec channel only when `exec = true`, plus the caller's `role.inline_policy_json`. |
| `module.alarms` (`observability/cloudwatch/alarm`) | Owned child, off by default | CPU and memory alarm per service. |
| KMS key | Referenced | Created by the caller with `security/kms`. |
| VPC, subnets, target groups, ECR repositories, secrets | Referenced | Created elsewhere. |

## Defaults

| Setting | Default |
| --- | --- |
| `cluster.container_insights` | `enabled` |
| `logging.retention_in_days` | 14 |
| `capacity.fargate` / `fargate_spot` | `true` / `false` |
| `capacity.default_strategy` | FARGATE, weight 1, base 0 |
| `services[*].task.cpu` / `memory` | 256 / 512 |
| `services[*].task.architecture` | `X86_64` |
| `services[*].task.containers[*].readonly_root_filesystem` | `true` |
| `services[*].desired_count` | 2 |
| `services[*].platform_version` | `LATEST` |
| `services[*].exec` | `false` |
| `alarms.create` | `false` |

## Security

- **Encryption at rest.** Exec session logs and key ID, Fargate ephemeral storage (managed storage)
  and the module log groups use `kms_key_arn`. The key checks in `data.tf` are the standard five plus
  `multi_region == false` and a key Region equal to the module Region.
- **Secrets by ARN only.** `containers[*].secrets` maps names to Secrets Manager or SSM ARNs. Plain
  values in `environment` are rejected at plan time. Task definition JSON is in state, so
  `environment` values are in state too; keep them non-secret.
- **Default deny.** A service gets only the ingress and egress rules listed. Egress is empty by
  default, so the caller must allow the ports the service needs (for example 443 to AWS APIs).
- **Public exposure** is off: `assign_public_ip = false`. Load balancers are referenced target groups.
- **Exec** needs `readonly_root_filesystem = false` on every container of that service, and writes
  session logs to the exec log group. The task role gets `ssmmessages` actions, `kms:Decrypt` on the
  key, and log writes only when `exec = true`.
- **Task role trust** has `aws:SourceAccount` and `aws:SourceArn` (`arn:<partition>:ecs:<region>:<account>:*`).
- **Image pulls** are limited to the ECR repositories named by the images. `ecr:GetAuthorizationToken`
  is on `*` because the API requires it.

## Caller key policy

The module changes no key policy. The caller grants, in the key created with `security/kms`:

- **KP1** `logs.<region>.amazonaws.com`: data key actions, conditioned on the module log group ARNs
  (`/ecs/<rendered>/exec` and `/ecs/<rendered>/<key>`).
- **KP2** `fargate.amazonaws.com`: `kms:GenerateDataKeyWithoutPlaintext` and `kms:CreateGrant` for
  Fargate ephemeral storage, conditioned on `aws:ecs:clusterAccount` and `aws:ecs:clusterName` (the
  cluster name, not the ARN). Each cluster name needs its own condition. Grants count against the
  per-key quota (50,000 by default).
- **KP3** Exec users need `kms:GenerateDataKey` on the key.
- **KP4** Secret keys (`secret_kms_key_arns`) need the task execution role's `kms:Decrypt` through the
  module policy; the secret key's own policy must allow the execution role.

Module roles need no key-policy statement, because the key policy root delegates to IAM. A key
without the root statement needs the roles added after they exist (IAM retry, standard 05).

A disabled key stops new tasks and log writes. Running tasks continue.

## Inputs

| Name | Type | Default | Rule |
| --- | --- | --- | --- |
| `application`, `environment`, `name` | string | required | Pattern checks. Rendered prefix at most 200 characters. |
| `kms_key_arn` | string | required, not nullable | Standard KMS block plus single-Region and Region checks. |
| `tags` | map(string) | `{}` | At most 46. |
| `cluster` | object | `{}` | `container_insights`. |
| `logging` | object | `{}` | `retention_in_days`. |
| `capacity` | object | `{}` | `fargate`, `fargate_spot`, `default_strategy`. |
| `services` | map(object) | `{}` | Keys lowercase, 32 characters at most. Task size pair table, containers, network rules (one source per rule), load balancers, exec, secret key ARNs, inline role policy JSON. |
| `alarms` | object | `{}` | `create` (false), `sns_topic_arn`, `disabled`, `thresholds` (keys `<key>_cpu_utilization`, `<key>_memory_utilization`). |

Plan-time checks include the Fargate cpu and memory pair table, the ephemeral storage range (21 to
200 GiB), the exec and read-only root rule, the load balancer container and port match, capacity
provider flags against strategies, and alarm keys and thresholds.

## Outputs

`id`, `arn`, `name`, `kms_key_arn`, `capacity_provider_names`, `service_names`, `service_arns`,
`task_definition_arns`, `task_role_arns`, `execution_role_arns`, `security_group_ids`,
`log_group_names`, `log_group_arns` (maps keyed by service key, with `exec` for the exec group),
`alarm_arns`. None sensitive.

Changes from the spec: the spec lists singular `task_role_arn`, `execution_role_arn` and
`service_name` (open item O1). This version uses maps keyed by service key.

## Deferred (spec sections not in this version)

- **Scaling and the `scaled` service mode** (spec D5, autoscaling through `management/auto-scaling`,
  O7, O13). Every service is fixed.
- **Blue/green, linear and canary deployments**, lifecycle hooks, and the `sigint` rollback option.
  The deployment is rolling with the circuit breaker.
- **Service Connect, Cloud Map registry, VPC Lattice, managed EBS volumes** and their roles.
- **Capacity provider types** ASG and Managed Instances, and the reservation alarms. Only FARGATE and
  FARGATE_SPOT.
- **Infrastructure, instance profile and TLS roles** as inputs (O3). Not needed without the above.
- **Managed task-role policies** (`role.managed_policy_arns`). Attach them to the `task_role_arns`
  outputs from the caller.
- **Cluster-level alarms** and the per-capacity-provider alarm. Only per-service CPU and memory.
- **Sandbox tests** (`tests/sandbox`). Not written in this version.
- **Environment files, version consistency, `launch_type`, and EC2 or Windows** are not exposed.
- **Backup** is exempt (configuration only; recovery is redeploy from Terraform with pinned image
  digests). AWS Backup coverage for ECS is open (O12).
- **Daemon and express gateway services** are out of scope (O4, O5).

## Examples

- `examples/minimal`: one service behind an egress rule, Fargate on-demand.
- `examples/complete`: enhanced Container Insights, Spot capacity, ARM64 task with ephemeral storage,
  ALB ingress, exec, secret key, and CPU and memory alarms.

## Tests

`tests/unit.tftest.hcl` uses `mock_provider` with `mock_data` for the identity, Region, partition and
key. It checks the cluster and service names, defaults, the task definition, read-only root, secret
ARNs, default-deny egress, the log group names, exec with the strategy, alarms on and off, and plan
rejections (environment, key alias, cpu and memory pair, exec on read-only root, plain secret value,
rule with two sources, Spot when disabled, unknown alarm key, and load balancer port).

## Sources

- Amazon ECS developer guide: Fargate task sizes, Fargate storage encryption, ECS Exec, task and
  execution roles, capacity providers, deployment circuit breaker, Container Insights metrics.
- `hashicorp/aws` v6.75.0: `aws_ecs_*`, `aws_security_group`, `aws_cloudwatch_log_group`.
- Module standard files 02, 03 (3.1, 3.3, 3.4), 05, 06, 08, 12.
