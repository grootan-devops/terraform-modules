# AWS Batch Module

Runs container jobs that start, do their work and end, such as reports, imports and calculations. AWS starts the computing power when a job waits, and stops it afterwards.

With only the required inputs you get jobs on Fargate, without any server: a queue, a job definition, protected logs, and roles with only the rights that they need. **Nothing runs, and nothing costs money, until somebody starts a job.**

A job has the smallest size, 0.25 vCPU and 512 MiB, and runs on ARM (Graviton) processors, which cost less. **Build your images for ARM:** `docker build --platform linux/arm64`. For an image for Intel or AMD set `job_definitions[*].architecture = "x86_64"` on Fargate, and `compute_environments[*].instance_types = ["default_x86_64"]` with `ec2` and `eks`. A job runs once: when it or its server fails, it is not started again until you set `attempts` above 1. The environments are in two zones already.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | One for the jobs of an app. Several kinds of jobs share the queues |
| Price while idle | None. Each running job by the second. `min_vcpus` above 0 keeps servers on |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `compute_environments[*].subnet_ids` | `network/vpc` `subnet_ids` | A private tier in two zones |
| `compute_environments[*].security_group_ids` | `network/security-group` `id` | Where the jobs may connect to |
| `job_definitions[*].image` | `compute/ecr` `repository_urls` | The container, with a tag or digest |
| `job_definitions[*].secrets` | `security/secrets-manager` `arn`, `security/ssm/parameter-store` `arns` | Logins and keys as environment variables |
| `job_definitions[*].inline_policies` | `storage/s3/standard` `writer_policy_json`, `storage/s3/table` `writer_policy_json`, `database/rds/aurora` `connect_policy_json`, `database/dynamodb` `writer_policy_json` | What the job may use. Any output that ends with `_policy_json` fits |
| `job_definitions[*].volumes[*].efs.file_system_arn` | `storage/efs` `arn` | Files that several jobs share |
| `job_definitions[*].volumes[*].efs.access_point_arn` | `storage/efs` `access_point_arns` | One folder of these files |
| `eks_cluster.arn` | `compute/eks` `arn` | Runs the jobs on a cluster that exists |
| `dead_letter_queue.arn` | `integration/sqs` `arn` | Starts that failed again and again |
| `dead_letter_queue.kms_key_arn` | `security/kms` `arn` | Writes to that queue |
| `secrets_kms_key_arns` | `security/kms` `arn` | Keys of these secrets, when they are not `kms_key_arn` |
| `events[*].pattern` | `storage/s3/standard` `name` | A job for each new file. The bucket needs `notifications = { eventbridge = true }` |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the logs and the disks of servers |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a failed job |

## Used by

| Output | Goes to |
| --- | --- |
| `job_definition_arns` | `analytics/pipeline` `stages[*].steps[*].batch.job_definition_arn`, `integration/eventbridge/pipe` `target.job.job_definition_arn` |
| `job_queue_arns` | `analytics/pipeline` `stages[*].steps[*].batch.job_queue_arn` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `compute_environments[*].spot` | `true` | `true` | `false` | `false` |
| `compute_environments[*].max_vcpus` | `4` | `8` | `16` | `64` |
| `logs.retention_in_days` | `3` | `14` | `30` | `90` |
| `alarms.create` | `false` | `true` | `true` | `true` |

Spot is cheaper, and AWS can stop a job: give it `attempts`. In prod use Spot only for jobs that may start again. Schedules of dev and uat can be off with `enabled = false`.

## Architecture & Managed Resources

```mermaid
flowchart LR
  time["aws_scheduler_schedule.this[label]"] -->|SubmitJob| queue
  event["aws_cloudwatch_event_rule.start[label]"] -->|SubmitJob| queue
  app[Your app] -->|submit_policy_json| queue
  queue["aws_batch_job_queue.this[label]"] -->|compute_environments, in order| env["aws_batch_compute_environment.this[label]"]
  fair["aws_batch_scheduling_policy.this[label]"] -->|scheduling_policy| queue
  definition["aws_batch_job_definition.this[label]"] -->|what runs| queue
  env --> job[Container]
  job --> logs[module.log_group]
  execution[module.execution_role] -->|image, logs, secrets| job
  code["module.job_role[label]"] -->|rights of your code| job
  template["aws_launch_template.this[label]"] -->|ec2, eks| env
  eks[compute/eks] -->|eks_cluster| env
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_batch_compute_environment.this["<label>"]`, `terraform_data.kind["<label>"]` | One per entry | `compute_environments` |
| `aws_launch_template.this["<label>"]`, `aws_iam_instance_profile.this["ec2"]`, `["eks"]`, `module.server_role` | With `runs_on` `ec2` or `eks` | `compute_environments`, `server_role`, `server_policy_arns`, `session_manager` |
| `aws_eks_access_policy_association.this` | With `runs_on = "eks"` | `eks_cluster` |
| `aws_batch_job_queue.this["<label>"]` | One per entry | `job_queues` |
| `aws_batch_scheduling_policy.this["<label>"]` | Off | `scheduling_policies` |
| `aws_batch_job_definition.this["<label>"]` | One per entry | `job_definitions` |
| `module.execution_role`, `module.job_role["<label>"]`, `terraform_data.region` | With jobs on `fargate` or `ec2` | `execution_role`, `job_definitions` |
| `module.log_group` | With jobs on `fargate` or `ec2` | `logs` |
| `aws_scheduler_schedule_group.this`, `aws_scheduler_schedule.this["<label>"]` | Off | `schedules` |
| `aws_cloudwatch_event_rule.start["<label>"]`, `aws_cloudwatch_event_target.start["<label>"]` | Off | `events` |
| `module.start_role` | With schedules or events | `schedules`, `events`, `start_policy_arns` |
| `module.alarms` | Off | `alarms` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | Off | `alerts` |

### Choosing inputs

| You need | Use |
| --- | --- |
| Most jobs | `runs_on = "fargate"`, the default |
| More speed or memory | `vcpus` and `memory_mib` of the job |
| An image for Intel or AMD | `architecture = "x86_64"` on Fargate, `instance_types = ["default_x86_64"]` or x86 types on servers |
| The same for less money, when a job may start again | `spot = true`, with `attempts` above 1 |
| GPUs, more than 32 vCPUs, or one job on many servers | `runs_on = "ec2"`, for GPUs with `gpu = true` and `instance_types` such as `g6` |
| Jobs in a Kubernetes cluster that you have already | `runs_on = "eks"` with `eks_cluster` |
| Jobs at a time, or when a file arrives | `schedules`, `events` |
| Fair sharing between teams | `scheduling_policies` |

`runs_on` of a job and of the first environment of its queue must be the same. A queue has only one kind.

**Processor.** On Fargate each job has its own `architecture`, and ARM and x86 jobs share a queue. With `ec2` and `eks` the `instance_types` of the environment choose it: `default_arm64`, the default, `default_x86_64`, or types and families. One environment and one queue have one processor type. A job without `architecture` follows the servers. The plan stops when the `architecture` of a job fits no environment, or not the queue of its schedule or event. Jobs that your app starts are not checked.

**Disk of a server.** Left out it has the size of the image of AWS: 30 GiB on `ec2` and 20 GiB on `eks`. Raise `root_disk.size` for big images or much temporary data, and set it when your own `image_id` is bigger.

### Sizes on Fargate

`vcpus` and `memory_mib` count for the job with all its `sidecars`. Left out they are 0.25 and 512: for more than 2048 MiB set `vcpus` too. AWS offers [these pairs](https://docs.aws.amazon.com/batch/latest/APIReference/API_ResourceRequirement.html), others fail at plan:

| `vcpus` | `memory_mib` |
| --- | --- |
| 0.25 | 512, 1024, 2048 |
| 0.5 | 1024 to 4096, in steps of 1024 |
| 1 | 2048 to 8192, in steps of 1024 |
| 2 | 4096 to 16384, in steps of 1024 |
| 4 | 8192 to 30720, in steps of 1024 |
| 8 | 16384 to 61440, in steps of 4096 |
| 16 | 32768 to 122880, in steps of 8192 |
| 32 | 61440, 122880, 249856 |

### Job definitions

| Field | Default | What it does |
| --- | --- | --- |
| `image` | Required | Image with tag or digest. Rights for a private ECR repository are added by themselves |
| `runs_on` | `fargate` | `fargate`, `ec2` or `eks` |
| `command`, `parameters` | None | `Ref::day` in the command takes the parameter `day` |
| `vcpus`, `memory_mib`, `gpus` | 0.25 (1 on `ec2`), 512, 0 | Size. `ec2` takes whole vCPUs. No GPUs on Fargate |
| `architecture` | `arm64` on Fargate, the servers on `ec2` and `eks` | `arm64` or `x86_64`. The image must be built for it. On servers it is only compared with their `instance_types` |
| `user`, `readonly_root_filesystem` | From the image, `true` | User, or `user:group`, on EKS as numbers such as `1000:1000`. With a read-only disk give the job a volume for `/tmp` |
| `run_as_non_root` | `false` | Only EKS: Kubernetes does not start the container when it would run as root |
| `environment`, `secrets` | None | Plain values, and the ARN of a secret or SSM parameter |
| `volumes` | None | `{ path }` is empty space for one run. `efs` keeps files. `size_gib` and `in_memory` are only for EKS. `in_memory = true` is fast and counts as memory of the job, for example for `/dev/shm`: set `size_gib` below `memory_mib` |
| `sidecars` | None | More containers of the same job. The job ends with the main one |
| `nodes` | 1 | One job on so many servers, all with the same container. The first one is the main one. Needs `ec2` without `spot` |
| `ephemeral_storage_gib` | 20, from AWS | 21 to 200 on Fargate |
| `public_ip` | `false` | Public address on Fargate |
| `execute_command` | `false` | Opens a shell in the running container |
| `timeout_seconds` | 3600 | **A longer job is stopped.** 0 is no limit |
| `attempts`, `retry_rules` | 1, none | Runs of a job that fails. Without a rule that fits, AWS tries again |
| `scheduling_priority` | None | 0 to 9999, only with fair sharing |
| `keep_old_revisions` | `false` | Keeps old versions active |
| `role`, `managed_policy_arns`, `inline_policies` | No rights | What your code may do |
| `service_account` | None | Its rights on EKS. Make them with `apps` of `compute/eks` |

### Rights

The `_policy_json` outputs of our modules also bring the right on the key, such as `writer_policy_json` of a bucket. **In a policy of your own add it yourself**, or the job ends in "Access denied".

| Role | For | May do | Add more with |
| --- | --- | --- | --- |
| `execution` | AWS, to start the container | Pull the ECR images of these jobs, write to the log group, read the given secrets | `execution_policy_arns`, `execution_inline_policies` |
| `job-<label>` | Your code, one role for each job | Nothing, only its `efs` folders and the shell when you use them | The job definition |
| `servers` | Servers with `ec2` | Policy `AmazonEC2ContainerServiceforEC2Role` | `server_policy_arns`, `session_manager` |
| `start` | Schedules and events | Start only these jobs in these queues | `start_policy_arns` |

Batch works with its own role `AWSServiceRoleForBatch`. AWS makes it with the first environment of an account.

### Schedules and events

- **A schedule** starts a job at a time. It can change `command`, `environment` and `parameters`.
- **An event** starts a job when something happens. `environment_from_event` and `parameters_from_event` pass on parts of it, such as the name of a new file. For S3, turn on `eventbridge` in the bucket first.
- A start that fails is tried again, and then goes to `dead_letter_queue`. A job that starts and then fails is not such a case: use `attempts` and `alerts`.
- For `events` the queue must let EventBridge in: `producers = { events = "arn:aws:events:<region>:<account>:rule/<application>-<environment>-<name>-batch-start-*" }` of `integration/sqs`.
- **Event data comes from outside.** Check it in your code before you use it.

### Fair sharing

A `weights` value of 0.5 gets twice as much as one of 1, because **a lower number gets more**. Names that are not listed have 1. Who starts a job must send a share identifier. A queue gets its policy when it is created: you can change it to another one, but not add or remove it.

### On an EKS cluster

1. Make the namespace, for example with your pipeline: `kubectl create namespace batch-jobs`. Batch must have it for itself.
2. Pass `arn` and `node_role_arn` of `compute/eks`, and its `cluster_security_group_id` in `security_group_ids`.
3. The module gives Batch its rights in this namespace. **AWS keeps only one such permission for a cluster.** For a second call with the same cluster set `manage_access = false`, and give the rights there in another way.

The servers use the Kubernetes version of the cluster. The logs belong to the cluster, for example with the add-on `cloudwatch`.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | Not with a policy on the queue, AWS has none. The other account assumes a role here that has `submit_policy_json` |
| Create it in another Region | `providers = { aws = aws.<alias> }`, with a key and subnets of that Region |
| Copy it to other Regions | Not supported by AWS. Call the module again. Waiting jobs are not copied |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Amazon ECS Managed Instances | `aws batch create-compute-environment` | The provider has no `managedInstancesProvider`. Use `ec2` until then |
| Update to the newest image (`updateToLatestImageVersion`) | `aws batch update-compute-environment --compute-resources updateToLatestImageVersion=true` | **Do it every month for `ec2` and `eks`.** Otherwise the servers stay on the image of the day they were made, without security updates |
| Own order of instance types | Console or CLI | The provider loses the order of the list, so the module does not offer these strategies |
| Container Insights | Console or CLI | Costs extra |
| Access entry of an EKS cluster in the mode `API_AND_CONFIG_MAP` | CLI | Use the mode `API`, as `compute/eks` does. The plan stops otherwise |

### Not covered

| Left out | Reason |
| --- | --- |
| `UNMANAGED` environments, `unmanaged_vcpus` | You would have to run the ECS servers yourself |
| `spot_iam_fleet_role` | Only the old strategy `BEST_FIT` needs it |
| `service_role` | Batch uses its own role `AWSServiceRoleForBatch` |
| `desired_vcpus` | Batch changes it all the time. Use `min_vcpus` and `max_vcpus` |
| `launch_template_name`, `security_group_names`, `default_version` | The same as the ID and the newest version, which the module uses |
| `ec2_key_pair`, `key_name` | No SSH keys. `session_manager` is the way in |
| `instance_type`, `instance_requirements`, `iam_instance_profile`, `vpc_security_group_ids`, `network_interfaces`, `placement` of the launch template | `instance_types`, the role, the network and `placement_group` belong to the environment, and [its values win](https://docs.aws.amazon.com/batch/latest/userguide/launch-templates.html) |
| `instance_market_options`, `disable_api_termination` | Batch ignores them, because it starts and ends the servers itself |
| `disable_api_stop`, `instance_initiated_shutdown_behavior`, `hibernation_options`, `maintenance_options` | For servers that live long. These live only while jobs run |
| `capacity_reservation_specification` | Servers use an open reservation that fits by themselves |
| `credit_specification`, `ebs_optimized` | The default of each instance type is right |
| `cpu_options`, `enclave_options`, `license_specification`, `network_performance_options`, `secondary_interfaces`, `private_dns_name_options` | Only for special servers |
| `instance_metadata_tags`, `http_protocol_ipv6` | Off by default in AWS. A job does not need them |
| `kernel_id`, `ram_disk_id`, `virtual_name`, `no_device` | For old kinds of images and disks |
| `snapshot_id`, `volume_initialization_rate` | The root disk comes from the image |
| `host_path` | A job could read and change files of the server |
| `image_pull_secret`, log-in to registries other than ECR | Copy the image to `compute/ecr`, or use its cache for other registries |
| `init_containers`, `share_process_namespace` | A job on EKS has one container here. `sidecars` are for `fargate` and `ec2` |
| `requests` | Batch takes the size from `limits`. Two values for one job are easy to get wrong |
| SageMaker jobs, Windows, privileged containers, different containers on the nodes of one job | Rare, or too many rights |

## Security & Compliance Guardrails

- Jobs have no public address and no rights by default, and cannot change their own disk.
- Servers use Amazon Linux 2023, only IMDSv2 and an encrypted disk. There is no SSH key.
- **Jobs on `ec2` share the network of the server and can use the rights of its role.** That is how Batch runs them, and why `session_manager` is off: its policy can read SSM parameters. Put jobs that must not see each other into different environments, or on Fargate.
- Jobs on `eks` have their own network, so they cannot reach the rights of the node.
- `environment`, `command` and `parameters` are not secret. Everybody who may read the job definition sees them.

`*` as a resource: `ecr:GetAuthorizationToken`, `batch:DescribeJobs` and the four `ssmmessages` actions of `execute_command`, because AWS has no resource for them.

### Key policy

| For | The key must allow |
| --- | --- |
| Logs | `logs.<region>.amazonaws.com`, for the log group `/aws/batch/<application>-<environment>-<name>/jobs` |
| `ec2` and `eks` | The Auto Scaling role, as user and for grants. **Without it no server starts, and jobs wait in `RUNNABLE`** |
| Secrets, schedules | Nothing more: the roles get `kms:Decrypt` |
| `alarms`, `alerts`, `dead_letter_queue` with the same key | `cloudwatch.amazonaws.com` and `events.amazonaws.com` |

The complete example has all of them. `encryption = "aws_key"` uses keys of AWS. It cannot be switched off. The temporary disk of Fargate has always a key of AWS.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for Batch. Terraform cannot delete an environment that a queue still uses. |
| Backup | Nothing to back up: Batch keeps no data. Finished jobs are in the list for 7 days. |
| Encryption | Logs, disks and schedules, with your key by default. |
| Encryption in transit | TLS to all AWS services, and for EFS. Between containers it is up to your app. |
| Logging | **Always on**, 3 days. Without an own group AWS writes the logs to `/aws/batch/job`, with no key of yours and no end. |
| Alarms | Off. See [Alarms](#alarms) and [Alerts](#alerts). |
| IAM | Four small roles, see [Rights](#rights). You can add policies and `permissions_boundary_arn`. |
| Public access | None. `public_ip` gives a job a public address, `public_ips` allows public subnets for servers. |
| High availability | Two zones are required, or `one_zone = true`. |
| Secrets | Only ARNs, and none is created. The container gets the value when it starts. |
| Cost | Batch is free. You pay for [Fargate](https://aws.amazon.com/fargate/pricing/) or [servers](https://aws.amazon.com/ec2/pricing/) while jobs run. `max_vcpus` and `timeout_seconds` are the limits. `min_vcpus` above 0 always costs. `detailed_monitoring` costs [CloudWatch metrics](https://aws.amazon.com/cloudwatch/pricing/) for each server. |

### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `<queue>_failed_jobs` | 1 failed job in 5 minutes | Look at the status reason and the log |
| `<queue>_slow_start` | A job waited 15 minutes (900000 milliseconds) for its start | Raise `max_vcpus`, or look for a stuck job |
| `<queue>_long_jobs` | Only with an entry in `thresholds`, in milliseconds | Look at the log and the input |
| `schedules_failed` | A schedule could not start its job | Look at the role and the dead-letter queue |
| `<event>_not_started` | An event could not start its job | The same |

AWS sends the Batch numbers as well as it can, and one can be missing. A job that never starts sends nothing: use the alert `queue_blocked` for that.

### Alerts

`failed` and `queue_blocked` by default, `succeeded` and `running` on request. `queue_blocked` comes with the reason, such as a job that is too big. The topic must allow `events.amazonaws.com`.

### Lifecycle and Recreation

| Change | What happens |
| --- | --- |
| `application`, `environment`, `name`, or the label of a queue | **A new queue. Waiting jobs are lost** |
| `max_vcpus`, `min_vcpus`, `enabled`, and subnets or security groups on Fargate | At once, running jobs stay |
| `instance_types`, `image_id`, `root_disk`, `user_data`, `gpu`, `detailed_monitoring`, `max_price_percent`, subnets, security groups, or `spot` with `ec2` and `eks` | The environment stays, AWS replaces the servers. **Running jobs get `update.wait_minutes` (30), and are then stopped** |
| `runs_on`, `placement_group`, `eks_cluster`, the label of an environment, or `spot` with Fargate | A new environment first, then the queue moves to it, then the old one goes |
| Anything in a job definition | A new revision. Running jobs keep the old one. Schedules and events use the new one |
| `scheduling_policy` from or to null | AWS refuses it. Make a queue with a new label |

- **How an outage is avoided:** the name of an environment ends in a random part, so the new one can exist beside the old one. A fixed name would have to be deleted first, which AWS refuses while a queue uses it.
- **Replace an environment when no job runs in it.** Before Fargate environments are deleted, AWS wants all their jobs to be finished. To move without risk: add a new environment, put it first in the queue, wait, and remove the old one in a later change.
- To let long jobs finish, raise `update.wait_minutes` (up to 360) and set `attempts` above 1.
- Coming from an older version of this module: inputs and names are new, and AWS makes everything again. Let the queues run empty first.

### If something fails

| You see | Reason | Do |
| --- | --- | --- |
| A job stays in `RUNNABLE` | Nothing fits, the key blocks the servers, or there is no way to the internet | Read its status reason, and see `queue_blocked`. `cancel_stuck_after` frees the queue |
| `OutOfMemoryError`, or a job that ends with exit code 137 | The smallest size is too small | Raise `memory_mib`, and `vcpus` with it |
| `CannotPullContainerError` | No way to ECR, or the repository of another account does not allow `execution_role_arn` | NAT gateway or endpoints for `ecr.api`, `ecr.dkr`, `s3` and `logs` |
| `ResourceInitializationError` with a secret | The key of the secret is another one | `secrets_kms_key_arns` |
| `exec format error` | The image is not built for the processor of the job, ARM by default | `docker build --platform linux/arm64`, or `architecture = "x86_64"` on Fargate and `instance_types = ["default_x86_64"]` on servers |
| `Read-only file system` | The job writes outside its volumes | A volume for this folder |
| Status reason `Host EC2 ... terminated` | AWS took a Spot server back | `attempts` above 1 |
| An environment is `INVALID` | See its status reason | [Guide](https://docs.aws.amazon.com/batch/latest/userguide/troubleshooting.html) |

Quotas for each Region: 50 queues, 50 environments, 3 environments for each queue, 5 for each EKS cluster. [They cannot be raised](https://docs.aws.amazon.com/batch/latest/userguide/service_limits.html). The vCPUs of Fargate and EC2 can.

### Sandbox test

`tests/sandbox` makes a VPC, two environments, one of them with `detailed_monitoring`, two queues, four job definitions, a schedule that is off and a rule. One job definition is for EKS, with a user and group, `run_as_non_root` and a volume in memory: AWS takes it without a cluster. The test starts no job and no server, so it costs nearly nothing. A person runs it, only in `us-east-1`, because the zones are in the file. The role `AWSServiceRoleForBatch` stays. It does not test: running jobs, an environment on EKS, because it needs a cluster, and your key on servers. So it does not show that Kubernetes starts the container with these settings, or that the metrics come each minute.

### AWS references

[Updates of environments](https://docs.aws.amazon.com/batch/latest/userguide/updating-compute-environments.html), [strategies](https://docs.aws.amazon.com/batch/latest/userguide/allocation-strategies.html), [Batch on EKS](https://docs.aws.amazon.com/batch/latest/userguide/eks-access-entries.html), [schedules](https://docs.aws.amazon.com/batch/latest/userguide/scheduled-batch-job.html), [metrics](https://docs.aws.amazon.com/batch/latest/userguide/using_cloudwatch_metrics.html), [stuck jobs](https://docs.aws.amazon.com/batch/latest/userguide/job_stuck_in_runnable.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: the module uses no deprecated resource or argument of provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

1. `jobs`: reports at night on Spot, an import for each new file, a calculation on four servers with fair sharing, and a job in an EKS cluster.
2. `jobs_with_own_roles`: servers with roles that you made yourself, and keys of AWS.

The upload bucket, the secret and its key, the cluster, the policies `company-baseline` and `company-boundary` and the roles of the second call exist already.

These cannot be combined: `execution_role` with `execution_policy_arns` or `execution_inline_policies`; `server_role` with `server_policy_arns`; `kms_key_arn` with `encryption = "aws_key"`; `role` of a job with `managed_policy_arns`, `inline_policies`, `execute_command` or `efs`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `compute_environments` | By label: `{ subnet_ids, security_group_ids, runs_on = "fargate", max_vcpus = 16, spot = false, enabled = true, one_zone = false }`. For `ec2` and `eks` also `{ instance_types = ["default_arm64"], min_vcpus = 0, gpu = false, detailed_monitoring = false, image_id, user_data, placement_group, max_price_percent, public_ips = false, root_disk = { device_name = "/dev/xvda", size (30 on `ec2`, 20 on `eks`), iops = 3000, throughput = 125 }, update = { stop_jobs = false, wait_minutes = 30 } }`. | `map(object({...}))` | `**Required**` | Yes |
| `eks_cluster` | `{ arn, namespace, node_role_arn, manage_access = true }`. | `object({...})` | `null` | With `runs_on = "eks"` |
| `scheduling_policies` | By label: `{ weights = {}, decay_seconds = 3600, reserve_percent = 0 }`. | `map(object({...}))` | `{}` | No |
| `job_queues` | By label: `{ compute_environments, priority = 1, scheduling_policy, cancel_stuck_after = { no_capacity, too_big, wrong_requirements }, enabled = true }`. | `map(object({...}))` | `**Required**` | Yes |
| `job_definitions` | By label, see [Job definitions](#job-definitions). | `map(object({...}))` | `**Required**` | Yes |
| `schedules` | By label: `{ expression, timezone = "UTC", job_queue, job_definition, command, environment, parameters, array_size, share_identifier, enabled = true, retry = { max_age_seconds = 3600, max_attempts = 10 } }`. | `map(object({...}))` | `{}` | No |
| `events` | By label: `{ pattern, bus_name = "default", job_queue, job_definition, environment_from_event, parameters_from_event, attempts, array_size, enabled = true, retry = { max_age_seconds = 3600, max_attempts = 10 } }`. | `map(object({...}))` | `{}` | No |
| `dead_letter_queue` | `{ arn, kms_key_arn }` for starts that failed. | `object({...})` | `null` | No |
| `encryption` | `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. | `string` | `null` | With `customer_key` |
| `logs` | `{ retention_in_days = 3 }`. | `object({...})` | `{}` | No |
| `execution_role` | `{ arn }` of your own role that starts the containers. | `object({...})` | `null` | No |
| `execution_policy_arns` | More policies for this role. | `list(string)` | `[]` | No |
| `execution_inline_policies` | Own policies for this role: name to JSON. | `map(string)` | `{}` | No |
| `secrets_kms_key_arns` | Other keys of your secrets. | `list(string)` | `[]` | No |
| `server_role` | `{ arn }` of your own role for servers with `ec2`. | `object({...})` | `null` | No |
| `server_policy_arns` | More policies for the servers. Every job on them can use these. | `list(string)` | `[]` | No |
| `session_manager` | Log-in to servers with `ec2`. | `bool` | `false` | No |
| `start_policy_arns` | More policies for the role that starts jobs. | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Boundary for all roles that the module makes. | `string` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |
| `alerts` | By label: `{ sns_topic_arn, events = ["failed", "queue_blocked"], job_queues, enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `job_queue_arns` | Label to ARN of each queue, for `integration/step-functions` or your app. | No |
| `job_definition_arns` | Label to ARN of each job definition without the revision, which means the newest one. For the same. | No |
| `job_role_arns` | Label to the role of the code, for policies of `storage/s3`, `integration/sqs` and `security/kms`. | No |
| `execution_role_arn` | Role that starts the containers, for policies of `compute/ecr` in other accounts. | No |
| `submit_policy_json` | Policy that starts these jobs, for `inline_policies` of `compute/ec2` and `security/iam/role`. | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm. | No |

Batch has no IDs of its own: the ARNs above take the place of `id` and `arn`.
