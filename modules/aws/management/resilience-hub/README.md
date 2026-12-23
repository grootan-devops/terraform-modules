# AWS Resilience Hub Module

Checks whether your app survives a failure. You say what you expect, such as "back after 5 minutes when a data center fails", and
where the resources of the app are. Resilience Hub reads them, and an AI assessment tells you what would go wrong and how to fix it.

It can also set up **failure tests** that break something on purpose, so that you see if the app really survives.

It uses the **next generation** of Resilience Hub (`aws_resiliencehubv2_*`), which AWS released in May 2026. With only the required
inputs the module creates nothing.

**Each service costs money every month**, also without an assessment. See [prices](https://aws.amazon.com/resilience-hub/pricing/).

### Architecture & Managed Resources

```mermaid
flowchart LR
  policiesin[policies] --> policy["aws_resiliencehubv2_policy.this[label]"]
  systemsin[systems] --> system["aws_resiliencehubv2_system.this[label]"]
  system --> journey["aws_resiliencehubv2_user_journey.this[system/name]"]
  servicesin[services] --> service["aws_resiliencehubv2_service.this[label]"]
  policy -->|policy_arn| journey
  policy -->|policy_arn| service
  system --> service
  role["module.role[label]"] -->|reads your resources| service
  service --> source["aws_resiliencehubv2_input_source.this"]
  service --> function["aws_resiliencehubv2_service_function.this"]
  service --> assertion["aws_resiliencehubv2_assertion.this"]
  service -->|PolicyAchievable| alarms[module.alarms]
  testsin[failure_tests] --> template["aws_fis_experiment_template.this[label]"]
  testrole["module.failure_test_role[label]"] -->|breaks your resources| template
  stop[stop_alarm_arns] -->|stops it| template
  cron["aws_scheduler_schedule.failure_test[label]"] -->|starts it| template
  template -->|every step| logs[module.failure_test_logs]
  template --> account["aws_fis_target_account_configuration.this[label/account]"]
  lever["aws_fis_safety_lever_state.this[0]"] -->|stops all| template
  service -->|events| alert["aws_cloudwatch_event_rule.alert[label/event]"] --> topic[Your SNS topic]
  template -->|events| alert
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_resiliencehubv2_policy.this["<label>"]` | One per entry | `policies` |
| `aws_resiliencehubv2_system.this["<label>"]` | One per entry | `systems` |
| `aws_resiliencehubv2_user_journey.this["<system>/<name>"]` | One per journey | `systems[*].user_journeys` |
| `aws_resiliencehubv2_service.this["<label>"]` | One per entry | `services` |
| `aws_resiliencehubv2_input_source.this["<service>/<label>"]` | One per source | `services[*].sources` |
| `aws_resiliencehubv2_service_function.this["<service>/<name>"]` | One per function | `services[*].functions` |
| `aws_resiliencehubv2_assertion.this["<service>/<label>"]` | One per fact | `services[*].assertions` |
| `module.role["<service>"]` (`security/iam/role`) | For each service without `role_name` | `services` |
| `module.alarms`: `aws_cloudwatch_metric_alarm` | One for each part of the policy of a service | `alarms` |
| `aws_cloudwatch_event_rule.alert["<label>/<event>"]` and `aws_cloudwatch_event_target.alert["<label>/<event>"]` | One per event | `alerts` |
| `aws_fis_experiment_template.this["<label>"]` | One per entry | `failure_tests` |
| `aws_fis_target_account_configuration.this["<test>/<label>"]` | One per account | `failure_tests[*].other_account_roles` |
| `module.failure_test_role["<label>"]` (`security/iam/role`) | For each test without `role` | `failure_tests` |
| `aws_scheduler_schedule.failure_test["<label>"]` and `module.failure_schedule_role["<label>"]` (`security/iam/role`) | For each test with a schedule | `failure_tests[*].schedule` |
| `module.failure_test_logs[0]` (`observability/cloudwatch/log-group`) | With the first test, when asked | `failure_test_logs` |
| `aws_fis_safety_lever_state.this[0]` | When set | `safety_lever` |

Policies, systems and services are named `<application>-<environment>-<name>-<label>`, at most 60 characters.

#### Choosing inputs

| Word | Means | For example |
| --- | --- | --- |
| Policy | What you expect | 99.95% available, back after 5 minutes |
| System | A business application | The web shop |
| User journey | A way of a user through the system | From the product to the paid order |
| Service | A part that you assess, with its resources | The orders API |
| Function | A workflow in a service, `primary` or not | Take an order |
| Assertion | A fact that the AI cannot see | "2,000 requests a second during a sale" |

**Start small:** one policy and one service with `sources` by tag, as in the minimal example. Systems and journeys are only for
order when you have many services.

A policy needs at least one of these:

| You expect | Set |
| --- | --- |
| It is up most of the time | `availability_target`: 99.9 (about 8.8 hours down in a year), 99.95 (4.4 hours) or 99.99 (53 minutes) |
| It survives the loss of an Availability Zone | `multi_az` |
| It survives the loss of a Region | `multi_region` |
| Backups are never older than this | `minutes_between_backups` |

`rpo_minutes` is how much data you may lose, `rto_minutes` how long it may take to come back. `approach` is how you do it, from
fast and expensive to slow and cheap: `ACTIVE_ACTIVE`, `HOT_STANDBY`, `WARM_STANDBY`, `PILOT_LIGHT`, `BACKUP_AND_RESTORE`.

Each entry of `sources` has exactly one of these:

| Your resources | Set |
| --- | --- |
| Have tags, like all modules of this repository | `tags = { Application = ["orders"], Environment = ["prod"] }`. A resource needs every tag |
| Are in a Terraform state in S3 | `terraform_state_url`, and the key of the bucket in `source_kms_key_arns` |
| Are in a CloudFormation stack | `cloudformation_stack_arn` |
| Run on EKS | `eks`, and [give access in the cluster](https://docs.aws.amazon.com/resilience-hub/latest/userguide/next-gen-iam-permissions.html) |
| Are only planned | `design_file_url`, a document in S3 |

**The module does not start an assessment.** Start it in the console, or with
`aws resiliencehubv2 start-failure-mode-assessment --service-arn <ARN>`. Two each month are in the price.

#### Fields of a service

| Field | Default | Meaning |
| --- | --- | --- |
| `regions` | Required | 1 to 5 Regions where it runs |
| `description`, `policy` | `null` | |
| `systems` | `{}` | Label of a system to the names of its journeys, or `[]` |
| `sources` | `{}` | At most 20, see [Choosing inputs](#choosing-inputs) |
| `functions` | `{}` | Name to `{ primary = true, description = null }`, at most 20 |
| `assertions` | `{}` | Label to a sentence, at most 20 |
| `dependency_discovery` | `false` | Finds what the service calls, from its DNS queries. **Costs extra** |
| `role_name` | `null` | Name of your own role. `null` creates one |
| `managed_policy_arns` | `[]` | More policies for the role of the module |
| `permissions_boundary_arn` | `null` | Policy that limits the role of the module |
| `source_kms_key_arns` | `[]` | Keys of the buckets in `sources` |
| `other_account_roles` | `{}` | Label to `{ role_arn, external_id }`, at most 5 |

#### Failure tests

An assessment only reads. **A failure test breaks something on purpose** and shows if the app really survives. It uses AWS Fault
Injection Service (FIS). `terraform apply` only prepares the test: **nothing breaks until a person starts it**, or until the `schedule` that you set.

| You want to know | `ready_made.type` | What happens to the resources with your `tags` |
| --- | --- | --- |
| Do we survive when a zone fails? | `ZONE_OUTAGE` with `zone` | Servers in the zone stop, and no new ones start there. Its network is cut for 2 minutes, Aurora and ElastiCache fail over. Then one disk hangs |
| Does each Region work alone? | `REGION_DISCONNECT` with `region` | The network to the other Region is cut, and S3 and DynamoDB stop copying |
| What if a service that we call is down? | `DEPENDENCY_OUTAGE` with `dependencies` | ECS tasks and EC2 servers cannot reach these addresses |
| Something else | `actions` instead, or in addition | See [Actions](#actions) |

- **Can we move to the other Region?** Run `REGION_DISCONNECT` in the Region that must go on alone. FIS cannot switch off a Region.
- What the app does not have is skipped. With only `actions`, a missing target makes the test fail; `skip_missing_targets` changes that.
- An own action with the name of a ready-made one replaces it: `stop-instances`, `refuse-new-instances`, `cut-network`,
  `failover-database`, `cut-cache-power`, `freeze-disk`, `cut-transit-gateway`, `cut-subnets`, `cut-endpoints`,
  `pause-bucket-replication`, `pause-table-replication`, `block-from-tasks`, `block-from-instances`.
- `ZONE_OUTAGE` does not touch tasks on Fargate and databases that are no cluster. Add `aws:ecs:stop-task` or `aws:rds:reboot-db-instances`
  with `forceFailover = "true"`.

**Start a test**, best in staging first:

1. See what it would hit, without breaking anything:
   `aws fis start-experiment --experiment-template-id <ID> --experiment-options actionsMode=skip-all`
2. Start it: `aws fis start-experiment --experiment-template-id <ID>`
3. Stop it at any time: `aws fis stop-experiment --id <EXPERIMENT ID>`

The IDs are in the output `failure_test_ids`.

**On a schedule:** `schedule = { expression = "cron(0 10 ? * TUE#1 *)", timezone = "Europe/Berlin" }` starts the test on the first Tuesday of the
month at 10:00. It is off by default. Choose an hour when people are at work, run the test by hand first, and add `alerts` with the event
`test`. If AWS cannot start it on time, it is skipped and never started later.

#### Fields of a failure test

| Field | Default | Meaning |
| --- | --- | --- |
| `description` | Required | What happens |
| `ready_made` | `null` | `{ type, tags, minutes = 30, zone = null, region = null, dependencies = [] }` |
| `actions` | `{}` | Your own failures by name, see below. At most 20 in a test, with the ready-made ones |
| `stop_alarm_arns` | Required | 1 to 5 alarms. **When one goes off, the test stops** |
| `run_without_stop_alarm` | `false` | `true` instead of an alarm, only if nothing can break |
| `schedule` | `null` | `{ expression, timezone = "UTC", enabled = true, role = null, managed_policy_arns = [] }`: starts the test without a person. Needs `stop_alarm_arns`. `role = { arn }` is your own role that starts it; the policies are for the one that the module creates |
| `skip_missing_targets` | `null` | `null` means `true` with `ready_made`, else `false` |
| `lambda_config_arn` | `null` | Folder in S3 for Lambda actions, the value of `AWS_FIS_CONFIGURATION_LOCATION` |
| `other_account_roles` | `{}` | Label to `{ role_arn, description = null }`, at most 40 accounts |
| `report` | `null` | PDF in S3: `{ bucket_name, prefix, kms_key_arn = null, dashboard_arn = null, minutes_before = 20, minutes_after = 20 }`. **Costs extra** |
| `role` | `null` | Your own role: `{ arn }`. `null` creates one |
| `managed_policy_arns`, `permissions_boundary_arn` | `[]`, `null` | More rights for the role of the module, or a limit |

#### Fields of an action

| Field | Default | Meaning |
| --- | --- | --- |
| `id` | Required | What to break, from [Actions](#actions) |
| `tags` | `{}` | Hits resources that have all of them |
| `resource_arns` | `[]` | Or exactly these, at most 5 |
| `filters` | `{}` | Only with `tags`: path to values, such as `{ "State.Name" = ["running"] }` |
| `target_parameters` | `{}` | More about the target. Tasks: `cluster` and `service`. Pods: `clusterIdentifier`, `namespace`, `selectorType`, `selectorValue`. Cache: `availabilityZoneIdentifier` |
| `choose` | `"COUNT(1)"` | How many of them: `COUNT(n)`, `PERCENT(n)` or `ALL`. **One by default** |
| `parameters` | `{}` | How to break it. Times are `PT10M` or `PT1H` |
| `start_after` | `[]` | Names of actions that must end first. Without it all start together |
| `description` | `null` | |

#### Actions

| Area | `id` | Needed `parameters` | Hit by |
| --- | --- | --- | --- |
| Servers (EC2) | `aws:ec2:api-insufficient-instance-capacity-error` | `duration`, `availabilityZoneIdentifiers`, `percentage` | ARNs |
|  | `aws:ec2:asg-insufficient-instance-capacity-error` | `duration`, `availabilityZoneIdentifiers` | ARNs or tags |
|  | `aws:ec2:reboot-instances` | - | ARNs or tags |
|  | `aws:ec2:send-spot-instance-interruptions` | `durationBeforeInterruption` | ARNs or tags |
|  | `aws:ec2:stop-instances` | - | ARNs or tags |
|  | `aws:ec2:terminate-instances` | - | ARNs or tags |
| Disks (EBS) | `aws:ebs:pause-volume-io` | `duration` | ARNs or tags |
|  | `aws:ebs:volume-io-latency` | `duration` | ARNs or tags |
| Containers (ECS) | `aws:ecs:drain-container-instances` | `drainagePercentage`, `duration` | ARNs or tags |
|  | `aws:ecs:stop-task` | - | ARNs, tags or `cluster` |
|  | `aws:ecs:task-cpu-stress` | `duration` | ARNs, tags or `cluster` |
|  | `aws:ecs:task-io-stress` | `duration` | ARNs, tags or `cluster` |
|  | `aws:ecs:task-kill-process` | `processName` | ARNs, tags or `cluster` |
|  | `aws:ecs:task-network-blackhole-port` | `duration`, `port`, `trafficType` | ARNs, tags or `cluster` |
|  | `aws:ecs:task-network-latency` | `duration` | ARNs, tags or `cluster` |
|  | `aws:ecs:task-network-packet-loss` | `duration` | ARNs, tags or `cluster` |
| Kubernetes (EKS) | `aws:eks:inject-kubernetes-custom-resource` | `kubernetesApiVersion`, `kubernetesKind`, `kubernetesNamespace`, `kubernetesSpec`, `maxDuration` | ARNs |
|  | `aws:eks:pod-cpu-stress` | `duration`, `kubernetesServiceAccount` | Pods |
|  | `aws:eks:pod-delete` | `kubernetesServiceAccount` | Pods |
|  | `aws:eks:pod-io-stress` | `duration`, `kubernetesServiceAccount` | Pods |
|  | `aws:eks:pod-memory-stress` | `duration`, `kubernetesServiceAccount` | Pods |
|  | `aws:eks:pod-network-blackhole-port` | `duration`, `protocol`, `trafficType`, `port`, `kubernetesServiceAccount` | Pods |
|  | `aws:eks:pod-network-latency` | `duration`, `kubernetesServiceAccount` | Pods |
|  | `aws:eks:pod-network-packet-loss` | `duration`, `kubernetesServiceAccount` | Pods |
|  | `aws:eks:terminate-nodegroup-instances` | `instanceTerminationPercentage` | ARNs or tags |
| Databases (RDS, Aurora, DocumentDB) | `aws:rds:failover-db-cluster` | - | ARNs or tags |
|  | `aws:rds:reboot-db-instances` | - | ARNs or tags |
| Cache (ElastiCache with nodes) | `aws:elasticache:replicationgroup-interrupt-az-power` | `duration` | ARNs or tags |
| Copies in other Regions | `aws:dynamodb:global-table-pause-replication` | `duration` | ARNs or tags |
|  | `aws:memorydb:multi-region-cluster-pause-replication` | `duration` | ARNs or tags |
|  | `aws:s3:bucket-pause-replication` | `duration`, `region` | Tags |
| Functions (Lambda) | `aws:lambda:invocation-add-delay` | `duration` | ARNs or tags |
|  | `aws:lambda:invocation-error` | `duration`, `preventExecution` | ARNs or tags |
|  | `aws:lambda:invocation-http-integration-response` | `contentTypeHeader`, `duration`, `preventExecution`, `statusCode` | ARNs or tags |
| Streams (Kinesis) | `aws:kinesis:stream-expired-iterator-exception` | `duration`, `percentage` | ARNs or tags |
|  | `aws:kinesis:stream-provisioned-throughput-exception` | `duration`, `percentage` | ARNs or tags |
| Network | `aws:network:disrupt-connectivity` | `duration`, `scope` | ARNs or tags |
|  | `aws:network:disrupt-vpc-endpoint` | `duration` | ARNs or tags |
|  | `aws:network:route-table-disrupt-cross-region-connectivity` | `duration`, `region` | ARNs or tags |
|  | `aws:network:transit-gateway-disrupt-cross-region-connectivity` | `duration`, `region` | ARNs or tags |
| Errors of AWS APIs (EC2 and Kinesis) | `aws:fis:inject-api-internal-error` | `duration`, `service`, `percentage`, `operations` | ARNs |
|  | `aws:fis:inject-api-throttle-error` | `duration`, `service`, `percentage`, `operations` | ARNs |
|  | `aws:fis:inject-api-unavailable-error` | `duration`, `service`, `percentage`, `operations` | ARNs |
| Help during a test | `aws:arc:start-zonal-autoshift` | `duration`, `availabilityZoneIdentifier`, `managedResourceTypes` | ARNs or tags |
|  | `aws:cloudwatch:assert-alarm-state` | `alarmArns`, `alarmStates` | - |
|  | `aws:fis:wait` | `duration` | - |
|  | `aws:ssm:send-command` | `documentArn`, `duration` | ARNs or tags |
|  | `aws:ssm:start-automation-execution` | `documentArn`, `maxDuration` | - |

More parameters of each action are in the [AWS list](https://docs.aws.amazon.com/fis/latest/userguide/fis-actions-reference.html). A
parameter that does not exist fails at plan.

Some need preparation:

| Action | Before the first test |
| --- | --- |
| `aws:ecs:task-*` | An SSM agent next to the app, and `enableFaultInjection` and `pidMode` in the task definition: [ECS](https://docs.aws.amazon.com/fis/latest/userguide/ecs-task-actions.html) |
| `aws:eks:pod-*` | A service account in the cluster, and access for the role in `failure_test_role_arns`: [EKS](https://docs.aws.amazon.com/fis/latest/userguide/eks-pod-actions.html) |
| `aws:lambda:*` | The FIS layer and two environment variables: [Lambda](https://docs.aws.amazon.com/fis/latest/userguide/use-lambda-actions.html) |
| `aws:ssm:send-command` | The SSM agent on the servers. AWS has [ready documents](https://docs.aws.amazon.com/fis/latest/userguide/actions-ssm-agent.html) for CPU, memory, disk and network |
| `aws:ssm:start-automation-execution` | If the document takes a role, the right `iam:PassRole` for it, with `managed_policy_arns` |

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | To read resources there: `other_account_roles`, and a role in that account, as in the [complete example](#complete-production-example). To use a policy or system from there: `share_with_organization` and `share_with_other_accounts`. To break something there: `failure_tests[*].other_account_roles`, and a role there with the output `failure_test_statements` |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. One service can already cover 5 Regions with `regions`. A failure test breaks only things in its own Region |
| Copy it to other Regions | Not supported by AWS |

#### Argument coverage

Every argument of the eleven resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_resiliencehubv2_policy` | `availability_slo`, `data_recovery`, `multi_az`, `multi_region` | `availability_target`, `minutes_between_backups`, `multi_az`, `multi_region` in `policies` |
| | `sharing_enabled` | `policies[*].share_with_organization` |
| `aws_resiliencehubv2_system` | `sharing_enabled` | `systems[*].share_with_other_accounts` |
| `aws_resiliencehubv2_user_journey` | `name`, `policy_arn` | Key and `policy` in `systems[*].user_journeys` |
| `aws_resiliencehubv2_service` | `regions`, `policy_arn`, `dependency_discovery` | `regions`, `policy`, `dependency_discovery` in `services` |
| | `associated_system` | `services[*].systems` |
| | `permission_model` | `services[*].role_name` and `.other_account_roles` |
| `aws_resiliencehubv2_input_source` | `resource_configuration` | `services[*].sources` |
| `aws_resiliencehubv2_service_function` | `name`, `criticality` | Key and `primary` in `services[*].functions` |
| `aws_resiliencehubv2_assertion` | `text` | `services[*].assertions` |
| `aws_fis_experiment_template` | `action`, `target` | `ready_made` and `actions` in `failure_tests` |
| | `stop_condition`, `role_arn` | `stop_alarm_arns`, `run_without_stop_alarm`, `role` |
| | `experiment_options` | `skip_missing_targets` and `other_account_roles` |
| | `experiment_report_configuration` | `failure_tests[*].report` |
| | `log_configuration` | `failure_test_logs`. Logs in S3 are not covered: CloudWatch Logs has them |
| | `tags` | Built from the name, the label and `tags` |
| `aws_fis_target_account_configuration` | `account_id`, `role_arn`, `experiment_template_id` | `failure_tests[*].other_account_roles` |
| `aws_fis_safety_lever_state` | `state` | `safety_lever` |
| `aws_scheduler_schedule` | `schedule_expression`, `schedule_expression_timezone`, `state` | `failure_tests[*].schedule` |
| | `kms_key_arn` | `encryption` and `kms_key_arn` |
| | `target`, `flexible_time_window`, `group_name` | Set by the module. No retry, so that a test never starts late |
| | `start_date`, `end_date`, `action_after_completion`, `name_prefix` | Not an input: not needed |
| Policy, system, service | `name`, `tags` | Built from the name, the label and `tags` |
| | `kms_key_id` | `encryption` and `kms_key_arn` |
| All with it | `description` | Same name |
| All | `region` | Not an input: the Region of the provider |

#### What this module cannot set

The Terraform provider has no resource or argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it |
| --- | --- |
| Starting an assessment | Console, or `aws resiliencehubv2 start-failure-mode-assessment --service-arn <ARN>`, for example in the pipeline after a release. AWS documents no schedule for it |
| Tests **of Resilience Hub**, their templates and the score. `failure_tests` break the same things, but do not count for the score | Console or AWS CLI. They cost extra. Add the ARN of `AWSResilienceHubResilienceTestingPolicy` to `managed_policy_arns`. Each test also needs [its own role for AWS FIS](https://docs.aws.amazon.com/resilience-hub/latest/userguide/next-gen-resilience-testing-iam.html), and at least one alarm that decides if it passed. Start it with `aws resiliencehubv2 start-test-run` |
| Reports to an S3 bucket | Console, in the service |
| DevOps Agent | Console, in the service |
| Failures of Direct Connect (`aws:directconnect:virtual-interface-disconnect`) | FIS console: the provider does not know this kind of target |
| Failures of Aurora DSQL (`aws:dsql:cluster-connection-failure`) | FIS console: it is not confirmed that the provider can do it |
| Integration with the organization | Console of the management account, "AWS Organizations settings" |

#### What Terraform does not show

- Results of assessments, the score, and dependencies that were found.
- Assertions that the AI added by itself. They count for the limit of 20.
- Failure tests that ran, and their results. FIS keeps them for 120 days, the log group as long as you set.

### Security & Compliance Guardrails

- **Encrypted with your key by default.** `encryption = "aws_key"` uses keys of AWS. AWS always encrypts, so there is no `off`.
- **The key is checked first:** enabled, yours, symmetric, and in the same account and Region.
- **Each service has its own role.** It has the read policy of AWS, and may read only the files in `sources`, with only the keys in
  `source_kms_key_arns`.
- **A Terraform state can hold secrets.** Prefer `tags`. Use `terraform_state_url` only when your resources have no tags.
- Do not write secrets in `assertions` or descriptions: an AI reads them.
- `external_id` stops others from using the role in the second account. Use a different one for each service.

- **A failure test cannot start without a stop alarm**, unless you say so with `run_without_stop_alarm`.
- **Each failure test has its own role, with only the rights for its actions.** With `resource_arns` it may break only these. With `tags` it
  may break only resources that have them, where AWS supports it. **Not limited:** network actions, S3, node groups, container instances
  and tasks chosen by `cluster` or hit through SSM. AWS needs `*` for reading, for finding tags and for `logs:PutResourcePolicy`.
- **Whoever may change tags may choose what breaks.** The same tags are on all resources of an app, so read the preview first.
- Only FIS can use the role, and only for tests of this account and Region. A schedule has its own role, which can start only its own test.
- **A schedule breaks things without a person.** It needs a stop alarm; `run_without_stop_alarm` is refused.
- `safety_lever` counts for the **whole account and Region**, also for other teams. Taking it out of the code changes nothing in AWS.

#### Key policy

A key of `security/kms` needs no extra statement: its policy lets IAM of the account decide. Whoever runs Terraform or starts an
assessment needs `kms:DescribeKey`, `kms:GenerateDataKey`, `kms:Encrypt`, `kms:Decrypt` and `kms:CreateGrant` on the key.

The log group of the failure tests, when you turn it on, needs a statement for `logs.<region>.amazonaws.com`, as in the
[complete example](#complete-production-example). Without it the apply fails.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | On by default with your key, also for the logs when you turn them on. FIS itself has no KMS setting. Test templates always use a key of AWS. |
| Deletion protection | AWS has no such switch. |
| Backup | Failure tests: the code is enough. Assessments: not supported by AWS Backup. The code creates the settings again, but **old assessments are lost**. |
| High availability | Managed by AWS in the Region. |
| Logging | Every step of a failure test with `failure_test_logs = { create = true }`, off by default, for 3 days and with your key. CloudTrail records the calls. |
| Alarms | Off by default: `alarms = { create = true }`. See [Alarms](#alarms). For events there are `alerts`, also off by default. |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | One role for each service and failure test. Add rights with `managed_policy_arns`, limit it with `permissions_boundary_arn`. |
| Public access | Not public. Policies and systems are shared only when you ask for it. |
| Secrets | None. Do not write any into `assertions`. |
| Cost | Each service costs money every month. Logs of failure tests are off by default and keep 3 days. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources was deprecated in the provider, the module used none of their deprecated arguments, and Resilience Hub and FIS were
on none of the AWS maintenance, sunset or shutdown lists.

| Part | You pay for |
| --- | --- |
| `services` | **Each service, every month.** Two assessments and 150 resources are included |
| `dependency_discovery` | Each service that has it, every month |
| `failure_tests` | Nothing until you start one. Then each minute of each action, [more for other accounts and for reports](https://aws.amazon.com/fis/pricing/) |
| `kms`, `alarms` | The key and each alarm |

Policies and systems have no price of their own.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "us-east-1"
}

module "resilience" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resilience-hub?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "app"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"

  policies = {
    tier1 = { availability_target = 99.9 }
  }

  services = {
    api = {
      regions = ["us-east-1"]
      policy  = "tier1"
      sources = { app = { tags = { Application = ["orders"], Environment = ["prod"] } } }
    }
  }
}
```

### Complete Production Example

A shop with two services. `api` has every kind of source, and resources in a second account. `reports` uses a role of your own. Six failure
tests: the three ready-made ones, a chain of own failures with a report, one in the second account, and one with a role of your own. All
names and IDs are placeholders. The buckets, the stack, the cluster and the roles and policies
with a written ARN or name must exist.

```hcl
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "data"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "resilience"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/vendedlogs/fis/orders-prod-app/failure-tests"] },
      ]
    }
  }

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:orders-prod-resilience-alerts" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "resilience-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "stop_alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/alarm?ref=<version>"

  application   = "orders"
  environment   = "prod"
  name          = "failure-tests"
  sns_topic_arn = module.alerts.arn

  alarms = {
    errors = {
      description         = "Customers see errors. A running failure test stops by itself."
      namespace           = "AWS/ApplicationELB"
      metric_name         = "HTTPCode_Target_5XX_Count"
      dimensions          = { LoadBalancer = "app/orders-prod-api/0a1b2c3d4e5f6a7b" }
      statistic           = "Sum"
      period              = 60
      evaluation_periods  = 3
      comparison_operator = "GreaterThanThreshold"
      threshold           = 100
      treat_missing_data  = "notBreaching"
    }
  }
}

module "reports" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "failure-test-reports"
  kms_key_arn = module.kms.arn

  logging = {
    create = true
    s3     = { target_bucket = "orders-prod-access-logs-0a1b2c3d" }
  }

  lifecycle_configuration = {
    rules = {
      delete-old-reports = {
        expiration = { days = 365 }
      }
    }
  }
}

module "resilience" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resilience-hub?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "app"
  tags        = { Team = "sre" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  policies = {
    tier1 = {
      description             = "Customers notice at once when it is down"
      availability_target     = 99.95
      minutes_between_backups = 60
      multi_az                = { approach = "ACTIVE_ACTIVE", rpo_minutes = 0, rto_minutes = 5 }
      multi_region            = { approach = "WARM_STANDBY", rpo_minutes = 15, rto_minutes = 60 }
      share_with_organization = false
    }

    tier3 = {
      minutes_between_backups = 1440
      multi_az                = { approach = "BACKUP_AND_RESTORE", rpo_minutes = 1440, rto_minutes = 480 }
    }
  }

  systems = {
    shop = {
      description               = "The web shop"
      share_with_other_accounts = true

      user_journeys = {
        path-to-purchase = { description = "From the product to the paid order", policy = "tier1" }
        order-history    = { policy = "tier3" }
      }
    }
  }

  services = {
    api = {
      description          = "Takes orders and payments"
      regions              = ["us-east-1", "us-west-2"]
      policy               = "tier1"
      systems              = { shop = ["path-to-purchase", "order-history"] }
      dependency_discovery = true
      source_kms_key_arns  = ["arn:aws:kms:us-east-1:111122223333:key/9f8e7d6c-5b4a-4c3d-8e2f-1a0b9c8d7e6f"]

      sources = {
        by-tag    = { tags = { Application = ["orders"], Environment = ["prod"] } }
        terraform = { terraform_state_url = "s3://platform-prod-terraform-state/orders/prod.tfstate" }
        design    = { design_file_url = "s3://orders-prod-docs/architecture.md" }
        stack     = { cloudformation_stack_arn = "arn:aws:cloudformation:us-east-1:111122223333:stack/orders-prod/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d" }

        cluster = {
          eks = {
            cluster_arn       = "arn:aws:eks:us-east-1:111122223333:cluster/orders-prod"
            namespaces        = ["orders"]
            match_labels      = { app = "api" }
            match_expressions = [{ key = "track", operator = "NOT_IN", values = ["canary"] }]
          }
        }
      }

      functions = {
        take-order = { description = "Stores the order and starts the payment" }
        send-mail  = { primary = false }
      }

      assertions = {
        traffic = "Normal traffic is 200 requests a second, and 2,000 during a sale."
        data    = "Losing a paid order is not acceptable."
      }

      managed_policy_arns      = ["arn:aws:iam::111122223333:policy/orders-prod-resilience-extra"]
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/orders-prod-boundary"

      other_account_roles = {
        data = {
          role_arn    = "arn:aws:iam::444455556666:role/data-prod-resilience-hub"
          external_id = "orders-prod-app-api-444455556666"
        }
      }
    }

    reports = {
      regions   = ["us-east-1"]
      policy    = "tier3"
      role_name = "orders-prod-resilience"
      sources   = { by-tag = { tags = { Application = ["reports"] } } }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["reports_multi_az"]
  }

  alerts = {
    team = {
      sns_topic_arn = module.alerts.arn
      events        = ["assessment", "dependency", "test"]
      enabled       = true
    }
  }

  failure_tests = {
    zone-outage = {
      description     = "One Availability Zone loses its power for 30 minutes"
      stop_alarm_arns = [module.stop_alarms.alarm_arns["errors"]]
      ready_made      = { type = "ZONE_OUTAGE", zone = "us-east-1a", minutes = 30, tags = { Application = "orders", Environment = "prod" } }
    }

    region-disconnect = {
      description     = "us-west-2 cannot be reached for an hour"
      stop_alarm_arns = [module.stop_alarms.alarm_arns["errors"]]
      ready_made      = { type = "REGION_DISCONNECT", region = "us-west-2", minutes = 60, tags = { Application = "orders", Environment = "prod" } }
    }

    payments-down = {
      description     = "The payment provider does not answer for 10 minutes"
      stop_alarm_arns = [module.stop_alarms.alarm_arns["errors"]]
      ready_made      = { type = "DEPENDENCY_OUTAGE", dependencies = ["api.payments.example.com"], minutes = 10, tags = { Application = "orders", Environment = "prod" } }
      schedule        = { expression = "cron(0 10 ? * TUE#1 *)", timezone = "Europe/Berlin", enabled = true }
    }

    busy-day = {
      description              = "Half of the tasks stop, then the database fails over while the pods are slow"
      stop_alarm_arns          = [module.stop_alarms.alarm_arns["errors"]]
      run_without_stop_alarm   = false
      skip_missing_targets     = false
      lambda_config_arn        = "arn:aws:s3:::orders-prod-fault-config/faults/"
      managed_policy_arns      = ["arn:aws:iam::111122223333:policy/orders-prod-test-extra"]
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/orders-prod-boundary"

      actions = {
        stop-tasks = {
          id                = "aws:ecs:stop-task"
          description       = "Half of the tasks of the API stop"
          target_parameters = { cluster = "orders-prod", service = "api" }
          choose            = "PERCENT(50)"
        }

        recover = {
          id          = "aws:fis:wait"
          parameters  = { duration = "PT5M" }
          start_after = ["stop-tasks"]
        }

        failover-database = {
          id            = "aws:rds:failover-db-cluster"
          resource_arns = ["arn:aws:rds:us-east-1:111122223333:cluster:orders-prod"]
          start_after   = ["recover"]
        }

        slow-pods = {
          id                = "aws:eks:pod-network-latency"
          choose            = "ALL"
          target_parameters = { clusterIdentifier = "orders-prod", namespace = "orders", selectorType = "labelSelector", selectorValue = "app=api" }
          parameters        = { duration = "PT10M", delayMilliseconds = "500", kubernetesServiceAccount = "failure-tests" }
          start_after       = ["recover"]
        }

        fail-functions = {
          id          = "aws:lambda:invocation-error"
          tags        = { Application = "orders", Environment = "prod" }
          parameters  = { duration = "PT10M", invocationPercentage = "20", preventExecution = "true" }
          start_after = ["recover"]
        }
      }

      report = {
        bucket_name    = module.reports.name
        prefix         = "failure-tests"
        kms_key_arn    = module.kms.arn
        dashboard_arn  = "arn:aws:cloudwatch::111122223333:dashboard/orders-prod"
        minutes_before = 10
        minutes_after  = 30
      }
    }

    data-servers = {
      description     = "One server of the data account restarts"
      stop_alarm_arns = [module.stop_alarms.alarm_arns["errors"]]

      actions = {
        restart = {
          id      = "aws:ec2:reboot-instances"
          tags    = { Application = "data", Environment = "prod" }
          filters = { "State.Name" = ["running"] }
        }
      }

      other_account_roles = {
        data = { role_arn = "arn:aws:iam::444455556666:role/data-prod-failure-tests", description = "Data account" }
      }
    }

    own-role = {
      description     = "A script of your own, with your own role"
      stop_alarm_arns = [module.stop_alarms.alarm_arns["errors"]]
      role            = { arn = "arn:aws:iam::111122223333:role/orders-prod-failure-tests" }

      actions = {
        script = {
          id         = "aws:ssm:start-automation-execution"
          parameters = { documentArn = "arn:aws:ssm:us-east-1:111122223333:document/orders-prod-restore-backup", maxDuration = "PT1H" }
        }
      }
    }
  }

  failure_test_logs = { create = true, retention_in_days = 30 }
  safety_lever      = { stop_all = false, reason = "Failure tests are allowed" }
}

module "data_account_role" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"
  providers = { aws = aws.data }

  application         = "data"
  environment         = "prod"
  name                = "resilience-hub"
  trusted_services    = ["resiliencehub.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/AWSResilienceHubV2AssessmentExecutionPolicy"]

  trusted_principals = {
    orders = {
      arns        = [module.resilience.role_arns["api"]]
      external_id = "orders-prod-app-api-444455556666"
    }
  }
}

module "data_failure_role" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"
  providers = { aws = aws.data }

  application = "data"
  environment = "prod"
  name        = "failure-tests"

  trusted_principals = {
    orders = { arns = [module.resilience.failure_test_role_arns["data-servers"]] }
  }

  inline_policies = {
    faults = { statements = module.resilience.failure_test_statements["data-servers"] }
  }
}

output "failure_test_ids" {
  description = "Failure tests, to start them."
  value       = module.resilience.failure_test_ids
}

output "service_arns" {
  description = "Services, to start an assessment."
  value       = module.resilience.service_arns
}

output "alarm_arns" {
  description = "ARN of each alarm."
  value       = module.resilience.alarm_arns
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits, `_` and `-`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. Needed with `customer_key` as soon as something is created. | `string` | `null` | No |
| `policies` | Label to `{ description = null, availability_target = null, minutes_between_backups = null, multi_az = null, multi_region = null, share_with_organization = false }`. The last two objects are `{ approach, rpo_minutes = null, rto_minutes = null }`. | `map(object({...}))` | `{}` | No |
| `systems` | Label to `{ description = null, share_with_other_accounts = false, user_journeys = {} }`. A journey is `{ description = null, policy = null }`, by name. | `map(object({...}))` | `{}` | No |
| `services` | Label to a service, see [Fields of a service](#fields-of-a-service). **Each one costs money.** | `map(object({...}))` | `{}` | No |
| `failure_tests` | Label to a test, see [Fields of a failure test](#fields-of-a-failure-test). **Breaks things when a person or its `schedule` starts it.** | `map(object({...}))` | `{}` | No |
| `failure_test_logs` | `{ create = false, retention_in_days = 3 }`. With `create = true`, created with the first test. | `object({...})` | `{}` | No |
| `safety_lever` | `{ stop_all, reason }`. `true` stops all tests of the account and Region. `null` does not touch it. | `object({...})` | `null` | No |
| `alerts` | Label to `{ sns_topic_arn, events = ["assessment", "test"], enabled = true }`. See [Alerts](#alerts). | `map(object({...}))` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [] }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |

`policy` is always a label of `policies`, or the ARN of a policy from elsewhere.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `policy_arns` | Label to ARN. Used by `policy` in another call. | No |
| `system_arns` | Label to ARN. | No |
| `service_arns` | Label to ARN. Needed to start an assessment. | No |
| `role_arns` | Label of a service to the ARN of its role. A role in another account must trust it. | No |
| `failure_test_ids` | Label to the ID of the test. Needed to start it. | No |
| `failure_test_role_arns` | Label to the ARN of the role of the test. For a role in another account, or access in EKS. | No |
| `failure_test_statements` | Label to the IAM statements for the role in another account. | No |
| `failure_test_log_group_name` | Log group of the tests, or null. | No |
| `alarm_arns` | Alarm key to ARN. Empty when alarms are off. | No |
| `alert_rule_arns` | Label and event to the ARN of the rule. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `kms_key_arn`, `encryption`, a part of the name, a label | **Replaces policies, systems and services. Their assessments are lost** |
| Anything in an entry of `sources` | Replaces that source. The next assessment finds the resources again |
| Name of a journey or function | Creates a new one |
| `tags`, or the label of a failure test | Replaces the failure test: it gets a new ID. The results of old runs stay |
| `safety_lever` set to `null` | Nothing. The lever stays as it is |
| Everything else | In place |
| `share_with_organization = false` | Takes the policy away from services in other accounts at once |

### Alarms

| You want | Set in `alarms` |
| --- | --- |
| All alarms | `create = true` |
| No alarms | Nothing, or `create = false` |
| All but one | `disabled = ["reports_multi_az"]` |
| A message | `sns_topic_arn`. The topic **and its KMS key** must allow `cloudwatch.amazonaws.com`, as in the [complete example](#complete-production-example) |

| Key | Goes off when the last assessment says that the service cannot reach |
| --- | --- |
| `<service>_availability` | `availability_target` |
| `<service>_multi_az` | The times in `multi_az` |
| `<service>_multi_region` | The times in `multi_region` |

- There is no limit to set: the answer is yes or no.
- An alarm exists only for the parts that the policy has. For a policy given as an ARN all three exist.
- **AWS sends the metric only when an assessment ends**, so without assessments nothing goes off.
- With `role_name` your role needs `cloudwatch:PutMetricData`, or there is no metric.

### Alerts

An alarm watches a number. An alert tells you that something happened. Each entry of `alerts` sends the events that you choose to an SNS
topic; without an entry there are none.

| Event | You get a message when |
| --- | --- |
| `assessment` | An assessment could not finish |
| `dependency` | A service calls something new. Needs `dependency_discovery` |
| `test` | A failure test failed, or an alarm or a person stopped it |

- `enabled = false` pauses an alert.
- The topic must be in the same Region, and not FIFO. Its policy **and its KMS key** must allow `events.amazonaws.com`, as in the
  [complete example](#complete-production-example). In the key use only `aws:sns:topicArn` as the condition.
- AWS sends these events as well as it can, but does not promise each one.
- Only services and failure tests of this module are watched.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| An error about the invoker role in the first apply | The new role is not known everywhere yet | Apply again |
| The assessment finds no resources | A tag is written differently, or the resources are in a Region that is not in `regions` | Look at the resources of the service in the console |
| The assessment cannot read the Terraform state | The key of the bucket is missing | Add it to `source_kms_key_arns` |
| Access denied for resources in the other account | The role there does not trust `role_arns`, or has another `external_id` | Compare it with the complete example |
| Nothing from EKS | The role has no rights in the cluster | [Give access in the cluster](https://docs.aws.amazon.com/resilience-hub/latest/userguide/next-gen-iam-permissions.html) |
| Dependency discovery finds nothing | The VPC does not use the DNS of Route 53, or it is too early | Wait a day, and check the DNS of the VPC |

| "Target resolution returned empty set" | No resource has all the tags, or it is in another zone | Use the preview, then correct `tags` or `filters` |
| A failure test ends with access denied | The boundary or an SCP blocks it, or a disk or replica has its own key | Look at the log group (`failure_test_logs = { create = true }`), then add the right with `managed_policy_arns` |
| The apply wants to change `account_targeting` or remove the report again and again | The provider does not send this change to AWS | `terraform apply -replace='module.<name>.aws_fis_experiment_template.this["<label>"]'` |
| `safety_lever`: an error about the reason | AWS takes a new reason only together with a new status | Change both, or write the reason that is there |

### Sandbox test

`tests/sandbox` creates a key, a policy with every part, a system with a journey, one service with its role, three alarms and four failure tests that are never started. How to
run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **It costs the monthly price of one service.** It starts no assessment and no failure test.
- Use a [Region with the next generation](https://docs.aws.amazon.com/resilience-hub/latest/userguide/next-gen-supported-regions.html).
- The KMS key stays in "Pending deletion" for 7 days.

## AWS References

- Next generation: https://docs.aws.amazon.com/resilience-hub/latest/userguide/next-gen.html
- Role and permissions: https://docs.aws.amazon.com/resilience-hub/latest/userguide/next-gen-iam-permissions.html
- Several accounts: https://docs.aws.amazon.com/resilience-hub/latest/userguide/next-gen-multi-account-setup.html
- Moving from the old Resilience Hub: https://docs.aws.amazon.com/resilience-hub/latest/userguide/next-gen-migrating.html
- Fault Injection Service: https://docs.aws.amazon.com/fis/latest/userguide/what-is.html
- Actions: https://docs.aws.amazon.com/fis/latest/userguide/fis-actions-reference.html
- Ready-made zone outage: https://docs.aws.amazon.com/fis/latest/userguide/az-availability-scenario.html
- Ready-made Region disconnect: https://docs.aws.amazon.com/fis/latest/userguide/cross-region-scenario.html
- Quotas: https://docs.aws.amazon.com/resilience-hub/latest/userguide/next-gen-quotas-service.html
