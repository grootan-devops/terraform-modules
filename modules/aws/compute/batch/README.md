# AWS Batch Module

Runs container jobs that start, do their work and end, such as reports, imports and calculations. AWS starts the computing power when a job waits, and stops it afterwards.

With only the required inputs you get jobs on Fargate, without any server: a queue, a job definition, protected logs, and roles with only the rights that they need. **Nothing runs, and nothing costs money, until somebody starts a job.**

### Architecture & Managed Resources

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

#### Choosing inputs

| You need | Use |
| --- | --- |
| Most jobs | `runs_on = "fargate"`, the default |
| The same for less money, when a job may start again | `spot = true`, with `attempts` above 1 |
| GPUs, more than 32 vCPUs, or one job on many servers | `runs_on = "ec2"` |
| Jobs in a Kubernetes cluster that you have already | `runs_on = "eks"` with `eks_cluster` |
| Jobs at a time, or when a file arrives | `schedules`, `events` |
| Fair sharing between teams | `scheduling_policies` |

`runs_on` of a job and of the first environment of its queue must be the same. A queue has only one kind, and **only one processor type**: x86 and ARM cannot share a queue.

#### Sizes on Fargate

`vcpus` and `memory_mib` count for the job with all its `sidecars`. AWS offers [these pairs](https://docs.aws.amazon.com/batch/latest/APIReference/API_ResourceRequirement.html), others fail at plan:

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

#### Job definitions

| Field | Default | What it does |
| --- | --- | --- |
| `image` | Required | Image with tag or digest. Rights for a private ECR repository are added by themselves |
| `runs_on` | `fargate` | `fargate`, `ec2` or `eks` |
| `command`, `parameters` | None | `Ref::day` in the command takes the parameter `day` |
| `vcpus`, `memory_mib`, `gpus` | 1, 2048, 0 | Size. No GPUs on Fargate |
| `architecture` | `x86_64` | Or `arm64`. Only for Fargate, servers follow `instance_types` |
| `user`, `readonly_root_filesystem` | From the image, `true` | With a read-only disk give the job a volume for `/tmp` |
| `environment`, `secrets` | None | Plain values, and the ARN of a secret or SSM parameter |
| `volumes` | None | `{ path }` is empty space for one run. `efs` keeps files. `size_gib` is only for EKS |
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

#### Rights

| Role | For | May do | Add more with |
| --- | --- | --- | --- |
| `execution` | AWS, to start the container | Pull the ECR images of these jobs, write to the log group, read the given secrets | `execution_policy_arns`, `execution_inline_policies` |
| `job-<label>` | Your code, one role for each job | Nothing, only its `efs` folders and the shell when you use them | The job definition |
| `servers` | Servers with `ec2` | Policy `AmazonEC2ContainerServiceforEC2Role` | `server_policy_arns`, `session_manager` |
| `start` | Schedules and events | Start only these jobs in these queues | `start_policy_arns` |

Batch works with its own role `AWSServiceRoleForBatch`. AWS makes it with the first environment of an account.

#### Schedules and events

- **A schedule** starts a job at a time. It can change `command`, `environment` and `parameters`.
- **An event** starts a job when something happens. `environment_from_event` and `parameters_from_event` pass on parts of it, such as the name of a new file. For S3, turn on `eventbridge` in the bucket first.
- A start that fails is tried again, and then goes to `dead_letter_queue`. A job that starts and then fails is not such a case: use `attempts` and `alerts`.
- For `events` the queue must let EventBridge in: `producers = { events = "arn:aws:events:<region>:<account>:rule/<application>-<environment>-<name>-batch-start-*" }` of `integration/sqs`.
- **Event data comes from outside.** Check it in your code before you use it.

#### Fair sharing

A `weights` value of 0.5 gets twice as much as one of 1, because **a lower number gets more**. Names that are not listed have 1. Who starts a job must send a share identifier. A queue gets its policy when it is created: you can change it to another one, but not add or remove it.

#### On an EKS cluster

1. Make the namespace, for example with your pipeline: `kubectl create namespace batch-jobs`. Batch must have it for itself.
2. Pass `arn` and `node_role_arn` of `compute/eks`, and its `cluster_security_group_id` in `security_group_ids`.
3. The module gives Batch its rights in this namespace. **AWS keeps only one such permission for a cluster.** For a second call with the same cluster set `manage_access = false`, and give the rights there in another way.

The servers use the Kubernetes version of the cluster. The logs belong to the cluster, for example with the add-on `cloudwatch`.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | Not with a policy on the queue, AWS has none. The other account assumes a role here that has `submit_policy_json` |
| Create it in another Region | `providers = { aws = aws.<alias> }`, with a key and subnets of that Region |
| Copy it to other Regions | Not supported by AWS. Call the module again. Waiting jobs are not copied |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Amazon ECS Managed Instances | `aws batch create-compute-environment` | The provider has no `managedInstancesProvider`. Use `ec2` until then |
| Update to the newest image (`updateToLatestImageVersion`) | `aws batch update-compute-environment --compute-resources updateToLatestImageVersion=true` | **Do it every month for `ec2` and `eks`.** Otherwise the servers stay on the image of the day they were made, without security updates |
| Own order of instance types | Console or CLI | The provider loses the order of the list, so the module does not offer these strategies |
| Container Insights | Console or CLI | Costs extra |
| Access entry of an EKS cluster in the mode `API_AND_CONFIG_MAP` | CLI | Use the mode `API`, as `compute/eks` does. The plan stops otherwise |

Not covered: `UNMANAGED` environments, because you would have to run the ECS servers yourself; SageMaker jobs; Windows; privileged containers; the Spot Fleet role, which only the old strategy `BEST_FIT` needs; different containers on the nodes of one job; log-in to registries other than ECR.

### Security & Compliance Guardrails

- Jobs have no public address and no rights by default, and cannot change their own disk.
- Servers use Amazon Linux 2023, only IMDSv2 and an encrypted disk. There is no SSH key.
- **Jobs on `ec2` share the network of the server and can use the rights of its role.** That is how Batch runs them, and why `session_manager` is off: its policy can read SSM parameters. Put jobs that must not see each other into different environments, or on Fargate.
- Jobs on `eks` have their own network, so they cannot reach the rights of the node.
- `environment`, `command` and `parameters` are not secret. Everybody who may read the job definition sees them.

`*` as a resource: `ecr:GetAuthorizationToken`, `batch:DescribeJobs` and the four `ssmmessages` actions of `execute_command`, because AWS has no resource for them.

#### Key policy

| For | The key must allow |
| --- | --- |
| Logs | `logs.<region>.amazonaws.com`, for the log group `/aws/batch/<application>-<environment>-<name>/jobs` |
| `ec2` and `eks` | The Auto Scaling role, as user and for grants. **Without it no server starts, and jobs wait in `RUNNABLE`** |
| Secrets, schedules | Nothing more: the roles get `kms:Decrypt` |
| `alarms`, `alerts`, `dead_letter_queue` with the same key | `cloudwatch.amazonaws.com` and `events.amazonaws.com` |

The complete example has all of them. `encryption = "aws_key"` uses keys of AWS. It cannot be switched off. The temporary disk of Fargate has always a key of AWS.

#### Baseline features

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
| Cost | Batch is free. You pay for [Fargate](https://aws.amazon.com/fargate/pricing/) or [servers](https://aws.amazon.com/ec2/pricing/) while jobs run. `max_vcpus` and `timeout_seconds` are the limits. `min_vcpus` above 0 always costs. |

#### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `<queue>_failed_jobs` | 1 failed job in 5 minutes | Look at the status reason and the log |
| `<queue>_slow_start` | A job waited 15 minutes (900000 milliseconds) for its start | Raise `max_vcpus`, or look for a stuck job |
| `<queue>_long_jobs` | Only with an entry in `thresholds`, in milliseconds | Look at the log and the input |
| `schedules_failed` | A schedule could not start its job | Look at the role and the dead-letter queue |
| `<event>_not_started` | An event could not start its job | The same |

AWS sends the Batch numbers as well as it can, and one can be missing. A job that never starts sends nothing: use the alert `queue_blocked` for that.

#### Alerts

`failed` and `queue_blocked` by default, `succeeded` and `running` on request. `queue_blocked` comes with the reason, such as a job that is too big. The topic must allow `events.amazonaws.com`.

#### Lifecycle and Recreation

| Change | What happens |
| --- | --- |
| `application`, `environment`, `name`, or the label of a queue | **A new queue. Waiting jobs are lost** |
| `max_vcpus`, `min_vcpus`, `enabled`, and subnets or security groups on Fargate | At once, running jobs stay |
| `instance_types`, `image_id`, `root_disk`, `user_data`, `gpu`, `max_price_percent`, subnets, security groups, or `spot` with `ec2` and `eks` | The environment stays, AWS replaces the servers. **Running jobs get `update.wait_minutes` (30), and are then stopped** |
| `runs_on`, `placement_group`, `eks_cluster`, the label of an environment, or `spot` with Fargate | A new environment first, then the queue moves to it, then the old one goes |
| Anything in a job definition | A new revision. Running jobs keep the old one. Schedules and events use the new one |
| `scheduling_policy` from or to null | AWS refuses it. Make a queue with a new label |

- **How an outage is avoided:** the name of an environment ends in a random part, so the new one can exist beside the old one. A fixed name would have to be deleted first, which AWS refuses while a queue uses it.
- **Replace an environment when no job runs in it.** Before Fargate environments are deleted, AWS wants all their jobs to be finished. To move without risk: add a new environment, put it first in the queue, wait, and remove the old one in a later change.
- To let long jobs finish, raise `update.wait_minutes` (up to 360) and set `attempts` above 1.
- Coming from an older version of this module: inputs and names are new, and AWS makes everything again. Let the queues run empty first.

#### If something fails

| You see | Reason | Do |
| --- | --- | --- |
| A job stays in `RUNNABLE` | Nothing fits, the key blocks the servers, or there is no way to the internet | Read its status reason, and see `queue_blocked`. `cancel_stuck_after` frees the queue |
| `CannotPullContainerError` | No way to ECR, or the repository of another account does not allow `execution_role_arn` | NAT gateway or endpoints for `ecr.api`, `ecr.dkr`, `s3` and `logs` |
| `ResourceInitializationError` with a secret | The key of the secret is another one | `secrets_kms_key_arns` |
| `exec format error` | Image and `architecture` do not match | Build the image for this processor |
| `Read-only file system` | The job writes outside its volumes | A volume for this folder |
| Status reason `Host EC2 ... terminated` | AWS took a Spot server back | `attempts` above 1 |
| An environment is `INVALID` | See its status reason | [Guide](https://docs.aws.amazon.com/batch/latest/userguide/troubleshooting.html) |

Quotas for each Region: 50 queues, 50 environments, 3 environments for each queue, 5 for each EKS cluster. [They cannot be raised](https://docs.aws.amazon.com/batch/latest/userguide/service_limits.html). The vCPUs of Fargate and EC2 can.

#### Sandbox test

`tests/sandbox` makes a VPC, two environments, two queues, three job definitions, a schedule that is off and a rule. It starts no job and no server. A person runs it, only in `us-east-1`, because the zones are in the file. The role `AWSServiceRoleForBatch` stays. It does not test: running jobs, EKS, and your key on servers.

#### AWS references

[Updates of environments](https://docs.aws.amazon.com/batch/latest/userguide/updating-compute-environments.html), [strategies](https://docs.aws.amazon.com/batch/latest/userguide/allocation-strategies.html), [Batch on EKS](https://docs.aws.amazon.com/batch/latest/userguide/eks-access-entries.html), [schedules](https://docs.aws.amazon.com/batch/latest/userguide/scheduled-batch-job.html), [metrics](https://docs.aws.amazon.com/batch/latest/userguide/using_cloudwatch_metrics.html), [stuck jobs](https://docs.aws.amazon.com/batch/latest/userguide/job_stuck_in_runnable.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: the module uses no deprecated resource or argument of provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "jobs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/batch?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "reports"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  compute_environments = {
    main = {
      subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      security_group_ids = ["sg-0123456789abcdef0"]
    }
  }

  job_queues      = { main = { compute_environments = ["main"] } }
  job_definitions = { daily = { image = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/reports:1.4.0" } }
}
```

### Complete Production Example

Reports at night on Spot, an import for each new file, a calculation on four servers with fair sharing, and a job in an EKS cluster. The bucket, the secret and the cluster exist already.

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"

  key_user_arns   = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }
  grant_user_arns = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }

  service_principals = {
    logs = {
      service            = "logs.eu-west-1.amazonaws.com"
      actions            = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      encryption_context = { "aws:logs:arn" = "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/batch/shop-prod-reports/jobs" }
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
    alerts = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-reports" }
    }
    failedstarts = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sqs:arn" = "arn:aws:sqs:eu-west-1:111122223333:shop-prod-failed-starts" }
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    public = {
      type        = "public"
      cidr_blocks = { "eu-west-1a" = "10.0.0.0/24", "eu-west-1b" = "10.0.1.0/24" }
    }
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.10.0/24", "eu-west-1b" = "10.0.11.0/24" }
    }
  }
}

#trivy:ignore:AWS-0104
module "security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  vpc_id      = module.vpc.id

  egress = {
    https = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, to_port = 443, description = "Images, logs and AWS APIs" }
    files = { cidr_ipv4 = "10.0.10.0/23", from_port = 2049, to_port = 2049, description = "EFS" }
  }
}

module "files_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports-files"
  vpc_id      = module.vpc.id
  ingress     = { jobs = { security_group_id = module.security_group.id, from_port = 2049, to_port = 2049 } }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/efs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  kms_key_arn = module.kms.arn

  subnets            = { "eu-west-1a" = module.vpc.subnet_ids["private"][0], "eu-west-1b" = module.vpc.subnet_ids["private"][1] }
  security_group_ids = [module.files_security_group.id]
  access_points      = { reports = {} }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "failed_starts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "failed-starts"
  kms_key_arn       = module.kms.arn
  dead_letter_queue = { create = false }
  producers         = { events = "arn:aws:events:eu-west-1:111122223333:rule/shop-prod-reports-batch-start-*" }
}

module "jobs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/batch?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  tags        = { Team = "reports" }
  kms_key_arn = module.kms.arn

  compute_environments = {
    main = {
      subnet_ids         = module.vpc.subnet_ids["private"]
      security_group_ids = [module.security_group.id]
      max_vcpus          = 32
    }
    cheap = {
      subnet_ids         = module.vpc.subnet_ids["private"]
      security_group_ids = [module.security_group.id]
      max_vcpus          = 64
      spot               = true
    }
    servers = {
      runs_on            = "ec2"
      subnet_ids         = module.vpc.subnet_ids["private"]
      security_group_ids = [module.security_group.id]
      max_vcpus          = 128
      instance_types     = ["c7i", "m7i"]
      root_disk          = { size = 100, iops = 4000, throughput = 250 }
      update             = { wait_minutes = 120 }
    }
    cluster = {
      runs_on            = "eks"
      subnet_ids         = module.vpc.subnet_ids["private"]
      security_group_ids = ["sg-0123456789abcdef0"]
      instance_types     = ["m7i"]
    }
  }

  eks_cluster = {
    arn           = "arn:aws:eks:eu-west-1:111122223333:cluster/shop-prod-main"
    namespace     = "batch-jobs"
    node_role_arn = "arn:aws:iam::111122223333:role/shop-prod-main-eks-nodes-eu-west-1"
  }

  scheduling_policies = {
    teams = { weights = { finance = 0.5, "test*" = 4 }, reserve_percent = 10 }
  }

  job_queues = {
    reports = {
      compute_environments = ["cheap", "main"]
      priority             = 10
      cancel_stuck_after   = { too_big = 600, wrong_requirements = 600 }
    }
    heavy   = { compute_environments = ["servers"], scheduling_policy = "teams" }
    cluster = { compute_environments = ["cluster"] }
  }

  job_definitions = {
    daily = {
      image       = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/reports:1.4.0"
      command     = ["python", "report.py", "--day", "Ref::day"]
      parameters  = { day = "yesterday" }
      vcpus       = 2
      memory_mib  = 4096
      environment = { LOG_LEVEL = "info" }
      secrets     = { DATABASE_LOGIN = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-prod-reports-AbCdEf" }

      volumes = {
        scratch = { path = "/tmp" }
        files   = { path = "/files", efs = { file_system_arn = module.files.arn, access_point_arn = module.files.access_point_arns["reports"] } }
      }

      attempts    = 3
      retry_rules = [{ action = "exit", exit_code = "1" }]

      inline_policies = {
        write-reports = jsonencode({
          Version   = "2012-10-17"
          Statement = [{ Effect = "Allow", Action = ["s3:PutObject"], Resource = ["arn:aws:s3:::shop-prod-reports/daily/*"] }]
        })
      }
    }

    import = {
      image      = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/import:2.0.1"
      vcpus      = 0.75
      memory_mib = 1536
      sidecars = {
        proxy = { image = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/proxy:1.0.0", vcpus = 0.25, memory_mib = 512 }
      }
      parameters = { file = "none" }
      command    = ["import", "Ref::file"]
    }

    simulation = {
      image               = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/simulation:3.2.0"
      runs_on             = "ec2"
      nodes               = 4
      vcpus               = 8
      memory_mib          = 30000
      timeout_seconds     = 21600
      scheduling_priority = 10
    }

    training = {
      image           = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/training:1.1.0"
      runs_on         = "eks"
      service_account = "training"
      user            = "1000"
    }
  }

  schedules = {
    every-night = {
      expression     = "cron(0 2 * * ? *)"
      timezone       = "Europe/Dublin"
      job_queue      = "reports"
      job_definition = "daily"
      environment    = { LOG_LEVEL = "debug" }
    }
    simulation = {
      expression       = "rate(1 day)"
      job_queue        = "heavy"
      job_definition   = "simulation"
      share_identifier = "finance"
    }
  }

  events = {
    new-file = {
      pattern               = jsonencode({ source = ["aws.s3"], detail-type = ["Object Created"], detail = { bucket = { name = ["shop-prod-uploads"] } } })
      job_queue             = "reports"
      job_definition        = "import"
      parameters_from_event = { file = "$.detail.object.key" }
    }
  }

  dead_letter_queue = { arn = module.failed_starts.arn, kms_key_arn = module.kms.arn }
  logs              = { retention_in_days = 30 }

  alarms = { create = true, sns_topic_arn = module.alerts.arn, thresholds = { reports_long_jobs = 3600000 } }
  alerts = { failed = { sns_topic_arn = module.alerts.arn, job_queues = ["reports", "heavy"] } }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `compute_environments` | By label: `{ subnet_ids, security_group_ids, runs_on = "fargate", max_vcpus = 16, spot = false, enabled = true, one_zone = false }`. For `ec2` and `eks` also `{ instance_types = ["default_x86_64"], min_vcpus = 0, gpu = false, image_id, user_data, placement_group, max_price_percent, public_ips = false, root_disk = { device_name = "/dev/xvda", size = 30, iops = 3000, throughput = 125 }, update = { stop_jobs = false, wait_minutes = 30 } }`. | `map(object({...}))` | `**Required**` | Yes |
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
