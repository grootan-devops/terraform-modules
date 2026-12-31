# AWS ECS Module

Runs your containers as apps that are always there: websites, APIs and workers. One call makes the cluster and all its apps. AWS starts the copies, replaces broken ones, adds more under load and brings out new versions.

With only the required inputs you get an empty cluster without cost. **An app needs only an image, and a port when it takes requests.** It then runs as one copy on Fargate, without servers, with its own roles, an encrypted log group and a release that goes back by itself when it fails. When the one copy fails, the app is down until AWS has started a new one. `copies.min = 2` or more turns high availability on.

For jobs that start and end, use [`compute/batch`](../batch/README.md), or start one at a time with [`integration/eventbridge/scheduler`](../../integration/eventbridge/scheduler/README.md).

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | One cluster for all apps of an environment |
| Price while idle | None for the cluster. Each running copy by the second |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `network.subnet_ids` | `network/vpc` `subnet_ids` | A private tier |
| `network.security_group_ids` | `network/security-group` `id` | Who may reach the apps, and where they may connect to |
| `services[*].volumes[*].s3_files.file_system_arn` | `storage/s3/files` `arn` | A bucket as a folder of the app |
| `services[*].volumes[*].s3_files.access_point_arn` | `storage/s3/files` `access_point_arns` | One folder of these files |
| `services[*].secrets_kms_key_arns` | `security/kms` `arn` | Keys of these secrets, when they are not `kms_key_arn` |
| `existing_cluster.arn` | `compute/ecs` `arn` | More apps on a cluster of another call |
| `own_servers[*].auto_scaling_group_arn` | `compute/ec2` `arn` | Your own servers |
| `kms_key_arn` | `security/kms` `arn` | Encrypts logs, disks and shell sessions |
| `services[*].image` | `compute/ecr` `repository_urls` | The container, with a tag or digest |
| `services[*].secrets` | `security/secrets-manager` `arn`, `security/ssm/parameter-store` `arns` | Logins and keys as environment variables |
| `services[*].load_balancers[*].target_group_arn` | `network/load-balancer` `target_group_arns` | Requests of users |
| `services[*].load_balancers[*].release.listener_rule_arn` | `network/load-balancer` `listener_rule_arns` | Canary, linear and blue/green releases |
| `services[*].scaling.requests.load_balancer_arn` | `network/load-balancer` `arn` | Copies by the number of requests |
| `services[*].inline_policies` | `database/rds/aurora` `connect_policy_json`, `storage/s3/standard` `writer_policy_json`, `database/dynamodb` `writer_policy_json`, `integration/sqs` `consumer_policy_json`, `integration/sns` `publisher_policy_json`, `analytics/kinesis` `producer_policy_json` | What the code may use |
| `services[*].vpc_lattice[*].target_group_arn` | `network/vpc-lattice` `target_group_arns` | Calls from other VPCs and accounts |
| `services[*].volumes[*].efs.file_system_arn` | `storage/efs` `arn` | Files that several copies share |
| `services[*].volumes[*].efs.access_point_arn` | `storage/efs` `access_point_arns` | One folder of these files |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of failed releases and stopped apps |

## Used by

| Output | Goes to |
| --- | --- |
| `alarm_arns` | `observability/cloudwatch/dashboard` `dashboards[*].widgets[*].alarm_arns` |
| `arn` | `analytics/pipeline` `stages[*].steps[*].ecs.cluster_arn`, `compute/ecs` `existing_cluster.arn`, `integration/step-functions` `access.ecs_tasks[*].cluster_arn` |
| `execution_role_arns` | `analytics/pipeline` `stages[*].steps[*].ecs.role_arns`, `integration/step-functions` `access.ecs_tasks[*].role_arns` |
| `role_arns` | `analytics/pipeline` `stages[*].steps[*].ecs.role_arns`, `integration/step-functions` `access.ecs_tasks[*].role_arns` |
| `task_definition_arns` | `analytics/pipeline` `stages[*].steps[*].ecs.task_definition_arn`, `integration/eventbridge/pipe` `target.task.task_definition_arn`, `integration/step-functions` `access.ecs_tasks[*].task_definition_arn` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `cluster.default_capacity` | `{ fargate_spot = {} }` | `{ fargate_spot = {} }` | `{ fargate = {} }` | `{ fargate = {} }` |
| `cluster.container_insights` | `"off"` | `"basic"` | `"basic"` | `"basic"` |
| `cluster.log_retention_in_days` | `3` | `14` | `30` | `90` |
| `services[*].copies.min` | `1` | `1` | `1` | `1` |
| `services[*].copies.max` | `2` | `4` | `6` | `20` |
| `services[*].logs.retention_in_days` | `3` | `14` | `30` | `90` |
| `alarms.create` | `false` | `true` | `true` | `true` |

The image must be in the registry before the first apply, or no copy starts. Set `vcpus` and `memory_mib` by what the app needs, the same in preprod and prod. One copy is the start everywhere, on Fargate Spot only in dev and uat: the app is down while a failed or stopped copy starts again. Only when somebody asks for high availability: `copies.min = 2` or more, and `fargate` in every environment. **Images are for ARM:** `architecture` is `arm64` by default, which costs less, so build your images for ARM64; `architecture = "x86_64"` switches a service to Intel. With own servers start with `t4g.small`, also in prod. `alerts` from uat on. In dev a schedule can stop the apps at night: `scaling.schedules` with `min = 0`.

## Architecture & Managed Resources

```mermaid
flowchart LR
  kms[security/kms] -->|kms_key_arn| cluster["aws_ecs_cluster.this"]
  vpc[network/vpc] -->|network| service
  balancer[network/load-balancer] -->|load_balancers| service["aws_ecs_service (terraform or pipeline)"]
  servers["managed_servers, own_servers"] -->|capacity| service
  cluster --> service
  definition["aws_ecs_task_definition.this"] -->|what runs| service
  start["module.execution_role"] -->|images, secrets, logs| definition
  app["module.role"] -->|rights of your code| definition
  scaling["aws_appautoscaling_*"] -->|number of copies| service
  release["module.service_infrastructure_role"] -->|requests, volumes, hooks| service
  service --> logs["module.log_group"]
  service --> alarms["alarms, alerts"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_ecs_cluster.this`, `aws_ecs_cluster_capacity_providers.this` | By default | `cluster`; not with `existing_cluster` |
| `aws_ecs_task_definition.this["<service>"]` | One per service | `services` |
| `aws_ecs_service.terraform["<service>"]` or `aws_ecs_service.pipeline["<service>"]` | One per service | `release.managed_by` |
| `aws_appautoscaling_target.fixed_limits` or `.scheduled` | One per service | `copies`, `scaling.schedules` |
| `aws_appautoscaling_policy.cpu`, `.memory`, `.requests`, `.queue`, `.forecast`, `aws_appautoscaling_scheduled_action.this` | Off | `scaling` |
| `module.role`, `module.execution_role`, `module.log_group` | One each per service | `role`, `execution_role`, `logs` |
| `module.service_infrastructure_role` | With an EBS volume, two target groups, VPC Lattice or a hook with a function | `infrastructure_role` |
| `module.deployer_role` | Off | `deployer` |
| `aws_ecs_capacity_provider.managed["<label>"]`, `module.infrastructure_role`, `module.server_role`, `aws_iam_instance_profile.servers` | Off | `managed_servers`, `managed_server_roles` |
| `aws_ecs_capacity_provider.own["<label>"]` | Off | `own_servers` |
| `aws_ecs_daemon.this`, `aws_ecs_daemon_task_definition.this`, `module.daemon_log_group`, `module.daemon_role`, `module.daemon_execution_role` | Off | `daemons` |
| `module.shell_log_group`, `module.insights_log_group` | Off | `cluster.shell_logs`, `cluster.container_insights` |
| `module.alarms`, `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | Off | `alarms`, `alerts` |
| `terraform_data.region`, `.release_switch`, `.scaling`, `.schedules`, `.spot`, `.group` | Helpers | Keep names stable, and the right order when something is replaced |

### Choosing inputs

| You need | Use |
| --- | --- |
| A website or API | `port` and `load_balancers` |
| A worker that reads a queue | Neither. `scaling.queue`, and `copies.min = 0` when it may stop. **For jobs of more than a minute look at [`batch`](../batch/README.md) first**, see [Number of copies](#number-of-copies) |
| Apps that call each other | `service_connect` |
| Less cost, when a copy may stop at any time | `capacity = { fargate_spot = {} }`, or a mix with `fargate` and `base` |
| GPUs, special types, many small apps on few servers | `managed_servers`, and its label in `capacity` |
| To test a version before all users get it | `release.type = "canary"`, `"linear"` or `"blue_green"` |
| An image that your pipeline chooses | `release.managed_by = "pipeline"` |
| Apps of another team in the same cluster | A second call with `existing_cluster`, see [Several calls for one cluster](#several-calls-for-one-cluster) |

Each service stands alone: adding, changing or removing one does not touch the others.

### Service fields

| Field | Default | What it does |
| --- | --- | --- |
| `image` | Required | Image with tag or digest. The right for a private ECR repository, also of another account, is added by itself |
| `port` | None | Port of the app. `load_balancers` and `service_connect` use it when they name no other |
| `ports` | None | More ports, or details: `{ "9090" = { protocol = "tcp", app_protocol = "grpc" } }`. `app_protocol` is `http`, `http2` or `grpc` |
| `command`, `entry_point`, `working_directory`, `user` | From the image | How the container starts |
| `environment_variables` | None | Plain values, **no secrets**: everybody who may read the task definition sees them |
| `secrets` | None | Variable to the ARN of a Secrets Manager secret or SSM parameter. `:<json key>::` at the end of a secret takes one field |
| `secrets_kms_key_arns` | None | Keys of these secrets, when they are not `kms_key_arn` |
| `read_only` | `true` | The container cannot change its own disk. Mount a volume where it writes, such as `/tmp` |
| `volumes`, `mounts` | None | `volumes = { tmp = {} }` and `mounts = { tmp = { path = "/tmp" } }` for a folder that the app may write. **It belongs to root**, see [Volumes](#volumes) |
| `health_check` | None | `command`, `interval_seconds = 30`, `timeout_seconds = 5`, `retries = 3`, `start_period_seconds = 30` |
| `stop_timeout_seconds` | 30, from AWS | Time to finish work after the stop signal, at most 120 on Fargate. **Take 120 on Spot** |
| `limits`, `gpus` | None | Such as `nofile = { soft, hard }`. GPUs only on servers |
| `sidecars`, `depends_on` | None | More containers of each copy, with the same fields and `vcpus`, `memory_mib`, `essential = true`. The main container is called `app`. `depends_on = { <label> = "started", "completed", "succeeded" or "healthy" }` |
| `vcpus`, `memory_mib` | 0.25, 512 | Size of one copy with all its containers |
| `architecture` | `arm64` | Or `x86_64`. **The image must be built for it** |
| `ephemeral_storage_gib` | 20, from AWS | Temporary disk on Fargate, 21 to 200 |
| `capacity` | `cluster.default_capacity` | `fargate`, `fargate_spot`, or labels of servers, each with `weight = 1` and `base = 0`. One kind only |
| `run_on_every_server` | `false` | One copy on each server of `own_servers` |
| `placement` | Spread over the zones | Only on `own_servers`: `pack_by = "memory"` or `"cpu"` fills one server before the next, so that fewer run. `only_on` limits the servers, see [Own servers](#own-servers) |
| `network` | `network` of the module | Own `subnet_ids`, `security_group_ids`, `one_zone`, and `public_ip = false` |
| `load_balancers` | None | Up to 5: `{ <label> = { target_group_arn, port, release } }`, see [Releases](#releases) |
| `health_check_grace_seconds` | 60 | So long AWS ignores failed checks of a new copy behind `load_balancers` or `vpc_lattice` |
| `service_connect` | Off | See [Calls between apps](#calls-between-apps) |
| `vpc_lattice`, `cloud_map` | Off | `{ <label> = { target_group_arn, port } }` and `{ registry_arn, port }`. Only with rolling releases |
| `release` | Rolling, by Terraform | See [Releases](#releases) |
| `copies`, `scaling` | 1 copy | See [Number of copies](#number-of-copies) |
| `shell_access` | `false` | See [A shell in a container](#a-shell-in-a-container) |
| `role`, `managed_policy_arns`, `inline_policies` | An empty role | What your code may do. `inline_policies` is a name to a policy as JSON: `{ database = module.database.connect_policy_json }` |
| `execution_role`, `execution_policy_arns` | Made by the module | Starts the containers |
| `infrastructure_role`, `infrastructure_policy_arns` | Made when needed | Lets ECS move requests, make volumes and call hooks |
| `deployer` | None | Role for your pipeline |
| `logs` | `{ create = true, retention_in_days = 3 }` | `create = false`: then the app must send its logs somewhere itself |
| `tags` | None | More tags for this service |

### Sizes on Fargate

[AWS offers these pairs](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/fargate-tasks-services.html), others fail at plan. On servers any size is possible.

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

### Number of copies

`copies = { min = 2 }` is a fixed number. With `max` above `min`, AWS changes it in between. One copy is the default: when it fails, or its zone does, the app is down until AWS has started a new one. A rolling release starts the new copy before it stops the old one. `copies = { min = 2 }` or more turns high availability on, with copies in two zones.

| `scaling` | Holds or does | Good for |
| --- | --- | --- |
| `cpu` | This percent of CPU on average. **60 without a value**, when nothing of memory, requests and queue is set. 0 is off | Most apps |
| `memory` | This percent of memory | Apps that keep much in memory |
| `requests = { per_copy, load_balancer_arn }` | So many requests a minute for each copy of an application load balancer | Websites. Only with rolling releases |
| `queue = { name, messages_per_copy }` | So many waiting messages for each copy. Take the time that a message may wait, divided by the time to work on one | Workers |
| `forecast` | Learns the pattern of the CPU and starts copies before the rush: `watch` only shows it, `on` acts. Needs a day of data | A daily or weekly rush |
| `schedules` | At a time, sets a new `min` and `max`. Only between `start_time` and `end_time`, such as `2027-11-20T00:00:00Z`, when you give them | Office hours, nights, a sale |

| More in `scaling` | What it does |
| --- | --- |
| `forecast_lead_seconds` | How much earlier than the rush the copies of `forecast` start: 300, as in AWS, at most 3600. Take more for an app that starts slowly |
| `only_add = true` | `cpu`, `memory`, `requests` and `queue` add copies, but never remove one. **Then only `schedules` bring the number down**, by a lower `max` |
| `paused = true` | [Stops all rules and schedules](https://docs.aws.amazon.com/autoscaling/application/userguide/application-auto-scaling-suspend-resume-scaling.html), for example while you look for a fault. The number of copies stays as it is. Not confirmed for `forecast` |
| `wait_after_adding_seconds`, `wait_after_removing_seconds` | Rest between two steps: 300 |

- Several can be on. AWS adds copies when one asks for it, and removes them only when all agree.
- **Terraform never sets the running number**, only the limits. So a plan never undoes what scaling did.
- **A change of `copies` without `schedules` works at once:** AWS moves the number into the new limits.
- **With `schedules`, AWS changes the limits itself, and Terraform leaves them alone.** A change of `copies` then makes the limits new and starts the scaling rules again. **AWS moves the running number into the new limits at once**, so do it when little is going on, or with a `max` as high as that of the schedule. The new limits count until the next schedule.
- `expression` has [six fields](https://docs.aws.amazon.com/autoscaling/application/userguide/scheduled-scaling-using-cron-expressions.html), such as `cron(0 7 ? * MON-FRI *)`.
- `queue` needs `cluster.container_insights = "basic"` or `"enhanced"`, which is paid: AWS counts the running copies only there. With `existing_cluster` the module cannot check it.
- **`min = 0` stops the app** until messages arrive or a schedule starts it. It needs `queue` or `schedules`, because a stopped app has no CPU number. Use only `queue` then: `cpu` could keep one copy running. That AWS starts the first copy from the queue is tested in the sandbox test, not confirmed yet.
- After six quiet hours the first copy can start up to 15 minutes late, because [SQS sends its numbers late then](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/monitoring-using-cloudwatch.html). Take `min = 1` when this is too long.
- **AWS does not look what a copy is doing when it removes one.** The copy gets the stop signal, and is killed after `stop_timeout_seconds`: at most 120 on Fargate, up to 86400 (24 hours) on managed servers. A job that takes longer starts again from the beginning. Let the app [protect itself](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task-scale-in-protection.html) while it works, or use `compute/batch`: without `spot` it lets every job end.
- During a release AWS adds copies, but removes none.
- AWS makes its own CloudWatch alarms for these rules. Do not change them.

### Releases

**Who releases** (`release.managed_by`):

| | `terraform` (default) | `pipeline` |
| --- | --- | --- |
| A new version | Each change of `image` or other fields here, with the next apply | Your pipeline makes a new version of the task definition and tells the service |
| Changes of `image`, `vcpus`, `secrets`, `sidecars` ... here | Live after the apply | Terraform makes a new version of the task definition. **It is not live**, until your pipeline takes it as its base |
| Changes of `copies`, `scaling`, `network`, `load_balancers`, `capacity`, `release` here | Live after the apply | The same |

`terraform` is the default because it is the safest start: what the plan shows is what runs. **When a pipeline also releases, choose `pipeline`**, or the next apply puts the version of Terraform back. `deployer` therefore needs `pipeline`.

- **An image tag that moves, such as `latest`, is no change for Terraform**: nothing happens. Use a new tag or a digest for each version.
- **A change of `managed_by` makes the service new, with an outage.** To keep it, move it first:

```bash
terraform state mv 'module.ecs.aws_ecs_service.terraform["web"]' 'module.ecs.aws_ecs_service.pipeline["web"]'
```

The service then stays. Only its scaling limits and rules are made again. With `schedules` AWS moves the number of copies into `copies.min` and `copies.max` until the next schedule.

- The pipeline takes the newest version, changes the image and releases it. `deployer` gives it the rights for this and nothing else:

```bash
aws ecs describe-task-definition --task-definition shop-prod-main-web --query taskDefinition > new.json
jq --arg image "$IMAGE" '(.containerDefinitions[] | select(.name == "app") | .image) = $image
  | del(.taskDefinitionArn, .revision, .status, .requiresAttributes, .compatibilities, .registeredAt, .registeredBy)' new.json > release.json
aws ecs register-task-definition --cli-input-json file://release.json --tags key=Name,value=shop-prod-main-web
aws ecs update-service --cluster shop-prod-main --service shop-prod-main-web --task-definition shop-prod-main-web
```

**How a version goes live** (`release.type`):

| | `rolling` (default) | `blue_green` | `canary` | `linear` |
| --- | --- | --- | --- | --- |
| Users move | Copy by copy | All at once | `canary_percent` (10), the rest after `wait_minutes` (10) | `step_percent` (20) more every `wait_minutes` (10) |
| Test before users | No | Yes | Yes | Yes |
| Way back | New copies of the old version | At once, `keep_old_minutes` (10) long | The same | The same |
| Copies during the release | Up to `max_healthy` (200) percent | Twice | Twice | Twice |
| Works with | Everything | Load balancers, `service_connect`, and apps without requests | Load balancers, `service_connect` | The same |

- **Two target groups and a rule** are needed behind a load balancer. `network/load-balancer` makes them with `ecs_release = true`, so that Terraform does not move the requests back:

| `load_balancers["<label>"].release` | Application load balancer | Network load balancer |
| --- | --- | --- |
| `other_target_group_arn` | `target_group_arns["web_b"]` | The same |
| `listener_rule_arn` | `listener_rule_arns["https/web"]` | `listener_arns["<listener>"]` |
| `test_listener_rule_arn`, optional | `listener_rule_arns["https/test"]`, another rule | `listener_arns["<other listener>"]` |

- With a network load balancer AWS waits 10 more minutes in each traffic step.
- **From `rolling` to another type:** first add `release` in `load_balancers` and apply, then change `type`. Leave `release` in `load_balancers` when you go back to `rolling`: users may be on the other target group.
- `min_healthy` (100) and `max_healthy` (200) are only for `rolling`. On own servers without room for more copies, take `min_healthy = 50, max_healthy = 100` with two copies or more, and `min_healthy = 0, max_healthy = 100` with one: the app is then down during the release. A pair that leaves no room to start or stop a copy fails at plan.
- **A release fails** when copies do not start or get healthy, or when an alarm in `alarm_names` fires. With `auto_rollback` (on) AWS goes back. Terraform does not see it unless `wait_until_done = true`: the apply then waits and fails too. The next plan shows the new version again.
- **When one of the alarms fires already at the start of a release, AWS watches none of them during this release.**
- The first version has nothing to go back to: AWS stops trying, and the service stays without copies.
- Every change of the service itself, also a small one such as `health_check_grace_seconds`, starts new copies of the same version. Only `copies`, `scaling` and `tags` do not.

**Hooks** run at a point of the release, not with `rolling`:

| `stages` | When |
| --- | --- |
| `before_start`, `after_start` | Before and after the new copies start |
| `during_test_traffic`, `after_test_traffic` | When the test rule goes to the new version |
| `before_traffic`, `during_traffic` | Before and at each step of the users |
| `after_traffic` | When all users are on the new version |
| `reconcile` | Only when an earlier release is not finished |

`lambda_arn` calls a function, which answers `{"hookStatus": "SUCCEEDED"}` or `"FAILED"`. `pause = { timeout_minutes = 1440, on_timeout = "rollback" }` waits for a person or pipeline: the alert `release_waiting` brings the `hookId` for `aws ecs continue-service-deployment --hook-id <id> --action CONTINUE`.

### Volumes

| `volumes` | Keeps data | Shared | Good for |
| --- | --- | --- | --- |
| `{ tmp = {} }` | No | By the containers of one copy | `/tmp` and exchange with sidecars |
| `{ files = { efs = { file_system_arn, access_point_arn } } }` | **Yes** | By all copies | Uploads. From [`storage/efs`](../../storage/efs/README.md) |
| `{ docs = { s3_files = { file_system_arn, access_point_arn } } }` | **Yes, in your bucket** | By all copies, and by everything that uses the bucket | Files that other systems bring or read through S3. From [`storage/s3/files`](../../storage/s3/files/README.md) |
| `{ index = { ebs = { size_gib } } }` | **No: AWS deletes it with the copy** | No | Much or fast space for one copy. Also `snapshot_id`, `type = "gp3"`, `iops`, `throughput`, `file_system = "xfs"` |

**A folder without EFS or S3 belongs to root.** When your image runs as another user, [prepare the folder in the Dockerfile](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/bind-mounts.html), and mount this path:
`RUN mkdir -p /app/tmp && chown node /app/tmp`, then `VOLUME ["/app/tmp"]`.

A mount with `read_only = true` also takes the right to write away. The security group of EFS or S3 Files must allow port 2049 from the app.
For fast reads of big files directly from the bucket, add `reader_policy_json` of `storage/s3/files` to `inline_policies`.

- **Give a service with `ebs` its own `infrastructure_role`**, made outside this module, and delete it last: AWS needs it to delete the volumes. If it goes first, copies hang in `DEPROVISIONING`, and the volumes stay and cost money until the rights are back.

### Calls between apps

`service_connect = {}` lets an app call others in the same namespace. `endpoints` offers it to them: the key is the name that they use.

```hcl
service_connect = { endpoints = { catalog = { request_timeout_seconds = 30 } } }
```

Others now reach it at `http://catalog:8080`. More fields: `port`, `listen_port`, `idle_timeout_seconds`, and `test_header = { name, value }` for requests to a new version. Timeouts and `test_header` need `app_protocol` for the port.

- The namespace comes from `cluster.namespace`, or from `namespace_arn` of the service. Make it with `aws_service_discovery_http_namespace`.
- **Start the app that offers a name first.** Others see a new name only after their next release.
- `app_protocol` of a port cannot change later: make a new service.
- AWS adds a proxy to each copy. Give it room: 256 CPU units and 64 MiB more, as [AWS recommends](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/service-connect-concepts-deploy.html).
- **The calls are not encrypted**, but stay in your network. The encryption of AWS makes secrets in your account, which this repository does not allow. Use TLS in the app if you need it.
- `access_logs = true` writes each request to the log group of the app.

### A shell in a container

`shell_access = true` lets people with the right `ecs:ExecuteCommand` in, as `root`:

```bash
aws ecs execute-command --cluster shop-prod-main --task <id> --container app --interactive --command /bin/sh
```

Only containers with `read_only = false` can be opened, because AWS writes files into them. With `cluster.shell_logs = true` all input and output goes to `/aws/ecs/<name>/shell`; the image then needs `script` and `cat`, and the people `kms:GenerateDataKey` on the key. Limit `ecs:ExecuteCommand` to the people who need it.

### Where containers run

| | Fargate | `managed_servers` | `own_servers` |
| --- | --- | --- | --- |
| Who looks after the servers | AWS, you see none | AWS: starts, patches and removes them, each lives 14 days at most | You: image, updates, size |
| Take it for | Almost everything | GPUs, large or special types, many small apps on few servers, agents on the server | Settings of the server that AWS does not offer |
| Shared by apps | No | Yes | Yes |
| Costs while nothing runs | Nothing | Nothing: idle servers go away (`idle_seconds`) | The servers that your group keeps |

- One service uses one kind only. **Move it with a new label:** AWS says on [one page](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/capacity-launch-type-comparison.html) that every move is possible, and on [another](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/fargate-capacity-providers.html) that a move between Fargate and own servers is not. With `managed_by = "pipeline"` release a version for the new kind first.
- On Spot AWS stops a copy after a warning of two minutes, and does not start it on normal capacity instead. `capacity = { fargate = { base = 2, weight = 0 }, fargate_spot = {} }` keeps the first two copies safe.

### Managed servers

- **AWS takes [a fee for each server](https://aws.amazon.com/ecs/managed-instances/pricing/)** on top of the EC2 price. It does not get smaller with Spot or a Savings Plan.
- **Say nothing, and AWS picks** the cheapest type that fits the CPU, memory and architecture of each app. Limit it only when you must.
- With `vcpus`, `memory_gib` or `gpus`, only current types are used. With `instance_types`, exactly these, also small ones such as `t4g`.
- Changed limits, disk, subnets and security groups count for new servers. For a larger change add a new label, move the services, then remove the old one.
- **`spot` cannot change**: the plan stops, because AWS would have to delete servers in use. Add another label.
- **An own limit cannot be taken back to "AWS picks"**, and `idle_seconds` not to null: the provider does not send the removal, and the plan shows the change again and again. Add another label.
- The disk holds images and data of all apps on the server. It is 30 GiB, [the least that the guide of AWS allows](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/ManagedInstances.html) (its API reference says 10); raise `disk_size_gib` for large or many images. AWS encrypts it as the account does for EBS: turn on encryption by default with `account-settings/ec2`. With your own key as that default, `infrastructure_role_arn` probably has to be in its key policy (not confirmed).
- Keys of `tags` may have only letters, digits and `- _ + = , . @ :`. The same counts for `default_tags` of the provider, which the module cannot check.

### Own servers

The group must exist, and its servers must know the cluster. With `compute/ec2`:

```hcl
module "servers" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "ecs-servers"
  kms_key_arn = module.kms.arn
  tags        = { AmazonECSManaged = "true" }

  instance_type       = "t4g.small"
  image               = { ssm_parameter_name = "/aws/service/ecs/optimized-ami/amazon-linux-2023/arm64/recommended/image_id" }
  user_data           = "#!/bin/bash\necho ECS_CLUSTER=${module.ecs.name} >> /etc/ecs/ecs.config\n"
  metadata            = { hop_limit = 2 }
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AmazonEC2ContainerServiceforEC2Role"]
  security_group_ids  = [module.security_group.id]
  group               = { subnet_ids = module.vpc.subnet_ids["private"], min_size = 0, max_size = 6, scale_in_protection = true }
  scaling             = { cpu = 0 }
  rolling_update      = { protected_servers = "Refresh" }
}
```

`t4g.small` is a small ARM type to start with: without [more network cards](../../account-settings/ecs/README.md), which `t` types do not have, it holds two copies. For Intel take a type such as `t3.small`, the `x86_64` image of ECS and `architecture = "x86_64"`.

and here `own_servers = { ec2 = { auto_scaling_group_arn = module.servers.arn, protect = true } }`. Both can be in one stack.

- **Keep the tag `AmazonECSManaged` on the group.** ECS adds it. When another tool removes it, ECS cannot scale the group.
- ECS sets the number of servers. Give the group no `desired_size`, and **`scaling = { cpu = 0 }`: without it the group also scales by CPU**, and AWS allows only the rule of ECS. `max_size` is the limit.
- With `scale_in_protection` a new image reaches only servers that ECS empties. `protected_servers = "Refresh"` replaces the busy ones too, after ECS has moved their tasks.
- `protect = true` needs `scale_in_protection = true` on the group.
- **`auto_scaling_group_arn` cannot change**: the plan stops. Add another label. A group can be in one cluster only.
- Each copy takes a network card of the server. For more copies on a server see `more_tasks_per_server` in [`account-settings/ecs`](../../account-settings/ecs/README.md).
- `placement = { pack_by = "memory" }` spreads the copies over the zones first, and then fills the servers one by one. `only_on = ["attribute:ecs.instance-type =~ m7g.*"]` takes only servers that match all [rules](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task-placement-constraints.html). **When no server matches, the copies wait.**
- `run_on_every_server = true` runs one copy on every server, for agents. It does not scale and has no `copies`. A release stops the old copy first, on half of the servers at a time (`min_healthy` is 50 then).

### Daemons

- One copy on each managed server, started before the apps. On Fargate put the agent into `sidecars`, on own servers use `run_on_every_server`.
- **When a daemon stops or is not healthy, AWS replaces the whole server** and moves the apps. Test a new image first, and set `health_check`.
- **`restart = {}` avoids most of that:** AWS starts the container again by itself, when it ran for at least `after_seconds` (300) before. `ignored_exit_codes` are left alone.
- The agent cannot change its own disk. `temp_folders = { "/tmp" = 64 }` gives it folders in memory, with their size in MiB.
- `drop_capabilities = ["ALL"]` takes away the rights of Linux that Docker gives to every container. `limits` and `stop_timeout_seconds` are the same as for services.
- An update replaces the servers step by step, `drain_percent` at a time, and goes back by itself when it fails. Terraform does not wait for the end: use `alerts`.
- All daemons on a server share one network: each needs its own port. Apps reach them at `169.254.172.2`.
- `privileged`, `capabilities` and `host_folders` give power over the server and every app on it. All are off by default.
- The image must fit the processor of the servers. When AWS picks the types, use an image for ARM64 and X86_64.

### Several calls for one cluster

```hcl
module "team_orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecs?ref=<version>"

  application     = "orders"
  environment     = "prod"
  name            = "api"
  kms_key_arn     = module.orders_kms.arn
  existing_cluster = { arn = module.ecs.arn }
  cluster_details = module.ecs.cluster_details
  network         = { subnet_ids = module.vpc.subnet_ids["private"], security_group_ids = [module.security_group.id] }
  services        = { api = { image = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/orders/api:1.0.0", port = 8080 } }
}
```

- In another stack pass both as values. `cluster_details` is only needed for servers, and **when the cluster has `shell_logs`**: without it a shell cannot write its log.
- `cluster`, `managed_servers`, `own_servers` and `daemons` are refused here: they belong to the call that made the cluster.
- The key of the cluster encrypts the temporary disk of all apps on Fargate, also those of the second call.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | A cluster takes only services of its own account. Images may come from another account: its repository must allow `execution_role_arns`. A shared Cloud Map namespace connects apps of several accounts. A pipeline of another account takes `deployer_role_arns` |
| Create it in another Region | `providers = { aws = aws.<alias> }`, with a key, a network and images of that Region |
| Copy it to other Regions | Not supported by AWS. Call the module once in each Region, and share the users with `network/global-accelerator` or `network/route53/zone` |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Metrics every 20 seconds for faster scaling (`monitoring`) | `aws ecs update-service --monitoring ...` | The provider has no such argument |
| End a rolling release early (`earlySuccessCriteria`), other limits of the circuit breaker | `aws ecs update-service --deployment-configuration ...` | The defaults are good |
| Blue/green, canary and linear with VPC Lattice | The provider lacks the second target group. `vpc_lattice` is refused with these types | Use a load balancer or `service_connect` |
| Switch the last `release.alarm_names` off | `aws ecs update-service --cluster <cluster> --service <service> --deployment-configuration 'alarms={alarmNames=[],enable=false,rollback=false}'` | **The plan stops until you did it**, so that no old alarm is watched unseen |
| Remove the last hook | The provider does not send an empty list. When the plan shows the change again and again: `aws ecs update-service ... --deployment-configuration 'lifecycleHooks=[]'` | Not confirmed how AWS answers |
| A daemon that is not critical (`critical`) | `aws ecs update-daemon --no-critical` with all other settings; the next update by Terraform makes it critical again | Know that a broken daemon replaces servers |
| Shared process or IPC space of daemons, log driver volumes | `aws ecs register-daemon-task-definition` | |
| Type, IOPS and throughput of the disk of managed servers | `aws ecs update-capacity-provider` | `gp3` is the default |
| FIPS, Nitro sandbox and tags in the metadata of managed servers | `aws ecs create-capacity-provider` | |
| Remove the default Service Connect namespace | `aws ecs update-cluster --cluster <name> --service-connect-defaults namespace=""`, and remove `cluster.namespace` | Until then the plan shows the change again and again |

### Not covered

- **Other ways to run and release:** ECS Anywhere (your own computers), Express Mode (makes its own load balancer and scaling), `aws_ecs_task_set` and the controllers `EXTERNAL` and `CODE_DEPLOY` (only for tools outside ECS; the four types above replace them), `aws_ecs_tag` (only for clusters made outside Terraform).
- **Service:** classic load balancers (`elb_name`, `iam_role`), `launch_type` (capacity providers replace it), `deployment_controller` (always ECS itself, see above), one copy for each server (`distinctInstance`: AWS lists it only for a new service, not for a change), `ingress_port_override` (AWS picks the port of the proxy), `platform_version` (always the newest), `force_delete`, `sigint_rollback`, `triggers`, encryption of Service Connect (`tls`, makes secrets in your account), `volume_initialization_rate`.
- **Containers:** network modes `bridge` and `host`, Windows, privileged containers, `pid_mode`, `ipc_mode`, App Mesh (`proxy_configuration`, retired), fault injection (`enable_fault_injection`, only for tests that break the app on purpose), Docker volumes (`docker_volume_configuration`) and folders of the server, FSx for Windows (`fsx_windows_file_server_volume_configuration`), FireLens (`firelens_configuration`) and other log drivers with their `secret_option`, restart rules of services, environment files (`environment_file`, use `environment_variables` and `secrets`), log-in to registries other than ECR (`repository_credentials`; use a [pull through cache](../ecr/README.md); the first pull needs `ecr:BatchImportUpstreamImage` and `ecr:CreateRepository`, give them with `execution_policy_arns`), EBS types `gp2`, `io1` and `standard` (older generation), `root_directory` of a volume (the access point decides the folder), `transit_encryption_port` (AWS picks it), `placement_constraints` of the task definition (`placement` of the service does it), `track_latest` (Terraform compares with its own version, so that versions of a pipeline are no change).
- **Scaling:** `step_scaling_policy_configuration` (`cpu`, `queue` and the others do it by themselves), own numbers with `statistic` and `unit` (`queue` calculates its own), forecasts of other numbers than the CPU (`predefined_load_metric_specification`, `predefined_scaling_metric_specification`, `customized_load_metric_specification`, `customized_scaling_metric_specification`, `customized_capacity_metric_specification`), `max_capacity_buffer` (`copies.max` stays the limit, also for a forecast), `role_arn` (AWS ignores it for ECS and uses its own role).
- **Cluster:** shell logs to S3 (`s3_bucket_name`, `s3_key_prefix`, `s3_bucket_encryption_enabled`): CloudWatch has the key and the retention.
- **Servers:** `capacity_reservations` (only for servers that you reserved in EC2), `local_storage_configuration`, step sizes of own servers (`minimum_scaling_step_size`, `maximum_scaling_step_size`; `max_size` of the group is the limit). `instance_types` chooses the servers, so these rarer limits are left out:
  - Processor and GPU: `cpu_manufacturers`, `accelerator_manufacturers`, `accelerator_names`, `accelerator_total_memory_mib`, `memory_gib_per_vcpu`, `bare_metal`, `excluded_instance_types`, `require_hibernate_support`.
  - Disk and network: `local_storage`, `local_storage_types`, `total_local_storage_gb`, `baseline_ebs_bandwidth_mbps`, `network_bandwidth_gbps`, `network_interface_count`.
  - Price: `on_demand_max_price_percentage_over_lowest_price`, `spot_max_price_percentage_over_lowest_price`, `max_spot_price_as_percentage_of_optimal_on_demand_price`. AWS already takes the cheapest fitting type.
- **Daemons:** a shell (`enable_execute_command`, `init_process_enabled`, `pseudo_terminal`), because it would give power over every app on the server; `device` and `system_control` for the same reason; dependencies (`condition`, `container_name`, `start_timeout`), because a daemon has one container; `memory_reservation` (`memory_mib` is the limit); `mount_options` of folders in memory.
- **Servers, always on:** `managed_draining` and `auto_repair_configuration`.

## Security & Compliance Guardrails

- Copies have no public address, and the module opens no port and makes no security group. It needs yours: the app must reach ECR, S3, CloudWatch Logs and Secrets Manager, through a NAT gateway or endpoints.
- Containers cannot change their own disk, and have no rights in AWS until you give them some.
- `environment_variables` and `command` are not secret. Use `secrets`.
- Only tasks of your account and Region can take the two roles of a service. AWS documents no such limit for the roles that ECS itself uses, so they trust `ecs.amazonaws.com`.
- Apps on `own_servers` could reach the role of the server. Set `ECS_AWSVPC_BLOCK_IMDS=true` in `/etc/ecs/ecs.config`.
- `ecs:UpdateService` lets the pipeline change more than the version, such as the network. Give `deployer` only to a pipeline that you trust.
- Skipped scanner rules: `AWS-0034` on the cluster, because Container Insights cost extra and are your choice. Only in the example: `AWS-0104` (the apps reach any address on port 443), `AWS-0107` and `AWS-0053` (the website is public).

### Rights

| Role | For | May do | Add more with |
| --- | --- | --- | --- |
| `<service>-ecs-app` | Your code | Nothing. Only its folders of EFS and S3 Files, and the shell, when you use them | `inline_policies`, `managed_policy_arns` |
| `<service>-ecs-start` | AWS, to start the containers | Pull the images, write to the log group, read the given secrets | `execution_policy_arns` |
| `<service>-ecs-release` | ECS | Change only the given listener rules, their listeners and target groups, call only the given functions, use the key only for volumes. With an EBS volume also the AWS policy `AmazonECSInfrastructureRolePolicyForVolumes` | `infrastructure_policy_arns` |
| `<service>-ecs-deployer` | Your pipeline | Make versions of this task definition, release this service, push to the given repositories | `deployer.managed_policy_arns` |
| `ecs-infrastructure`, `ecs-servers` | Managed servers | The two AWS policies for them. The first may pass only the role of these servers | `managed_server_roles` |
| `ecs-daemon`, `ecs-daemon-start` | Daemons | As for services | `daemons` |

`*` as a resource: `ecr:GetAuthorizationToken`, `ecs:DescribeTaskDefinition`, `logs:DescribeLogGroups`, `elasticloadbalancing:Describe...`, `ec2:Describe...` for VPC Lattice and the four `ssmmessages` actions of the shell, because AWS has no resource for them.

### Key policy

| Who | Rights | Condition |
| --- | --- | --- |
| `fargate.amazonaws.com` | `kms:GenerateDataKeyWithoutPlaintext`, `kms:CreateGrant` (only `Decrypt`) | Your account, and the cluster `<application>-<environment>-<name>` |
| `logs.<region>.amazonaws.com` | Use the key | Log groups `/aws/ecs/<name>/*` and `/aws/ecs/containerinsights/<name>/performance` |
| `cloudwatch.amazonaws.com`, `events.amazonaws.com` | Use the key | Only when the SNS topic of `alarms` and `alerts` has the same key |

```hcl
service_principals = {
  fargate = {
    service            = "fargate.amazonaws.com"
    actions            = ["kms:GenerateDataKeyWithoutPlaintext", "kms:CreateGrant"]
    encryption_context = { "aws:ecs:clusterAccount" = "111122223333", "aws:ecs:clusterName" = "shop-prod-main" }
    grant_operations   = ["Decrypt"]
  }
}
```

- **Without the first row no app starts on Fargate**, as [AWS says](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/fargate-create-storage-key.html). Write the name of the cluster as text, not as `module.ecs.name`: the cluster needs the key first, and Terraform would report a cycle.
- The roles for secrets, volumes and the shell need no entry: they get their rights by IAM, which a key of `security/kms` allows.
- A multi-Region key (`mrk-`) is refused: Fargate does not take it.
- A new key counts for new copies. Keep the old one until all copies are new.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | ECS has none. AWS refuses to delete a cluster that still has services. |
| Backup | Nothing to back up: ECS keeps no data. Data in EFS is protected by `storage/efs`. **An EBS volume is deleted with its copy.** |
| Encryption | Logs, the temporary disk of Fargate and EBS volumes, with your key by default. |
| Encryption in transit | TLS to AWS and EFS. From the load balancer to the app and between apps it is up to you. |
| Logging | **On**, one log group for each app, 3 days, with your key. `logs = { create = false }` turns it off. Shell logs and Container Insights are off. |
| Alarms | Off. See [Alarms](#alarms) and [Alerts](#alerts). |
| IAM | Small roles for each service, see [Rights](#rights). You can add policies, `permissions_boundary_arn` or own roles. |
| Public access | None. `network.public_ip = true` of a service gives its copies a public address. |
| High availability | **Off:** one copy. `copies.min = 2` or more turns it on: AWS then spreads the copies over two zones and keeps them balanced. `one_zone = true` allows one zone. |
| Secrets | Only ARNs, and none is created. A copy gets the value when it starts: **after a change of the secret start a new release.** |
| Cost | The cluster is free. You pay for [Fargate](https://aws.amazon.com/fargate/pricing/) or [servers](https://aws.amazon.com/ec2/pricing/) while copies run, twice as much during a release. Managed servers cost [a fee of AWS](https://aws.amazon.com/ecs/managed-instances/pricing/) on top. Container Insights and alarms cost extra. |

### Alarms

One entry in `alarms` for all services and servers. Average over 5 minutes, three times in a row.

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `<service>_cpu`, `<service>_memory` | Above 90 percent | Raise `copies.max` or the size, or look at the logs |
| `<service>_volume_space` | Above 80 percent, only with an EBS volume | Raise `size_gib` |
| `<service>_running_copies` | Only with an entry in `thresholds`: fewer copies than that. Needs `container_insights` | Look at the events of the service |
| `cluster_cpu`, `cluster_memory` | Above 90 percent of all servers | More or larger servers. Fargate does not count |
| `<own servers>_full` | Above 100: copies wait and the group does not grow | Raise `max_size`. |
| `cluster_disk` | Above 85 percent on the data disks of all managed servers, only with `container_insights` | Raise `disk_size_gib` |
| `<daemon>_daemon_memory` | Above 90 percent | Raise `memory_mib` |

Errors and slow answers are numbers of the load balancer: use the alarms of `network/load-balancer`, also for `release.alarm_names`.

### Alerts

| Event | When |
| --- | --- |
| `release_failed` | A release failed. On by default |
| `start_failed` | AWS cannot start copies: no room, wrong settings, or they stop again and again. On by default |
| `release_started`, `release_done` | A release began or ended |
| `release_waiting`, `hook_failed` | A pause waits for you, or a hook failed |
| `copy_crashed` | A copy ended by itself or did not start |
| `spot_stopped` | AWS took a Spot copy back |
| `server_unhealthy`, `daemon_not_started`, `daemon_rollback` | Servers and daemons. On by default when you have them |

The topic must allow `events.amazonaws.com`. With `services` an alert has only events of these services.

### Lifecycle and Recreation

| Change | What happens |
| --- | --- |
| `application`, `environment`, `name` | **A new cluster and all apps new.** For a running system make a second call, move the users, then remove the first |
| The label of a service, `existing_cluster` | The service is new, the old one is deleted |
| `release.managed_by`, `run_on_every_server` | **The service is deleted and made again, with an outage.** For `managed_by` see [Releases](#releases) |
| `image`, size, containers, volumes | A new version. With `managed_by = "terraform"` it is released at once |
| `network`, `load_balancers`, `capacity`, `service_connect`, `release`, `shell_access` | In place, with new copies |
| `copies`, `scaling` | In place, without new copies |
| Taking the EBS volume away | **Not in place:** the provider does not tell AWS. Make a new service label, move the users and remove the old one |
| An own `role` or `execution_role` for a service that runs, or `logs.create = false` | **Outage.** The old role or log group is deleted at once, but the running copies still need it. With a pipeline this lasts until its next release. Make a new service label, move the users, then remove the old one |
| `managed_by = "pipeline"`: a secret or an EFS volume taken away | The right goes at once. First release a version without it, then remove it here |
| `managed_by = "pipeline"`: a new port or volume | First release a version that has it, then add it to `load_balancers` |
| `cluster`, `encryption`, `kms_key_arn` | In place. Counts for new copies |
| `managed_servers[*].spot`, `own_servers[*].auto_scaling_group_arn` | Refused at plan |
| A label of `managed_servers` or `own_servers` removed | AWS refuses while a service uses it: move the services in an earlier apply |
| `daemons` | New version, the servers are replaced step by step |

- In AWS a service cannot change `cluster`, `name`, `launch_type`, `scheduling_strategy` and `iam_role`. The table above has all inputs that touch them.
- **Old versions of a task definition stay in AWS**, also after a destroy. They cost nothing, and a way back needs them.
- Coming from an older version of this module: inputs and names are new. Make the new cluster beside the old one and move the users.

### If something fails

| You see | Reason | Do |
| --- | --- | --- |
| `CannotPullContainerError` | No way to ECR, or the repository of another account does not allow the role | NAT gateway or endpoints for `ecr.api`, `ecr.dkr`, `s3` and `logs`; allow `execution_role_arns` |
| `ResourceInitializationError` | A secret, its key or the log group cannot be reached | `secrets_kms_key_arns`, endpoints, key policy |
| No copy starts on Fargate, with a KMS error | Key policy | See [Key policy](#key-policy) |
| `exec format error` | Image and `architecture` do not match | Build the image for `arm64`, or set `x86_64` |
| The plan names the zone `use1-az3` and stops, or copies with an EBS volume do not start there | [Fargate has no ARM](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/ecs-arm64.html) and no EBS volumes there. Its letter, such as `us-east-1c`, differs in every account | Subnets in other zones of `us-east-1`, or `x86_64` |
| `Read-only file system` | The app writes outside its volumes | A volume and a mount for this folder |
| `Permission denied` in a mounted folder | The folder belongs to root, and the image runs as another user | Prepare the folder in the image, see [Volumes](#volumes) |
| Copies stop shortly after the start | The health check of the load balancer fails | Raise `health_check_grace_seconds`; look at path and security group |
| `You've reached the limit on the number of vCPUs` | New accounts have only 6 vCPUs on Fargate | Raise the quota |
| `is not associated with either productionListenerRule or testListenerRule` | The rule does not forward to both target groups | `forward_weights` with both, and `ecs_release = true` |
| `cannot be used as both production and test listener rules`, `Duplicate targetGroupArn` | The same rule or group twice | Two rules and two groups |
| Copies wait for a server, alarm `_full` | The group is at `max_size` | Raise it |
| "log group already exists" with `container_insights` | AWS made it before | Import it into `module.insights_log_group[0].aws_cloudwatch_log_group.this`, or delete it |
| The plan names `release.alarm_names` and stops | The last alarm was removed | See [What this module cannot set](#what-this-module-cannot-set) |

[Quotas](https://docs.aws.amazon.com/general/latest/gr/ecs-service.html): **6 vCPUs on Fargate and 6 on Fargate Spot in a new account, can be raised.** Fixed: 5,000 services in a cluster, 5,000 copies of a service, 10 containers in a copy, 5 target groups for a service, 300 services in a namespace, 20 capacity providers in a cluster (Fargate takes 2).

### Sandbox test

`tests/sandbox` makes a VPC, a key, a cluster and small apps on Fargate: a blue/green release with a pause, an EBS volume, a shell, a queue with 0 copies, and scaling with `only_add` and `forecast_lead_seconds`. Then a rolling release with `paused` scaling and a schedule with `start_time` and `end_time`. At last managed servers with a daemon that has `drop_capabilities`, `temp_folders`, `limits`, `stop_timeout_seconds` and `restart`, and an empty group of own servers for a service with `placement`. This service has 0 copies, so no own server starts. A person runs it, only in `us-east-1`, because the zones are in the file. Old task definitions, the service-linked roles, a key that is waiting for deletion, and perhaps the log group of Container Insights stay. It does not test: load balancers, VPC Lattice, a pipeline, and copies that run on own servers. So it shows that AWS takes the rules of `placement`, but not where the copies land. A schedule must start in the future: change the years in the file after 2039.

### AWS references

[Releases](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/deployment-type-blue-green.html), [canary](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/canary-deployment.html), [linear](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/deployment-type-linear.html), [hooks](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/deployment-lifecycle-hooks.html), [scaling](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/service-auto-scaling.html), [requests and blue/green](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/service-autoscaling-targettracking.html), [scaling by queue](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/service-autoscaling-queue.html), [forecast](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/predictive-auto-scaling.html), [roles for load balancers](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/AmazonECSInfrastructureRolePolicyForLoadBalancers.html), [EBS volumes](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/ebs-volumes.html), [shell](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/ecs-exec.html), [zones](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/service-rebalancing.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. Checked on 2026-12-25: the module uses nothing that is deprecated in the provider or on the AWS lists of retired services.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf). Start small and on ARM: apps on Fargate with the default size and `arm64`, own servers with `t4g.small`. Images must be built for ARM64, or set `architecture = "x86_64"`.

- `ecs` makes the cluster with managed and own servers, an agent on each managed server, and four services: a website with canary releases behind a load balancer, a worker that a queue starts and stops, an API on managed servers that a pipeline releases, and reports packed on own servers.
- `partner_apps` adds the app of another team to this cluster with `existing_cluster`. Its logs use the key of AWS.

The certificate, the secret, the namespace, the function and the Auto Scaling group exist already.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. A change makes everything new. | `string` | **Required** | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Only a label. | `string` | **Required** | Yes |
| `name` | Last part of every name, also of the cluster. | `string` | **Required** | Yes |
| `tags` | More tags, at most 46, also for servers, copies and disks. | `map(string)` | `{}` | No |
| `network` | `{ subnet_ids, security_group_ids, one_zone = false }` for all services. Each can have its own. | `object({...})` | `null` | No |
| `encryption` | `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your key, not multi-Region. Required with `customer_key`. | `string` | `null` | No |
| `permissions_boundary_arn` | Boundary for all roles of the module. | `string` | `null` | No |
| `services` | The apps, by your own label. See [Service fields](#service-fields). | `map(object({...}))` | `{}` | No |
| `cluster` | `{ default_capacity = { fargate = { weight = 1, base = 0 } }, container_insights = "off", shell_logs = false, log_retention_in_days = 3, namespace = { arn } }`. `container_insights` is `off`, `basic` or `enhanced` (paid). | `object({...})` | `{}` | No |
| `existing_cluster` | `{ arn }` of a cluster of this account and Region, in place of a new one. | `object({ arn })` | `null` | No |
| `cluster_details` | Only with `existing_cluster`: the output `cluster_details` of the call that made the cluster. | `object({...})` | `{}` | No |
| `managed_servers` | Servers that AWS looks after, by label: `{ subnet_ids, security_group_ids, spot = false, vcpus = { min, max }, memory_gib = { min, max }, gpus = { min, max }, instance_types = [], disk_size_gib = 30, idle_seconds, detailed_monitoring = false, one_zone = false, public_ips = false }`. | `map(object({...}))` | `{}` | No |
| `managed_server_roles` | `{ infrastructure_role = { arn }, infrastructure_policy_arns = [], server_role = { arn }, server_policy_arns = [] }`. | `object({...})` | `{}` | No |
| `own_servers` | Your EC2 servers, by label: `{ auto_scaling_group_arn, target_percent = 100, warmup_seconds = 300, protect = false }`. | `map(object({...}))` | `{}` | No |
| `daemons` | Agents on every managed server, by label: `{ image, servers, vcpus = 0.25, memory_mib = 512, command = [], environment_variables = {}, secrets = {}, secrets_kms_key_arns = [], health_check = { command, interval_seconds = 30, timeout_seconds = 5, retries = 3, start_period_seconds = 30 }, user, read_only = true, privileged = false, capabilities = [], drop_capabilities = [], temp_folders = { <path> = <MiB> }, limits = { <name> = { soft, hard } }, stop_timeout_seconds, restart = { after_seconds = 300, ignored_exit_codes = [] }, host_folders = { <name> = { host_path, path, read_only = true } }, drain_percent = 25, wait_minutes = 0, alarm_names = [], managed_policy_arns = [], inline_policies = {}, role = { arn }, execution_role = { arn }, execution_policy_arns = [], logs = { create = true, retention_in_days = 3 } }`. | `map(object({...}))` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events, services, enabled = true }`. See [Alerts](#alerts). | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the cluster, the same as its ARN. | No |
| `arn` | ARN of the cluster, for `existing_cluster.arn` of a second call. | No |
| `name` | Name of the cluster, for `user_data` of `compute/ec2` and your pipeline. | No |
| `cluster_details` | For `cluster_details` of a second call. | No |
| `infrastructure_role_arn` | Role that starts managed servers, for the key policy of the default EBS key. | No |
| `daemon_role_arns` | Label to the role of the daemon, for policies of buckets, queues and keys. | No |
| `service_arns` | Service to ARN, for policies, such as `ecs:ExecuteCommand` of the people who may open a shell. | No |
| `service_names` | Service to its name in AWS, for your pipeline and `observability/cloudwatch/dashboard`. Also the name of its task definition. | No |
| `task_definition_arns` | Service to the version that Terraform made last, for `integration/eventbridge/scheduler`. | No |
| `role_arns` | Service to the role of its code, for policies of `storage/s3`, `integration/sqs` and `security/kms`. | No |
| `execution_role_arns` | Service to the role that starts it, for policies of `compute/ecr` in other accounts. | No |
| `release_role_arns` | Service to the role that ECS uses for volumes, rules and hooks. Only services that need one. | No |
| `deployer_role_arns` | Service to the role for its pipeline. | No |
| `log_group_names` | Service to its log group, for `observability/cloudwatch/export`. | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm. | No |
