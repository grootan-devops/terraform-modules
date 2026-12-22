# AWS Application Auto Scaling Module

Registers one resource as an Application Auto Scaling scalable target and manages its scaling
policies (target tracking or step scaling) and scheduled actions. One module instance manages one
target. The scaled resource (ECS service, DynamoDB table or index, Lambda alias, Aurora or Neptune
cluster, ElastiCache replication group, SageMaker variant and the other namespaces listed below) is
owned by its own module; this module receives its ID.

### Architecture & Managed Resources

![management/auto-scaling architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

The diagram follows `docs/assets/architecture-template.svg` (standard 11).

| Resource | Owned | Created when | Name |
| --- | --- | --- | --- |
| `aws_appautoscaling_target` | Yes | Always (one per instance) | No name; tagged `Name = <application>-<environment>-<name>` |
| `aws_appautoscaling_policy` | Yes | One per `policies` key | `<application>-<environment>-<name>-<key>` |
| `aws_appautoscaling_scheduled_action` | Yes | One per `scheduled_actions` key | The key |
| Scaled resource (ECS service, table, alias, cluster) | No | Caller's module | Passed as `target.resource_id` |
| CloudWatch alarms of target tracking policies | No (AWS-managed) | Application Auto Scaling creates and deletes them with the policy | Read back in `policy_alarm_arns` |
| CloudWatch alarm that invokes a step scaling policy | No (caller) | Caller creates it with the policy ARN from `policy_arns` as its alarm action | Caller's choice |
| Application Auto Scaling service-linked role | No (AWS-managed) | Used when `target.role_arn` is `null` | AWS-managed |

Not used: `aws_autoscalingplans_scaling_plan` (scaling plans are a separate API surface),
`aws_autoscaling_group` (EC2 Auto Scaling is a separate family), predictive scaling policies (see
Defaults and decisions).

Design record (standard 08 sections 8.1 to 8.7, standard 09 section 8a.0):

- **Dependency graph.** Policies and scheduled actions read `service_namespace`, `resource_id` and
  `scalable_dimension` from the target resource, so they are created after it and destroyed before
  it. The target needs the scaled resource to exist: pass the resource's ID by reference (for
  example `"service/${aws_ecs_cluster.this.name}/${aws_ecs_service.this.name}"`), not as a literal.
- **Integrations.** `target.service_namespace` and `target.scalable_dimension` are validated as a
  pair against the Application Auto Scaling API reference (V1, V2). Resource ID forms per consumer:

  | Consumer | `service_namespace` | `resource_id` | `scalable_dimension` |
  | --- | --- | --- | --- |
  | ECS service | `ecs` | `service/<cluster>/<service>` | `ecs:service:DesiredCount` |
  | DynamoDB table (provisioned mode) | `dynamodb` | `table/<table>` | `dynamodb:table:ReadCapacityUnits`, `dynamodb:table:WriteCapacityUnits` |
  | DynamoDB GSI (provisioned mode) | `dynamodb` | `table/<table>/index/<index>` | `dynamodb:index:ReadCapacityUnits`, `dynamodb:index:WriteCapacityUnits` |
  | Aurora replicas | `rds` | `cluster:<cluster-id>` | `rds:cluster:ReadReplicaCount` |
  | Lambda provisioned concurrency | `lambda` | `function:<name>:<alias or version>` (not `$LATEST`) | `lambda:function:ProvisionedConcurrency` |
  | ElastiCache replication group | `elasticache` | `replication-group/<id>` | `elasticache:replication-group:Replicas`, `elasticache:replication-group:NodeGroups` |
  | SageMaker endpoint variant | `sagemaker` | `endpoint/<name>/variant/<variant>` | `sagemaker:variant:DesiredInstanceCount` |

  Source: [RegisterScalableTarget](https://docs.aws.amazon.com/autoscaling/application/APIReference/API_RegisterScalableTarget.html)
  (`ServiceNamespace`, `ScalableDimension` and `ResourceId` parameters).
- **Identity.** No IAM role is created. With `target.role_arn = null` Application Auto Scaling uses
  its service-linked role (it creates the role if it does not exist). `role_arn` is required only
  for services without a service-linked role, such as Amazon EMR. Source:
  [RegisterScalableTarget, RoleARN](https://docs.aws.amazon.com/autoscaling/application/APIReference/API_RegisterScalableTarget.html).
- **Alarms (standard 03 section 3.1).** The module has no `alarms` object and creates no alarm.
  Application Auto Scaling "creates and manages the CloudWatch alarms that trigger scaling events"
  for target tracking policies
  ([target tracking](https://docs.aws.amazon.com/autoscaling/application/userguide/application-auto-scaling-target-tracking.html));
  their ARNs are in `policy_alarm_arns`. For step scaling, "you create and manage the CloudWatch
  alarms that invoke the scaling process"
  ([step scaling](https://docs.aws.amazon.com/autoscaling/application/userguide/application-auto-scaling-step-scaling-policies.html)):
  the caller creates that alarm with `alarm_actions = [module.<name>.policy_arns["<key>"]]` (see the
  complete example). A step policy with no alarm never scales. Alarms on the scaled resource (for
  example "running at max capacity") belong to the scaled resource's module.
- **High availability (standard 03 section 3.5).** Application Auto Scaling is a regional service
  with no AZ setting; there is no `ha` input. Availability of the scaled resource is its owner's
  concern.
- **Backup and recovery (standard 03 section 3.2).** Exempt: the target, policies and scheduled
  actions hold no data and AWS Backup does not support them. Recovery is re-applying the module.
- **Resilience and failure modes.**

  | Failure | Effect | What to do |
  | --- | --- | --- |
  | Scaled resource does not exist yet | `RegisterScalableTarget` fails at apply | Reference the resource's ID so it is created first |
  | Two stacks register the same `resource_id` and dimension | The last apply sets `min_capacity` and `max_capacity` | One module instance per target; the module cannot detect it at plan |
  | Owner module also sets the count (ECS `desired_count`, DynamoDB provisioned capacity, Lambda provisioned concurrency) | The owner's apply and scaling fight | Set the owner's count to `target.min_capacity`, or have the owner ignore drift on that attribute, per the owner module's guidance |
  | `suspended_state` left on | Scaling stops with no plan error | Review the three flags before a release |
  | Step policy with no caller alarm | The policy never runs | Create the alarm with the policy ARN as its action |
  | Destroying the module or replacing the target | The target, its policies and scheduled actions are removed together | Plan for capacity staying at its last value until re-registered |

- **Quotas.** Scalable targets per resource type, scaling policies per scalable target and
  scheduled actions per scalable target are account quotas; the module does not check them. See
  [Application Auto Scaling quotas](https://docs.aws.amazon.com/autoscaling/application/userguide/application-auto-scaling-limits.html).
  Maximum capacity is also bound by the scaled service's own quotas.
- **Region.** The calling stack's provider sets the Region. The provider's per-resource `region`
  argument is not exposed (standard 06).
- **Provider.** Designed and validated against `hashicorp/aws` 6.75.0 with Terraform 1.17.3
  (argument names and types checked with `terraform providers schema -json`).

### Security & Compliance Guardrails

- **KMS (standard 03 section 3.3): not applicable.** None of `aws_appautoscaling_target`,
  `aws_appautoscaling_policy` and `aws_appautoscaling_scheduled_action` stores data or has an
  encryption argument, so the module takes no `kms_key_arn`, runs no inline key check and has no
  `kms_key_arn` output. There are no caller key policy statements to add for this module.
- **Secrets (standard 06).** The module takes and stores no secret. No input is sensitive.
- **IAM (standard 03 section 3.4).** The module creates no role and no policy, so
  `permissions_boundary_arn` does not apply. `target.role_arn` must be an IAM role ARN when set
  (V6), and is required for `elasticmapreduce` (V6a). The module cannot check at plan that the role is in the caller's account.
- **Public exposure.** None. The module creates no network-facing resource.
- **Tags (standard 12).** The target carries `Application`, `Environment`, `Name` and `ManagedBy`
  merged over the caller's `tags`; the caller cannot override them. Policies and scheduled actions
  have no `tags` argument in the provider schema, so they carry no tags. The module's own tag count
  on the target is at most 46 (caller tags plus the four mandatory tags).
- **Security reference.** [Security in Application Auto Scaling](https://docs.aws.amazon.com/autoscaling/application/userguide/security.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| hashicorp/aws | `>= 6.75.0` |

No provider block and no `configuration_aliases`. Validated with Terraform 1.17.3 and
`hashicorp/aws` 6.75.0.

## Usage Examples

### Minimal Working Example

Four inputs: the identity and the target. The full example is in `examples/minimal`.

```hcl
module "auto_scaling" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/auto-scaling?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "worker"

  target = {
    service_namespace  = "ecs"
    resource_id        = "service/orders-dev/worker"
    scalable_dimension = "ecs:service:DesiredCount"
    min_capacity       = 1
    max_capacity       = 4
  }
}
```

### Complete Production Example

Target tracking on CPU, on ALB requests per target and on a customized SQS metric, a step policy
invoked by the caller's alarm, and two scheduled actions. The full example is in
`examples/complete`.

```hcl
module "auto_scaling" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/auto-scaling?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "worker"
  tags        = { Team = "payments" }

  target = {
    service_namespace  = "ecs"
    resource_id        = "service/orders-prod/worker"
    scalable_dimension = "ecs:service:DesiredCount"
    min_capacity       = 2
    max_capacity       = 20
  }

  policies = {
    cpu = {
      target_tracking_scaling_policy_configuration = {
        target_value       = 60
        scale_in_cooldown  = 300
        scale_out_cooldown = 60
        predefined_metric_specification = {
          predefined_metric_type = "ECSServiceAverageCPUUtilization"
        }
      }
    }
    requests = {
      target_tracking_scaling_policy_configuration = {
        target_value = 1000
        predefined_metric_specification = {
          predefined_metric_type = "ALBRequestCountPerTarget"
          resource_label         = "app/orders-prod/778d41231b141a0f/targetgroup/orders-worker/943f017f100becff"
        }
      }
    }
    burst = {
      policy_type = "StepScaling"
      step_scaling_policy_configuration = {
        adjustment_type = "ChangeInCapacity"
        cooldown        = 60
        step_adjustments = [
          { scaling_adjustment = 2, metric_interval_lower_bound = 0, metric_interval_upper_bound = 20 },
          { scaling_adjustment = 4, metric_interval_lower_bound = 20 },
        ]
      }
    }
  }

  scheduled_actions = {
    business-hours = {
      schedule     = "cron(0 7 ? * MON-FRI *)"
      timezone     = "Europe/Berlin"
      min_capacity = 4
      max_capacity = 20
    }
  }
}

# The step policy runs only when an alarm invokes it; the caller owns that alarm.
resource "aws_cloudwatch_metric_alarm" "burst" {
  alarm_name          = "orders-prod-worker-burst"
  alarm_description   = "Queue backlog above 500 for 2 minutes. Invokes the burst step scaling policy."
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  dimensions          = { QueueName = "orders-prod-jobs" }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 500
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = [module.auto_scaling.policy_arns["burst"]]
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of every rendered name and the `Application` tag. 1 to 32 lowercase letters, digits or hyphens. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Last part of the rendered name. 1 to 64 lowercase letters, digits or hyphens. | `string` | **Required** | Yes |
| `target` | The scalable target: `service_namespace`, `resource_id`, `scalable_dimension`, `min_capacity`, `max_capacity`, `role_arn` (default `null`, service-linked role), `suspended_state` (default `null`; flags default `false`). | `object({...})` | **Required** | Yes |
| `policies` | Scaling policies keyed by a stable key. `policy_type` defaults to `TargetTrackingScaling`; set exactly the matching `target_tracking_scaling_policy_configuration` or `step_scaling_policy_configuration`. | `map(object({...}))` | `{}` | No |
| `scheduled_actions` | Scheduled actions keyed by action name: `schedule`, `timezone`, `start_time`, `end_time`, `min_capacity`, `max_capacity`. | `map(object({...}))` | `{}` | No |
| `tags` | Caller tags for the target. Mandatory tags win. | `map(string)` | `{}` | No |

Policy object fields:

| Field | Type | Default | Notes |
| --- | --- | --- | --- |
| `policy_type` | `string` | `"TargetTrackingScaling"` | `TargetTrackingScaling` or `StepScaling` |
| `target_tracking_scaling_policy_configuration.target_value` | `number` | required | `> 0` |
| `...disable_scale_in` | `bool` | `false` | |
| `...scale_in_cooldown`, `...scale_out_cooldown` | `number` | `null` | seconds, `>= 0` |
| `...predefined_metric_specification` | `object({ predefined_metric_type = string, resource_label = optional(string) })` | `null` | `resource_label` only with `ALBRequestCountPerTarget` |
| `...customized_metric_specification` | `object({ metric_name, namespace, statistic, unit, dimensions = map(string), metrics = list(object({ id, expression, label, return_data, metric_stat = object({ stat, unit, metric = object({ metric_name, namespace, dimensions = map(string) }) }) })) })` | `null` | Single metric (`metric_name`, `namespace`, `statistic`) or metric math (`metrics`) |
| `step_scaling_policy_configuration.adjustment_type` | `string` | required | `ChangeInCapacity`, `ExactCapacity`, `PercentChangeInCapacity` |
| `...cooldown` | `number` | `null` | seconds, `>= 0` |
| `...metric_aggregation_type` | `string` | `null` | `Average`, `Minimum`, `Maximum` |
| `...min_adjustment_magnitude` | `number` | `null` | `>= 1`, only with `PercentChangeInCapacity` |
| `...step_adjustments` | `list(object({ scaling_adjustment = number, metric_interval_lower_bound = optional(number), metric_interval_upper_bound = optional(number) }))` | required | At least one entry |

### Plan-time validations

Each has a negative `run` in `tests/unit.tftest.hcl` (standard 08 section 8.9).

| # | Input | Rule |
| --- | --- | --- |
| - | `application`, `name` | Lowercase letters, digits, hyphens; 1 to 32 and 1 to 64 characters; no leading or trailing hyphen |
| - | `environment` | `dev`, `staging` or `prod` |
| - | `tags` | Caller tags plus the four mandatory tags at most 46 keys |
| V1 | `target.service_namespace` | One of the 15 `ServiceNamespace` values of the API reference |
| V2 | `target.scalable_dimension` | One of the `ScalableDimension` values for the given namespace (24 pairs, pinned in `variables.tf`) |
| V3 | `target.resource_id` | 1 to 1600 characters, no leading or trailing space |
| V4 | `target.min_capacity` | Whole number `>= 0` |
| V5 | `target.max_capacity` | Whole number `>= 1` and `>= min_capacity` |
| V6 | `target.role_arn` | `null` or an IAM role ARN |
| V6a | `target.role_arn` with `target.service_namespace` | Required (not `null`) for `elasticmapreduce`, which has no service-linked role |
| V7 | `policies` keys | `^[A-Za-z0-9_-]{1,200}$`; rendered policy name at most 255 characters |
| V8 | `policies.policy_type` | `StepScaling` or `TargetTrackingScaling` |
| V8a | `policies.policy_type` with `target.service_namespace` | No `StepScaling` for `cassandra`, `comprehend`, `dynamodb`, `elasticache`, `kafka`, `lambda`, `neptune`; no `TargetTrackingScaling` for `elasticmapreduce` |
| V9 | `policies` | Exactly the configuration object matching `policy_type` |
| V10 | target tracking | `target_value > 0`; cooldowns `>= 0` |
| V11 | target tracking predefined metric | `resource_label` required with `ALBRequestCountPerTarget` (format `app/<lb>/<id>/targetgroup/<tg>/<id>`, namespace `ecs` or `ec2`) and rejected otherwise |
| V11a | target tracking metric source | Exactly one of predefined and customized; customized is a single metric with a valid statistic or metric math, not both |
| V12 | step adjustments | At least one; upper bound greater than lower bound where both are set |
| V12a | step scaling | `adjustment_type`, `metric_aggregation_type` enums; `cooldown >= 0`; `min_adjustment_magnitude >= 1` and only with `PercentChangeInCapacity` |
| V13 | `scheduled_actions` keys | `^[A-Za-z0-9_-]{1,256}$` |
| V14 | `scheduled_actions.schedule` | `at(...)`, `rate(...)` or `cron(...)`, at most 1600 characters |
| V15 | `scheduled_actions.timezone` | Only with `at(` or `cron(` schedules |
| V16 | scheduled capacity | At least one of min and max; each a whole number `>= 0`; `max >= min` |
| V17 | scheduled times | RFC 3339; `start_time` before `end_time` |

Not checked at plan: that the scaled resource exists, that `role_arn` is in the caller's account,
`predefined_metric_type` values (the list grows with new services; the provider and API reject an
unknown type at apply), and account quotas.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Scalable target ID from the provider | No |
| `arn` | Scalable target ARN | No |
| `name` | `<application>-<environment>-<name>`; prefix of every policy name (the target has no name) | No |
| `target_id` | Scalable target ID; same value as `id` | No |
| `policy_arns` | Map of policy key to policy ARN; `{}` when no policies | No |
| `policy_alarm_arns` | Map of policy key to the list of alarm ARNs Application Auto Scaling created for that policy; `{}` when no policies; an empty list for step policies | No |
| `scheduled_action_arns` | Map of scheduled action name to ARN; `{}` when none | No |

Not exported: `kms_key_arn` (no encryption), `role_arn` (no role created), `endpoint` (none),
`alarm_arns` (no owned alarms; see `policy_alarm_arns`), `backup_plan_arn` (no backup plan).

## Defaults and decisions

Every default is the same in every environment (standard 02).

| Setting | Default | Reason |
| --- | --- | --- |
| `policies` | `{}` | A bare target is valid; the module adds no policy of its own |
| `scheduled_actions` | `{}` | |
| `policy_type` | `TargetTrackingScaling` | AWS-managed alarms; the simplest policy to operate |
| `target.role_arn` | `null` | Service-linked role |
| `target.suspended_state` | `null` (each flag `false`) | Scaling is never suspended by default |

Spec open questions, recommended defaults taken:

- **OQ-1 `kms_key_arn`:** not present; nothing to encrypt (see Security).
- **OQ-2 namespace and dimension pairs:** pinned in `variables.tf` from the `RegisterScalableTarget`
  API reference, including `custom-resource:ResourceType:Property`. A new AWS namespace or dimension
  needs a module release.
- **OQ-3 `resource_id`:** 1 to 1600 characters, confirmed in `RegisterScalableTarget`. The forms in
  the integration table are documentation only.
- **OQ-4 `role_arn`:** optional, default `null` (service-linked role).
- **OQ-5 predictive scaling:** not supported; `PredictiveScaling` fails V8.
- **OQ-6 alarm dependency:** the alarm module is not used. Target tracking alarms are AWS-managed;
  step scaling alarms are the caller's (see Alarms above).
- **OQ-7 scaling plans:** out of scope.
- **OQ-8 alarm output name:** `policy_alarm_arns` (map of policy key to list of ARNs).
- **OQ-9 tags on policies and scheduled actions:** the provider 6.75.0 schema has no `tags`
  argument on either; only the target is tagged.
- **OQ-10 `customized_metric_specification`:** fully typed instead of the recommended pass-through
  `any`. A `map(object({...}))` whose objects hold an `any` attribute cannot take two policies with
  differently shaped customized metrics (Terraform: "attribute types must all match for conversion
  to map"), and a pass-through would drop misspelled attributes silently. The typed object mirrors
  the provider schema; `dimensions` are a `map(string)` of name to value.

## Ownership and lifecycle

- One module instance per scalable target. A second stack that registers the same `resource_id`
  and `scalable_dimension` takes over its capacity limits.
- Renaming a `policies` key, or changing `application`, `environment` or `name`, renames and so
  recreates every policy. Renaming a `scheduled_actions` key recreates that action. Changing
  `target.service_namespace`, `resource_id` or `scalable_dimension` replaces the target and with it
  every policy and scheduled action.
- Destroying the module deregisters the target and removes its policies, scheduled actions and the
  AWS-managed target tracking alarms. The scaled resource keeps its last capacity.

## Known caveats

- `policy_alarm_arns` is empty for step policies: their alarms are the caller's.
- `start_time` and `end_time` are RFC 3339 values; `timezone` changes how the `at` and `cron`
  expression is read, not these two times.
- `timezone` takes an IANA time zone name (for example `Europe/Berlin`). The module checks only
  that it is used with an `at` or `cron` schedule (V15); an unknown zone name fails at apply.
