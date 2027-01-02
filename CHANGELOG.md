# Changelog

All notable changes to this project will be documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and
this project follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [4.0.2] - 2027-01-02

### Security

- `ai/agentcore/agent`: the role of a harness had `logs:PutResourcePolicy` on `*`, so it could change who writes into any log group of the account. Now it has
  it for its own log group only, as the role of a runtime. The next plan changes only the policy of the role.

## [4.0.1] - 2027-01-01

### Fixed

- `hosting/amplify`: an app with `custom_headers` could not be created, and its headers could not be changed: `Invalid spec, top level must be key value
  pairs`. The module sends them with `customHeaders` at the top again, and a plan without a change stays empty. The first apply after the update sends the
  headers of an existing app once more.

## [4.0.0] - 2026-12-31

All AWS modules are written again to the [module standard](docs/module-standard/README.md). **Almost every input and output has
changed, and AWS builds many resources again.** Read the README of a module before you move to this version. The
[module index](modules/aws/README.md) lists all modules, and the README of each group says what they do.

### Changed

- `environment` also takes `sandbox`, `test`, `qa`, `uat` and `preprod` in every AWS module.
- `blueprints/`: whole projects with values for dev, uat, preprod and prod: `web-app`, `serverless-api`, `worker`, `data-lake`, `ai-agent`, and `account` for what an
  AWS account needs once. `blueprints/new.py` makes a project from one of them.
- High availability and extra speed are off in every environment of the blueprints, also in prod, and in "Values by environment" of the modules: one copy, one
  instance, one NAT gateway, private endpoints in one zone and small sizes. `env.hcl` and the README of each blueprint say how to turn them on.
- **Breaking:** high availability is off by default in these modules too: `database/dax` makes one node (`node_count`, not 3), `database/documentdb` and
  `database/neptune` one instance (`instances`, not two), `database/memorydb` no replica (`replicas`, not 1), and `network/client-vpn` takes one subnet, or one
  zone of a transit gateway. The README of each says what happens when the only copy fails, and which value turns high availability on.
- **Breaking:** cheaper defaults: `compute/ecs` (`services[*].copies.min`), `compute/eks` (`node_groups[*].min_size`) and `compute/ec2` (`group.min_size`) start
  one, not two. A node disk of `compute/eks` is 20 GiB, not 50 (Windows stays 50), and the disk of a managed server of `compute/ecs` 30 GiB, not 80. `network/cloudfront` takes `edge_locations = "cheapest"`, not `"all"`:
  `static_ips` needs `"all"` set. The README of each says what happens when the only copy fails, and which value turns high availability on.
- **Breaking:** the databases and the search start with one copy and the smallest size too: `database/rds/instance` has `multi_az = false`, `database/rds/aurora`
  one instance, `database/elasticache` no replica (`replicas`) and one Memcached node, and `analytics/opensearch/domain` one data node in one zone
  (`data_nodes.count`, and `public_access.zones` 1, not 3) with a 10 GiB disk, not 50, and coordinator nodes of `m7g.medium.search`. The README of each says
  what happens when the only copy fails, and which value turns high availability on.
- **Breaking:** `compute/batch` starts on ARM with the smallest size: a job has `architecture = "arm64"` on Fargate (build the images for ARM, or set `x86_64`),
  0.25 vCPU (1 on `ec2`) and 512 MiB, not 1 and 2048, and servers take `instance_types = ["default_arm64"]` (`["default_x86_64"]` for Intel). The disk of an
  `eks` server is 20 GiB, not 30, and `gpu = true` needs `instance_types` with GPUs.
- **Breaking:** more cheaper defaults: `analytics/kinesis` has 1 provisioned shard, not `on_demand`, and refuses more until you add shards;
  `integration/ses/receiving` needs `connection.type`; `analytics/glue` jobs take 2 workers, not 5, and a streaming job `G.025X`; `analytics/redshift` starts at
  4 RPU where AWS offers it, and 8 elsewhere; canaries of `cloudwatch/website-monitoring` run every 15 minutes, not 5, and their alarm follows.
- Other accounts, Regions and organizations: `cross-account-observability` takes logs of other accounts and organizations (`log_receivers`) and copies the logs of an
  organization (`central_logs`), `cloudwatch/export` delivers logs between accounts, `vpc-endpoint` reaches OpenSearch and Redshift of other accounts,
  `load-balancer` lets a Global Accelerator of another account in, `detective` accepts an invitation, and `iam/role` limits a service to organizations.
- **Breaking:** `organization_id` is now `organization_ids` in `vpc-endpoint`, `vpc-lattice` (`access`) and `api-gateway/rest` (`access`), and `pull_from_organization_ids` in `ecr`.
- A project from "I am building this": the skill `aws-tf-module-consumer` in [`ai-skills`](https://github.com/grootan-devops/ai-skills/tree/main/aws-tf-module-consumer)
  makes it and looks after it, only with modules of this repository. It reads the facts from here.
- [`docs/change-a-project.md`](docs/change-a-project.md): how to add or take away a module, add an environment, check a project and
  prepare the first start.
- `modules/aws/catalog.json` starts with a `schema` number, `1`. It is raised when a tool that reads the file would break, see
  [testing](docs/testing.md#the-data-file-for-tools).
- `blueprints/blank`: an empty start with keys, alarms, states and environments, for a system that no blueprint fits.
- `blueprints/online-shop`: a whole company in AWS as one example, with 67 modules in 12 layers: a shop on EKS behind CloudFront, events, functions, APIs, an
  assistant, search, nightly reports with Lake Formation and Redshift, a VPN and DNS to a warehouse, and monitoring. Each layer can be taken away.
- `blueprints/many-accounts`: five accounts and two Regions that work together, with all 14 modules that connect accounts, networks and Regions. A folder in `envs/` is one account in one
  Region with its own `layers`. `blueprints/new.py` takes `--second-region` for it.
- `blueprints/project/root.hcl`: `deploy_role_arn` in `env.hcl` takes a role in another account, and `second_region` in `project.hcl` gives each stack the provider `aws.second`.
- The checks take every AWS login out of their environment and send calls to a closed door on the own computer, so that a missing mock can never reach an account.
- `blueprints/account`: `watch` also takes `detective` and `macie`, `uses` turns on Resource Explorer and the settings for SES, CloudWatch traces, Bedrock and zone shifts, and
  `lake_admin_arns` lets Lake Formation guard the tables. `blueprints/new.py` also lists roles, images and the model to look at.
- `tests/verify_blueprints.py` also finds a role that sends or reads encrypted data without a key, and an encrypted log group that the key of its layer does not allow. It works on layers
  side by side, and names settings and invented outputs that no layer uses any more.
- A blueprint has only Terraform, its wiring and its values, and no programs and no tests. Its README says what your programs get and must do. The answers of AWS for the check are in
  `tests/blueprints/`.
- `make verify CHANGED=origin/main` checks only what differs from `main`, and every module and blueprint that uses it. A pull request does the same, and checks
  everything after a change in `tests/`. The gate keeps the providers in `~/.cache/terraform-modules-gate`.
- `blueprints/new.py add` adds an environment to a project. `tests/verify_blueprints.py --project` refuses resources that are not from our modules, and `--report` writes what each
  environment gets and what each role may do.
- **An audit of all 125 modules**, each against the AWS documentation: every connection between modules, every right in 6,600 policy statements, every alarm and alert, and what happens when a setting goes. What it found is fixed:
  - **A new project can be planned in one go.** 25 modules asked for an ARN or ID that did not exist yet. New forms: `compute/ecs` `existing_cluster = { arn }` in place of `cluster_arn`, `network/cloudfront` `logs.bucket = { arn, prefix }`,
    `origins[*].vpc_origin = { id, account_id }`, `client_certificates.trust_store = { id }` and `static_ips.existing = { id }`, `compute/ec2` `single.elastic_ip.existing = { allocation_id }`, `security/detective` `accept_invitation_from = { graph_arn }`,
    `security/security-lake` `notification = { https = { endpoint, method } }`, `analytics/pipeline` `redshift.secret = { arn }`, `observability/cloudwatch/network-monitoring` `flow_scope.existing = { arn }`, `account-settings/ecr` `ignore_pulls_by` with labels, and `network/vpc-endpoint` `opensearch_endpoints[*].kind`.
    The gate now tests each example with IDs and ARNs that are made in the same apply.
  - **Settings that did not turn off again:** `network/cloudfront` (`rollout`, `key_groups`, `grpc`, own policies and keys), `network/load-balancer` (mutual TLS, `sticky`, `minimum_healthy`), `network/vpc` (exclusions, endpoint policies, addresses of
    the NAT gateway), `analytics/opensearch/domain` (`coordinator_nodes.enabled`).
  - **Rights:** `security/iam/role` for S3 Access Grants with people of the directory, `integration/appsync/*` for tables and guardrails with your key (`dynamodb.kms_key_arn`, `bedrock.guardrail_kms_key_arn`), `compute/lambda` (`file_system.bucket_kms_key_arn`),
    `observability/cloudwatch/log-group` lets CloudWatch call a function (`subscription_filters[*].function`), `security/config` for rules of the organization, `security/cloudtrail` for a trail of the delegated administrator, `analytics/glue` for crawlers with a queue.
  - **Alarms and alerts that never came:** `security/cloudtrail` hears a sign-in as root in the three Regions where AWS records it (`alert_regions`), `analytics/glue` (`batch_time`), `analytics/opensearch/ingestion` (`refused_senders`), `compute/eks` (`waiting_pods`),
    `network/load-balancer` (`no_healthy_target` without any target), `security/guardduty` (new event `scan_stopped`), `integration/sns` takes the configuration set of SES as a publisher.
  - **Backups:** `storage/backup` `air_gapped` makes a real second backup, and `reports_role_arn` lets the reports into a bucket.
  - `compute/lambda`: a release by a pipeline no longer brings the first code back. `network/waf` protects Amplify apps with `scope = "cloudfront"`. `observability/cloudwatch/cross-account-observability` takes a stream in another Region.
  - **READMEs that led to an error:** who calls a function gets `alias_arn`, zero-ETL from Aurora and RDS, proxies with secrets of your own key, log buckets with `ready`, and names for CloudFront origins.
- **A second round of the audit** read each module to the last line, with every input, README, example and sandbox test, and compared limits, prices and events with AWS. About 300 findings are fixed. The most important:
  - **Things that did not work:** `analytics/opensearch/ingestion` read nothing from Kinesis without `fan_out`, and read files from S3 several times. A search over `connections` of `analytics/opensearch/domain` was refused. `analytics/glue` started
    jobs of a trigger by hand in the apply, and its memory alarm never rang. `account-settings/backup` failed in a Region that lacks a service: `services = { DSQL = null }` leaves one out. `security/cognito` could not plan with only `blocked_ip_ranges`
    or only `trusted_ip_ranges`. A changed `scope` in `management/resource-explorer` did nothing. `compute/eks` had no right for Windows nodes. A replaced log source blocked its delivery in six modules.
  - **Changes that lost something without a word:** a changed `lifecycle_hooks` in `compute/ec2` deleted the Auto Scaling group. `observability/cloudwatch/log-group` refuses `skip_destroy` together with `log_streams`, whose logs went anyway. `analytics/glue`
    refuses two Iceberg tables in one folder. With `durable`, `async.on_failure` of `compute/lambda` is now the dead-letter queue, because AWS sends nothing to a destination there.
  - **READMEs now say:** ECR reads no secret with your own key, `central_logs` copies masked data unmasked, a guardrail does not count for the endpoint `bedrock-mantle`, Macie reads samples of files by itself, a detached data disk leaves the server stopped,
    and what costs money by the hour or month in each module.
  - **Rules like AWS:** wider where AWS allows more, such as tag keys with spaces and `@`, `.jar` files, a bucket as `on_failure` of streams, `/` as the path of an access point, and 100 steps in a log pipeline. Stricter only where AWS always refuses, such as five
    values in a rule of a load balancer, four rate limits in `network/waf`, `iops` and `throughput` of disks, HTTP/3 with `client_certificates`, and environment variables above 4 KB in `ai/agentcore/agent`.
  - **Before you update from a preview of 4.0.0:** `compute/lambda` with `capacity_provider.create` makes the log group `/aws/lambda/capacity-provider/<name>` itself: import the old one first. Policies of `ai/agentcore/gateway` get the name of the gateway and are
    made again once. Tags of the call are no longer on backups of `storage/backup`, only the governance tags and `schedules[*].tags`.
  - **The gate finds more:** a field that an input does not have, which Terraform drops without a message, also in a project (`--project`), and a rehearsal of each sandbox test with mock answers.
- `storage/s3/standard`: `files` uploads small files of the infrastructure, such as rules, settings or skills, and the output `file_versions` names their versions. `database/dynamodb`: `items` writes a few important
  items, such as a mapping, from plain JSON.
- Blueprints now use all 125 AWS modules. New: `mobile-app` (Amplify, GraphQL, Aurora DSQL), `databases` (eight private databases to pick from) and `document-inbox` (documents by mail, opened in isolation). `account` has settings
  for ECS and SMS, users for programs outside AWS and license counters, and `central-firewall` copies traffic for an inspection tool.
- **Every argument of the AWS provider is used, or its README says why not**, and every example shows every input of its module. `tests/arguments.py` checks both. New optional settings came with it, and without them everything stays as it was. The
  biggest groups: servers and Auto Scaling in `compute/ec2`, node groups in `compute/eks`, fields and paths of rules in `network/waf`, schedules with start and end, waits after scaling, and `except_tags` in `storage/backup`.
- `network/waf`: `anti_ddos` with the challenge sends the list of exempt paths that AWS requires. Without it AWS would probably have refused the web ACL.
- **Before you update:** `network/vpc` always sends the DNS name settings of a subnet, and `compute/ec2` the stop protection of a single server, so settings made by hand there are put back. `storage/backup` refuses more than 30 `arns` in a restore test.
- **Found by plans against a real account:** a first apply of `compute/ecs` with blue/green, canary or linear releases failed when the load balancer is in the same project, because a timeout depended on an ARN that did not exist yet.
  In `blueprints/many-accounts` the layer `base` takes `shared_apps = { arn }`. All examples were planned with a real login, and each blueprint as one chain from the first layer to the last. Nothing was applied.
- **The sandbox tests use the new settings**, or the README of the module names the ones that a sandbox cannot try, with the reason. No sandbox test has run in AWS yet.
- `database/elasticache` and `database/rds/aurora` now really wait 600 and 300 seconds after each automatic scaling, as their READMEs say. The provider sent 0 for a missing value, so nodes and readers could come and go all the time.
- `compute/eks`: nested virtualization also on the newer lists of AWS, such as `m7i` and `x8i`, and `wait_minutes` of a repair rule only from 10 to 120 in steps of 10. `ai/agentcore/agent`: `gateway.oauth_clients` takes
  `client_authentication`, and `service_name` is checked like AWS does.
- `integration/ses/receiving`: new output `rule_set_arn`.
- **Found by moving a real project to the modules:** `compute/lambda` takes `code.file_hash` for a zip that Terraform makes itself, because the plan failed when the zip has an ARN in it that is only known after
  the apply. `integration/eventbridge/scheduler` keeps `<aws.scheduler.scheduled-time>` and the other placeholders of AWS readable inside `jsonencode`, which wrote them as `\u003c...`. `ai/agentcore/agent` takes
  `inline_policies` like `compute/lambda`, `memory.messages` for how many messages a harness gets, and `evaluation.online.service_name` to score traces that your own app writes. The README of
  `integration/step-functions` says that events have no input and output with your own key.
- **Point-in-time recovery is on by default** for every service where Terraform can set it, also in dev, which only keeps fewer days. `storage/backup`: `include_s3` turns on continuous backups of buckets, and `restore_tests` also use
  them. Only Aurora DSQL still needs one command after the first apply, see its README.
- `ai/agentcore/agent`: **memory for several agents.** Many agents share one memory (`memory.existing`, `memory.shared_with`), a runtime uses many (`memories`), and rights can be limited to `actor_ids` and `namespaces`. A harness searches all
  strategies of its memory, with `top_k` and `relevance_score` for each. For that the module makes the harness with Cloud Control. `memory.search` and `memory.existing.search` are gone.
- **New features through Cloud Control**, all off by default: `security/guardduty` `trusted_entity_lists` and `threat_entity_lists` with domain names (`threat_lists` is now `threat_ip_lists`), `security/inspector` `cis_scans`, and
  `security/acm` `acme`, so that servers get and renew certificates by themselves, `compute/ec2` `maintenance_times`, `account-settings/ecr` `signing`,
  `network/route53/zone` `records[*].protected` and health checks of private addresses, `integration/ses/receiving` `address_lists`,
  `storage/backup` `legal_holds`, `observability/cloudwatch/alarm` `log_alarms`, `observability/cloudwatch/log-group` `scheduled_queries`, `analytics/opensearch/serverless` `indexes` (also the vector index of a knowledge base), `database/keyspaces` `types`, and `analytics/glue` `zero_etl` with `zero_etl` in `account-settings/data-catalog`. The certificate of `security/acm` has a new address in the state, `aws_acm_certificate.this[0]`.
- `database/dynamodb`: a policy statement with `dynamodb:DescribeExport` uses the resource `*`, as AWS documents. Before, zero-ETL could not read its export. `database/rds/instance` and `database/rds/aurora` have the steps of a
  blue/green update in their READMEs.
- **Alarms with unclear names are checked**, about 25 of them. Two would probably never have rung: the alarms of `network/vpc-lattice` now cover all zones (`server_errors` and `latency` in place of `error_rate` and
  `latency_p99`), and the rollback alert of `management/appconfig` uses the event name of AWS. `database/documentdb` has one `capacity` alarm for each serverless instance, and `node_missing` of
  `analytics/opensearch/domain` no longer counts coordinator nodes, because it could have rung for ever.
- The module standard and its skill `aws-module-standard` have the rules for gaps of the provider (Cloud Control, no `awscc`), proof of alarm names, point-in-time recovery in every environment, plans against a real account, and where a change is written down.
- `ai/agentcore/gateway`: a gateway with your own key can be created. The role allowed the key only with the conditions that AWS documents, but AWS sends others when it creates a gateway. The module also
  waits 30 seconds after each change of the rights of its role, and 15 minutes for a policy. It now also needs the provider `hashicorp/time >= 0.14.2`: run `terraform init` and commit the lock file.
- `ai/agentcore/agent`: waits 30 seconds after each change of the rights of its role, so the first apply does not end with `Role validation failed`. It needs `hashicorp/time` too.
- `security/kms`: the new input `aws_services` allows AWS services by name, such as `["sns", "events", "logs"]`, with optional actions, resources and conditions, and `*` where you want it. Without conditions it does not
  limit the account.
- `modules/aws/README.md` lists what only Cloud Control and `awscc` can set, compared with the schemas of AWS. `observability/cloudwatch/cross-account-observability` says how to keep private data out of the central logs.
- `modules/aws/catalog.json` also has the AWS service and the resources of each module, and the services that have no module on purpose.
- `storage/s3/standard`: new outputs `reader_policy_json` and `writer_policy_json`.
- `network/waf`: `upload_paths` names the paths that may take files and bodies above 8 KB. They stay blocked everywhere else.
- `analytics/glue`: `linked_databases` makes tables of another account or Region usable like your own.
- `compute/lambda`: `function_name` sets an own name, for services that want a fixed start, such as the connection check of `network/client-vpn`.
- `security/cognito`: a second factor at the login is optional by default. `sign_in = { mfa = "required" }` makes it a must. New output `alarm_arns`.
- `compute/ecs`: volumes with `s3_files` from `storage/s3/files`, and an error at plan for ARM containers in the zone `use1-az3`, where Fargate has none.
- `modules/aws/catalog.json`: inputs, outputs and connections of every AWS module in one file, for tools and AI. The README of a module gets "At a glance", "Connects to", "Used by" and "Values by environment". The gate plans each module with the values of every environment.
- One example for each AWS module, `examples/main.tf`, in place of `minimal` and `complete`. The READMEs link to it and no longer repeat it. The gate applies it with mock answers.
- Each group of modules has a README. `docs/AWS.md` is gone: what it said is in the READMEs of the modules and groups.
- The guides use the lock file of S3 in place of a DynamoDB table.
- `blueprints/central-firewall`: one AWS Network Firewall for the traffic of all VPCs, before an example of `network/transit-gateway/hub`.
- **Breaking:** all AWS modules need Terraform `>= 1.17.0` and the provider `hashicorp/aws >= 6.75.0`.
- **Breaking:** encryption is on by default with a KMS key of yours. `encryption = "aws_key"` uses the key of AWS.
- **Breaking:** `network/vpc` is new from scratch. Every subnet range is written by hand, tiers have free names, NAT always has fixed
  IP addresses, network ACLs allow everything until you write rules, and flow logs are kept for 3 days.
- **Breaking:** `security/kms` has new inputs and outputs, and creates replica keys in other Regions itself.
- **Breaking:** `storage/amplify` is now `hosting/amplify`, and only hosts static websites. Your CI/CD uploads the files.
- **Breaking:** `storage/s3` is now `storage/s3/standard`, new from scratch. A bucket gets a name that only your account can use, keeps old versions for 30 days and
  is private. **Moving to this version creates new, empty buckets.** Copy your files first, or stay on the old version.
- **Breaking:** `security/secrets-manager` never takes a value any more. It creates the secret, you store the value. Values that AWS already has
  stay. New: access for other accounts, copies in other Regions, and alerts. See "Move from 3.1.0" in its README.
- **Breaking:** `security/cognito` is new from scratch, on the free plan `essentials`. The paid `plus` is a choice. New: Google, Apple, OIDC and SAML,
  the new sign-in page, APIs, users, threat protection, alarms and alerts. No secret is in the state, so clients with a secret get a new ID.
  See "Move from 3.1.0" in its README.
- **Breaking:** `integration/sqs` is new from scratch. One call makes a queue and its dead-letter queue. Messages can have 1 MiB, and long polling is on.
- **Breaking:** `integration/eventbridge` is now `eventbridge/rules` (events of AWS services), `event-bus` (the new bus for your own events), `scheduler` and
  `pipe`. Rules get new names, so they are made again.
- **Breaking:** `integration/api-gateway` is now `api-gateway/rest`, new from scratch, and `api-gateway/http` for HTTP and WebSocket. Every route says who may call it.
  A REST API is private by default; `endpoint.type = "REGIONAL"` puts it on the internet. Logs, X-Ray and the request limit are off by default.
- **Breaking:** `integration/step-functions` is new from scratch. `lambda_function_arns` is now `access.functions`, and logs have a new log group.
- **Breaking:** `database/dynamodb` is new from scratch. A table keeps its data when its name and keys stay the same, but nearly all inputs have new names.
  New: auto scaling, strong consistency over Regions, access for other accounts, import from S3, restore, alarms and alerts. See "Move from 3.1.0" in its README.
- **Breaking:** `database/rds/postgres` is now `database/rds/instance`, new from scratch, for every engine of RDS. The password comes from a secret of yours and is no
  longer in the state. See "Move from 3.1.0" in its README for how a running database stays.
- **Breaking:** `database/rds/proxy` is new from scratch, also for MySQL, MariaDB, SQL Server and Aurora. Login with IAM is on by default. The proxy itself stays.
- **Breaking:** `database/elasticache/valkey` is now `database/elasticache` with `type = "cluster"`, with Redis OSS and Memcached, users, auto scaling and copies in other Regions.
  Apps must log in now. A running cache can stay, see its README.
- **Breaking:** `network/alb` is now `network/load-balancer`, new from scratch. One module makes every kind: `type` is `application`, `network` or `gateway`. It is private and
  protected against deletion by default. **AWS makes a new load balancer with a new DNS name.** Build the new one first, then change DNS.
- **Breaking:** `network/cloudfront` is new from scratch: private origins, functions, own policies, many customers in one setup, and a test copy. The inputs have new names. Without `logs` nothing is written.
- **Breaking:** `storage/efs` is new from scratch. Give it your security groups. Access without TLS is refused, and root of a client counts as nobody until you allow it.
- **Breaking:** `compute/ec2` is new from scratch: `single` is one server without a template, with a fixed address, data disks that stay and a schedule, and `group` is an Auto Scaling group
  with scaling, forecast, lifecycle hooks and rolling updates. Give it your security groups. Backups come from an existing plan. AWS makes the servers again.
- **Breaking:** `compute/eks` is new from scratch and replaces `compute/eks/cluster` and `compute/eks/node_group`. One call makes the cluster, the node groups, the add-ons and the access. The API is private,
  each add-on and app has its own role, and nobody gets hidden admin rights. **A running cluster cannot move to it.**
- **Breaking:** `compute/ecs` is new from scratch. One call makes the cluster and all apps in `services`, on Fargate, Spot, managed servers or own EC2 servers. Each app has its own roles, scaling by CPU, memory, requests, queue, forecast
  and schedule, and rolling, blue/green, canary or linear releases. The module makes no security group any more. **Build the new cluster beside the old one** and move the users.
- `network/vpc`: `gateway_endpoints.s3express`, the free path to S3 Express buckets. Off by default.
- `storage/s3/express`: new module for S3 Express One Zone, a very fast bucket in one zone, with access points, clean-up, lists and alarms. A new name, zone or key fails at plan, because the files would be lost.
- `storage/s3/multi-region-access-point`: new module for one address over buckets in several Regions, with failover, rights for other accounts and access only from your VPCs. The copies come from `replication` of `storage/s3/standard`.
- `network/route53/profile`: new module for Route 53 Profiles, one set of DNS settings (private zones, Resolver rules, DNS Firewall, endpoints, query logs) for many VPCs and accounts. It has a high fixed price per hour.
- S3 Access Grants: `access_grants` in `account-settings/s3` makes the instance of a Region, and `access_grants` in `storage/s3/standard` gives folders to roles and to people and groups of the company directory. Both are off by default. `security/iam/role` trusts the service with `sts:SetSourceIdentity`, which it needs.
- `storage/s3/files`: new module for S3 Files, a bucket as a file system, with its role, entrances, access points, rights and alarms. `compute/lambda` can mount it.
- `account-settings/ecs`: new module for the ECS defaults of an account and Region. Nothing changes until an input is set.
- `network/load-balancer`: `ecs_release` on a rule or listener, so that Terraform leaves the traffic to a release of ECS, and the output `listener_rule_arns`.
- `security/kms`: `grant_operations` in `service_principals`, for the key policy that Fargate needs.
- Alerts for only one event work now in `account-settings/ecr`, `compute/ecr`, `database/{dynamodb,keyspaces,memorydb}`, `network/arc`, `security/{cloudtrail,config,guardduty,secrets-manager}`, `security/ssm/{node-management,parameter-store}` and
  `storage/backup`. EventBridge ignores `$or` with one entry, so these alerts never came.
- **Breaking:** `compute/lambda` is new from scratch. Your pipeline releases the code and moves the alias, or Terraform does with `code.managed_by = "terraform"`. The role gets only the rights that the inputs need. New: Kafka, MQ and DocumentDB as sources, durable runs, layers, S3 Files, managed servers, warm copies that scale by load or time, a role for the pipeline and alarms. `arm64` is the default. Security groups are only taken by ID.
- **Breaking:** `analytics/glue` is new from scratch. Every job and crawler has its own role with only the data that you name, also for bronze, silver and gold in S3 Tables. New: tables with clean-up, quality rules, triggers, workflows, schemas, streaming jobs, alarms and alerts. Encryption of the catalog moved to `account-settings/data-catalog`. Jobs, crawlers and connections are made again. **Databases are made again too, unless you set `databases[*].name` to the old name and import them.**
- **Breaking:** `analytics/redshift` is new from scratch. One module makes both kinds: `type` is `serverless` (default) or `cluster`, with nodes that you choose. The main password comes from a secret of yours. New: usage limits, a role with only the data that you name, zero-ETL, datashares, private entrances, snapshots, pause and resume, alarms and alerts. All inputs and outputs have new names. **Make a snapshot before you move a running warehouse, or Terraform deletes it with its data.**
- **Breaking:** `analytics/opensearch/serverless` is new from scratch. `collection.type` is now `type` with `search`, `time_series` or `vector`, `collection_group` is `capacity` and `existing_group`, `network` has `public` and `bedrock`, and `data_plane_policy_json` is `user_policy_json`. The limit is 8 compute units each by default, not 96. A changed name, type, key or group stops the plan. Moving a collection that exists was not tested: copy its data first.
- `analytics/opensearch/ingestion`: new module that collects records from apps, OpenTelemetry, S3, Kinesis, DynamoDB and Kafka, changes them and loads them into OpenSearch and S3. It costs money by the hour, also without records.
- **Breaking:** `analytics/opensearch/domain` is new from scratch, only for OpenSearch 3.x. All inputs and outputs have new names. Give it your security groups and `admin_role_arn`; a master user with a password is gone. New: coordinator, warm and cold nodes, JWT, IAM Identity Center, dictionaries and plugins, entrances for other VPCs and accounts, connections between domains, alarms and alerts. A new name, key or network is refused at plan, because AWS would delete the data. To keep a running domain, set `domain_name` to its name and keep its key and network.
- **Breaking:** `analytics/firehose` is new from scratch. `bucket` is always needed, and `destination` takes one of `s3`, `iceberg`, `redshift`, `opensearch`, `opensearch_serverless`, `splunk` and `https`. New: Iceberg tables in S3 Tables and Glue, Kafka as the source, folders by a field, own stream names and a copy of the original records. The error log is off by default. The name of the role changes, so streams to OpenSearch are made again: stop the senders and let the buffer empty first.
- **Breaking:** `analytics/kinesis` is new from scratch. `producer_role_arns` and `consumer_role_arns` are now `allow`, also for other accounts, and `consumers[*].role_arns` is `principal_arns`. `consumer_policy_json` is now `reader_policy_json`, and `consumer_efo_policy_json` is `consumer_policy_jsons`; `stream_arn` and `kms_key_arn` are gone. New: longer retention, warm throughput, the key of AWS and alarms for full shards. A stream with the same name stays; a new name stops the plan.
- **Breaking:** `analytics/lake-formation` is new from scratch. Grants in plain words for databases, tables, columns, rows and tags, also on S3 Tables, for roles, groups of IAM Identity Center and other accounts. Folders are registered in hybrid mode by default, with a role of the module. Admins, default rights and encryption of the catalog moved to `account-settings/data-catalog`. All grants and locations are made again.
- **Breaking:** `analytics/athena` is new from scratch. Results stay with AWS for 24 hours without a bucket, or go to your bucket with `results`. Each query stops at 100 GB (`max_scan_gb`). New: saved queries, prepared statements, policies for users and writers, S3 Tables, Identity Center, own computers, alarms and alerts. All inputs and outputs have new names.
- `analytics/pipeline`: new module that puts Lambda, Glue, Athena, Redshift, Batch, ECS, APIs, messages, approvals and any other AWS service together to one pipeline with stages, triggers, conditions, lists, retries and a query section. It makes no function, job or table.
- `account-settings/data-catalog`: new module for the settings of the Glue Data Catalog and Lake Formation that exist once per account and Region: encryption, admins, the default for new tables, IAM Identity Center and sharing. `analytics/glue` and `analytics/lake-formation` no longer set them.
- **Breaking:** `compute/batch` is new from scratch. All inputs and outputs changed. It runs jobs on Fargate, EC2 or an EKS cluster, with schedules, events, fair sharing, alarms and alerts. Every resource is made again and waiting jobs are lost, so let the queues run empty first.
- `compute/lambda`: `release` moves the calls to a new version step by step (canary, linear or blue/green) with CodeDeploy, and back when it fails. Off by default.
- `compute/lambda-web`: new module for web apps and APIs on Lambda Web Functions, with releases, split traffic, IAM or public endpoints, a way into the VPC, logs and alarms.
- `compute/lambda-microvm`: new module with the image, roles, network connector and limited policy for apps that start Lambda MicroVMs on demand.
- **Breaking:** `network/waf` is new from scratch. Three free rule sets of AWS block by default. `association_arns` is a map, and your own rules are in one rule group. The web ACL is made again.
- **Breaking:** `database/documentdb` is new from scratch: serverless, copies in other Regions, restore, clones and alerts. The password comes from a secret of yours. The default is one instance, not three, and new collections are compressed, also on 5.0.
- **Breaking:** the database modules create no security group any more. Give them yours in `security_group_ids`.
- Logs are off by default and kept for 3 days. Only VPC flow logs are on, and logs that AWS always writes.
- Alarms and alerts are optional and off by default.
- Scaling by time: `schedules` in `database/rds/aurora`, `database/neptune`, `database/elasticache`, `database/dynamodb`, `database/keyspaces` and `compute/lambda`, off by default.
- CI calls the github-ci-library 2.1.0 reusable workflows instead of 1.9.1 and runs in `grootantech/toolkit:2.6.0`; `.gitleaks.toml` is in the `filter` format of Betterleaks 2.

### Added

- Database: `dax`, a cache in front of DynamoDB tables, with its role, encryption, alarms and policies for the apps, `keyspaces`, a keyspace with
  its tables for Apache Cassandra clients, `rds/aurora`, `dsql`, `elasticache` (`type = "serverless"`, its default), `memorydb` and `neptune`.
- Network: `security-group`, `ipam`, `vpc-endpoint`, `vpc-endpoint-service`, `vpc-lattice`, `vpc-peering`, `transit-gateway/hub`,
  `transit-gateway/vpc-attachment`, `vpn`, `client-vpn`, `global-accelerator`, `traffic-mirror`, `route53/dns-firewall`, `route53/resolver`,
  `route53/zone` and `arc`. `route53/zone` holds records, each with a description that says why it exists, health checks, every
  kind of routing and VPCs of other accounts. `arc` moves traffic out of a broken zone or Region.
- Security: `iam/role`, `iam/user`, `iam/group`, `iam/identity-center`, `iam/identity-provider`, `ram`, `config`, `ssm/parameter-store`, `ssm/patching`, `ssm/node-management`,
  `security-hub`, `inspector`, `detective`, `verified-permissions`, `guardduty`, `macie`, `cloudtrail`, `security-lake` and `acm`. `config` knows 555 rules of AWS: name a service and all its rules are on, except those that you leave out.
- CloudWatch: `log-group`, `alarm`, `dashboard`, `export`, `cross-account-observability`, `website-monitoring` and
  `network-monitoring`.
- Organization: `organization`.
- Account settings, in `account-settings`: `iam`, `s3`, `ec2`, `cloudwatch`, `ssm`, `ses`, `sns`, `api-gateway`, `ecr`, `backup`, `resilience` and `bedrock`. The default patch baseline is in `account-settings/ssm`.
- Messages and APIs: `integration/sns`, `integration/appsync/graphql` and `events`, `integration/ses/sending` and `receiving`.
- AI: `ai/bedrock` (guardrail and the cost of each app), `ai/knowledge-base` (answers from your documents, with AWS or with your own vector store),
  `ai/agentcore/gateway` (tools for agents, saved logins, policies, rate limits) and `ai/agentcore/agent` (an agent run by AWS or with your own code, with
  memory, browser, code sandbox, evaluation and other accounts). `account-settings/bedrock` holds the settings for a whole account.
- `account-settings/cloudwatch`: `transaction_search` shows the traces of agents and other apps in CloudWatch.
- Resilience: `observability/resilience-hub` with failure tests.
- Management: `license-manager`, `resource-explorer`, `resource-group` and `appconfig`.
- Compute: `auto-scaling`, `ec2`, and `ecr` for many private and public repositories with defaults that each one can override.
- Storage: `s3/table`, `s3/vector` and `backup`: a vault, and plans that back up every day at 03:00 UTC and keep backups for 35 days until you say otherwise.
- Modules for analytics, databases, integration, storage and AI. See the module index.

### Removed

- `compute/auto-scaling`. Each module has its own scaling now: `compute/ecs`, `compute/ec2`, `compute/lambda` and the databases.
- Changelogs of single modules. This file is the only one.
- Diagram images in the modules, and their template in `docs/assets`.

## [3.3.0] - 2026-12-26

### Changed

- Updated [`grootantech/toolkit`](https://github.com/grootan-devops/toolkit) from `2.5.0` to `2.6.0`

## [3.2.0] - 2026-12-15

### Changed

- Updated [`grootantech/toolkit`](https://github.com/grootan-devops/toolkit) from `2.4.0` to `2.5.0`

## [3.1.0] - 2026-12-08

### Changed

- Updated [`grootantech/toolkit`](https://github.com/grootan-devops/toolkit) from `2.3.0` to `2.4.0`

## [3.0.0] - 2026-11-30

### Changed

- Updated [`grootantech/toolkit`](https://github.com/grootan-devops/toolkit) from `2.0.1` to `2.3.0`
- Updated [`oneuptime`](https://github.com/OneUptime/terraform-provider-oneuptime) from [`>= 13.0.6, < 14.0.0` to `>= 18.2.1, < 19.0.0`](https://app.renovatebot.com/package-diff?name=oneuptime%2Foneuptime&from=13.0.8&to=18.2.1)
- The OneUptime module and its submodules require `oneuptime/oneuptime` `>= 18.2.1, < 19.0.0`, the latest provider major; run them against a OneUptime server of the same major.
- Status page `domain` takes `domain_id` only: the provider cannot look a domain up by name, so `domain_name` and the `oneuptime_domain` lookup are removed.
- Uptime precision values follow the provider's enum: `99.9% (One Decimal)`, `99.99% (Two Decimal)` and the new `99.999% (Three Decimal)`; `99% (No Decimal)` is unchanged.
- Unit tests use UUID fixtures, since the provider rejects ids that are not UUIDs.

## [2.4.0] - 2026-11-20

### Changed

- On-call schedules are per component and off by default. `on_call_overrides.<component>.schedule_enabled = true` gives that component its schedule, layer and binding to its escalation rule; every other component gets none, and its escalation rule pages only the owning teams. Rota membership cannot be set with a project-scoped API key, so a schedule nobody asked for would sit empty and OneUptime would flag it.

### Removed

- `on_call_schedules_enabled`, the all-components switch added in 2.2.0. Use `schedule_enabled` per component instead.

## [2.2.0] - 2026-11-20

### Added

- `on_call_schedules_enabled` (default `true`) switches off each component's on-call schedule, its layer and the binding to the escalation rule. The escalation rule keeps paging the owning teams, and OneUptime's Setup Health no longer flags a schedule nobody is in. Rota membership cannot be managed with a project-scoped API key, so a stack that pages whole teams has no use for the empty schedules.

## [2.1.0] - 2026-11-18

### Added

- On-call paging: each component's incidents run its on-call policy, through an `oneuptime_incident_on_call_rule` per component, and the policy's escalation rule pages every team that owns the component (`oneuptime_team_on_call_duty_escalation_rule`). Until now the policies existed but nothing reached them and nobody was on them.
- `on_call_overrides` gives a component its own on-call timings - how often its policy pages again and how many times - while every other component keeps the stack-wide `on_call_escalation_rules` and `on_call_policy_config`. A field left out keeps the stack-wide value, and a key that is not a component fails validation.
- `on_call_routing` chooses which records page: `incidents` (default `true`) and `alerts` (default `false`, through `oneuptime_alert_on_call_rule`), so one outage pages once.

### Changed

- On-call defaults: the escalation rule pages again every 10 minutes (was 30), and the policy repeats up to 10 times (was 3) while nobody acknowledges. Every field of `on_call_policy_config` and `on_call_escalation_rules` is now optional, so a stack sets only what differs.

## [2.0.1] - 2026-11-18

### Fixed

- Alert and incident grouping rules take distinct priorities - 10, 20, 30 and so on in component name order - instead of priority `1` each. OneUptime 14 keeps a project's grouping rules in one ordered list where two rules cannot share a number, so it moved the duplicates to 2, 3 and so on, and every apply failed with "Provider produced inconsistent result after apply". A number no other rule holds is kept as written, so the plan and the server now agree.
- A status page's `owner_group_names` skips a group that owns one of the page's component labels. The module's status page owner rule already makes that group an owner, and OneUptime 14 refuses the second, with "This team is already an owner of this status page".
- A status page carries the labels of the groups that own its component labels. The module's status page label rule adds those labels on the server as soon as the page is created, so a page planned without them failed the apply with an inconsistent `labels` value.

### Added

- A status page `domain` takes `domain_id` as an alternative to `domain_name`. OneUptime 14 cannot list domains by name ("Invalid column on Domain - name"), so the name lookup fails there; a page given the domain's id attaches it without a lookup. Exactly one of the two must be set. `subdomain = "@"` is sent as `""`, the value OneUptime stores for the domain itself, so the apply does not fail with an inconsistent `subdomain`.

### Changed

- CI calls the github-ci-library 1.9.1 reusable workflows instead of 1.7.0, and the repository verification job runs in `grootantech/toolkit:2.0.1` (Terraform 1.17, Trivy 0.76) instead of 1.2.0.

## [2.0.0] - 2026-10-27

### Added

- `docs/repository-layout.md`, `docs/terragrunt.md`, `docs/module-contract.md`, `docs/naming-and-tagging.md`, `docs/security-baselines.md`, `docs/module-readme.md` and `docs/versioning.md`: the README's sections 1 and 3–8, one task per page. Section 2 joins `docs/consumption.md` and section 9 `docs/testing.md`, now titled Development and testing.
- A Requirements section in the README (Terraform `>= 1.9.0`; provider bounds in each module's README) and, in `docs/versioning.md`, the deprecation policy: announced in the changelog and migration guide, and kept through at least the next MINOR release where practical.

### Changed

- The OneUptime areas — `alerts`, `incidents`, `monitors`, `oncall`, `status-pages`, `workflows` and `workflows-templates` — live directly under `modules/oneuptime/` instead of `modules/oneuptime/modules/`. The root module's calls keep their names, so no resource address changes.
- The Teams template's source is `//modules/oneuptime/workflows-templates/teams-notification`. A stack that calls it changes the path when it upgrades (MIGRATION.md).
- `tests/verify_modules.py` treats a module inside another module's directory as internal to it, instead of a module under a `modules/` directory. The areas still take their governance inputs and published examples from the root module.
- The README is a slim documentation index: the task table, requirements, a "Reading with an AI assistant" section that says which release to read, and the license. Reading the index no longer means reading every standard.
- The README header drops its hand-kept release line and the link to the ai-skills compatibility page: the tag is the release, and this library documents its own versioning and requirements.
- Examples in the docs and the module READMEs pin `?ref=<version>`, which shows the syntax, instead of the current release; a release no longer re-pins every example. `tests/verify_modules.py` accepts `<version>` as well as a stable SemVer tag, and still rejects relative paths, branches and pre-releases.
- The "current state" callouts in the module contract and naming pages describe the release they ship in rather than naming it.
- CI calls the github-ci-library 1.7.0 reusable workflows instead of 1.6.1.

## [1.5.0] - 2026-10-23

### Added

- `modules/oneuptime`, which turns an inventory of components, owning groups and monitors into OneUptime labels, teams, monitors, alert and incident rules, on-call policies, status pages and workflows, with one internal submodule per area under `modules/oneuptime/modules/`.
- Monitor probe steps and Offline / Degraded / Operational criteria generated from `monitor_type` for 15 monitor types, with module, stack and per-item defaults through `monitor_defaults` and `status_page_defaults`.
- Plan-time validation that names the offending monitors, status pages and workflows when inputs reference each other inconsistently.
- `modules/oneuptime/modules/workflows-templates/teams-notification`, which builds the five standard Microsoft Teams notification workflows without creating resources.
- A mock-provider `terraform test` suite for every module directory — the 24 AWS modules, the OneUptime module, its six submodules and the Teams template — covering naming, governance tags, security defaults, parameters and input validation. They run in CI with no credentials.
- `docs/ONEUPTIME.md`, the OneUptime counterpart of `docs/AWS.md`: module catalog, secret handling, monitoring baselines, naming and labelling standards, an end-to-end composition and a Terragrunt dev/prod layout.
- The OneUptime module guide, `modules/oneuptime/CONVENTIONS.md`, a OneUptime section in `docs/other-providers.md`, and a documentation index row.

### Changed

- `tests/verify_modules.py` checks each provider family against its own contract: AWS modules keep `hashicorp/aws`, `application`, `environment` and tag governance; OneUptime modules need `oneuptime/oneuptime`, `application` and label governance. Checks on AWS modules are unchanged.
- Internal submodules under a module's own `modules/` directory need a README and take their governance variables and published examples from the parent.
- Every module requires Terraform `>= 1.9.0`, raised from `>= 1.5.0` on the 23 AWS modules; `secrets-manager` keeps `>= 1.11.0`. Modules validate one input against another, which Terraform supports from 1.9 (`compute/lambda` already did), and `tests/verify_modules.py` rejects a lower floor.
- The OneUptime module and its submodules require `oneuptime/oneuptime` `>= 13.0.6, < 14.0.0`; 14.x removes the `name` argument of the `oneuptime_domain` data source.
- README §1, §4 and §9 describe the OneUptime family and the 32 module directories the gate now covers.
- Every usage example in the module READMEs, README and `docs/AWS.md` pins `?ref=1.5.0` instead of `1.0.0`, and the README's current-state notes are stamped `1.5.0`.
- Pinned repository CI reusable workflow callers to `github-ci-library` `@1.6.1`.
- `tests/verify_modules.py` fails a module without a `tests/*.tftest.hcl` suite.
- A test file no longer raises a module's `required_version`: test files load only under `terraform test`, in the CI toolkit image. README §4.4 and `docs/testing.md` say so, and `docs/testing.md` lists what a suite covers.

### Fixed

- Generated OneUptime monitor criteria create only what their preset promises: Offline opens an incident, Degraded raises an alert, and Operational creates neither. Previously Offline and Degraded both opened an incident and raised an alert, and Operational carried empty incident and alert blocks. `criteria.<preset>.create_incidents` / `create_alerts` still override the preset.
- The OneUptime `workflow_variable_contents` validation names the undeclared variables instead of failing with "Error message refers to sensitive values".
- The `docs/testing.md` example reads the S3 encryption rule with `one()`; `rule` is a set in AWS provider 6.x.

## [1.4.0] - 2026-10-23

### Changed

- Updated [`grootantech/toolkit`](https://github.com/grootan-devops/toolkit) from `1.1.0` to `1.2.0`

## [1.3.0] - 2026-10-01

### Added

- A documentation index in `README.md`, and guides for consuming modules (`docs/consumption.md`), deriving inputs and outputs from the provider schema (`docs/provider-schema.md`), state migration and the release plan gate (`docs/state-migration.md`), module test shapes (`docs/testing.md`), and naming and capability tables for providers other than AWS (`docs/other-providers.md`).
- The capability-status derivation procedure in README §6.1, and an architecture diagram template in `docs/assets/`.

### Fixed

- The README repository layout shows `docs/AWS.md` under `docs/`.
- The Terragrunt architecture headings in the README (§3) and `docs/AWS.md` (§6) no longer carry a pattern name, and the documentation index links §3 by its current anchor.

## [1.2.0] - 2026-09-25

### Added

- Added focused README source contract regressions to `make contracts`.

### Changed

- Bumped PR verification container image to `grootantech/toolkit:1.1.0`.
- Pinned repository CI reusable workflow callers to `github-ci-library` `@1.3.1`.
- Module interfaces and governance contracts remain fully backward compatible.

### Fixed

- Listed the existing `hashicorp/archive` provider requirement in the Lambda module README.
- Accepted any stable SemVer release tag in public Git module README examples instead of requiring `1.0.0`.
- Documented that the deprecated S3 `public_access_block` input is accepted but ignored while all four public access blocks remain enabled.
- Removed six unused context lookups from KMS, Batch, EKS cluster, and RDS/Postgres; no managed resource or public module API changed.
- The native contract gate now flags unreferenced data sources in any module Terraform file.

## [1.1.1] - 2026-09-23

### Changed

- Normalize the Docker Hub toolkit reference used by PR verification; module interfaces remain unchanged.

## [1.1.1] - 2026-09-23

### Changed

- Normalize the Docker Hub toolkit reference used by PR verification; module interfaces remain unchanged.

## [1.1.0] - 2026-09-22

### Changed

- Pinned the repository's GitHub Actions verification workflows to `github-ci-library` 1.0.0.
- Refreshed release metadata and documentation without changing module interfaces.

## [1.0.0] - 2026-09-19

### Added

- Initial public release.
