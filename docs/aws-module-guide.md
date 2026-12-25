# AWS module guide

The details behind the [short overview](../modules/aws/README.md): which module fits a task, what each one does, what to create only
once, and why a service has no module and what to use instead.

| You look for | Go to |
| --- | --- |
| A module for a task | [1. Find a module by task](#1-find-a-module-by-task) |
| What each module does | [2. All modules](#2-all-modules) |
| A service that may come later | [3. Later](#3-later) |
| A service that we leave out | [4. Left out on purpose](#4-left-out-on-purpose) and [5. Areas that we do not consider](#5-areas-that-we-do-not-consider) |

**How to use this page**

1. Find the module here, then open its README. "Choosing inputs" and the complete example are the best start.
2. Use only modules from section 2. Do not write plain resources for something that a module does.
3. Is the service in section 3, 4 or 5, or not on this page at all? **Say so and ask first.** Do not build it without a decision.
4. Never use a service that AWS retires. How to check:
   [module standard, file 09](module-standard/09-reference-and-services.md#nothing-retired-or-deprecated).
5. New or changed modules follow the [module standard](module-standard/README.md). AI assistants use the skill
   `aws-module-standard` for that.

A module is called like this:

```hcl
module "logs_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "logs"
}
```

## 1. Find a module by task

| You need | Use |
| --- | --- |
| Encryption for anything | `security/kms`, then pass its `arn` as `kms_key_arn` |
| Permissions for an app or service | `security/iam/role` |
| Access to accounts for people | `security/iam/identity-center` |
| Deployments from GitHub or GitLab without AWS keys | `security/iam/identity-provider` and `security/iam/role` |
| Sign-in for the users of your app | `security/cognito` |
| A serverless API | `integration/api-gateway/http`, `compute/lambda`, `database/dynamodb` |
| A container app | `network/vpc`, `network/load-balancer`, `compute/ecr`, `compute/ecs` |
| Kubernetes | `network/vpc`, `compute/eks`, and `network/client-vpn` to reach it |
| A website with files in S3 | `storage/s3/standard`, `network/cloudfront`, `network/waf`, `security/acm`, `network/route53/zone` |
| Backups of many resources, with copies elsewhere | `account-settings/backup`, `storage/backup` |
| Work in the background | `integration/sqs`, `compute/lambda` |
| Something on a schedule | `integration/eventbridge/scheduler` |
| To react to an event of an AWS service | `integration/eventbridge/rules` |
| Events between your own apps and teams | `integration/eventbridge/event-bus` |
| Names in DNS, and failover between two addresses | `network/route53/zone` |
| DNS between AWS and your data centre | `network/route53/resolver`, `network/route53/zone` |
| To survive a broken zone, or move an app to another Region | `network/arc` |
| To send email | `integration/ses/sending`, `network/route53/zone` |
| Feature flags | `management/appconfig` |
| Settings of an app | `security/ssm/parameter-store`. For passwords and rotation: `security/secrets-manager` |
| A server, or a group of servers | `compute/ec2`, with `network/vpc`, `network/security-group` and `security/kms` |
| Servers with the newest patches | `security/ssm/patching`. For your own rules on every server: `account-settings/ssm` |
| A relational database | `database/rds/aurora` for PostgreSQL or MySQL, or `database/rds/instance` for one server, also with MariaDB, Oracle, SQL Server or Db2 |
| A cache | `database/elasticache` |
| Logs and alarms | `observability/cloudwatch/log-group`, `observability/cloudwatch/alarm`, `integration/sns` |
| Logs and metrics of all accounts in one place | `observability/cloudwatch/cross-account-observability` |
| To test if an app survives a failure | `observability/resilience-hub` |
| To find resources in all Regions | `management/resource-explorer` |
| Many VPCs, accounts or offices connected | `network/ipam`, `network/transit-gateway/hub`, `network/transit-gateway/vpc-attachment`, `network/vpn`, `security/ram` |
| AWS services without the internet | `gateway_endpoints` of `network/vpc` for S3 and DynamoDB (free), `network/vpc-endpoint` for the others |
| Many AWS accounts | `organization`, `security/iam/identity-center`, `security/ram` |
| Basic security for an account | `account-settings/s3`, `account-settings/ec2`, `account-settings/ssm`, `security/cloudtrail`, `security/config`, `security/guardduty`, `security/inspector`, `security/security-hub` |
| A data lake | `storage/s3/standard` and `storage/s3/table`, `analytics/glue`, `analytics/pipeline`, `analytics/athena`, `analytics/lake-formation`, and once per account `account-settings/data-catalog` |
| Data steps that run one after the other, on a schedule or when a file arrives | `analytics/pipeline` |
| AI answers from your own documents | `ai/knowledge-base`. For vectors in your own store also `storage/s3/vector` |
| An AI agent with tools and memory | `ai/agentcore/agent`, `ai/bedrock` for the guardrail, and `account-settings/bedrock` once |
| One place for the tools of many AI agents | `ai/agentcore/gateway` |

### What to create only once

These have a fixed price, also without traffic, and one can serve many. Look for an existing one before you add another.

| Module | One can serve | One each, when |
| --- | --- | --- |
| `database/dax` | Many DynamoDB tables | Apps must not reach the tables of each other |
| `database/rds/instance`, `database/rds/aurora` | Several databases of small apps | Much load, or another version or restore |
| `database/elasticache` with `type = "cluster"`, `database/memorydb` | Many apps, each with its own user and keys | Much memory or load, or Memcached |
| `database/neptune` | Several apps on the same graph | Another graph |
| `database/documentdb` | Several databases of small apps, each with its own user | Much load, or another version or restore |
| `analytics/opensearch/domain` | Several small apps, each with own indexes and roles | Much load, another version, or data that must stay apart |
| `analytics/opensearch/serverless` | Many collections of one type, through `existing_group` | An app that needs its own limit of cost or speed |
| `analytics/redshift` with `type = "cluster"` | Reports of several teams, each with its own database | Teams that must not slow each other down, or another restore |
| `network/vpc` with `nat` | Many VPCs, through `network/transit-gateway/hub` | Much traffic: the transit gateway also charges each GB |
| `network/vpc-endpoint` | Many VPCs, see "Central endpoints" in its README | The VPCs are not connected |
| `network/transit-gateway/hub`, `network/client-vpn`, `network/vpn`, `network/vpc-lattice` | Many VPCs and accounts | Networks that must never meet |
| `network/global-accelerator` | Several apps on different ports | An app needs its own addresses |
| `network/route53/resolver` with `endpoints` | All VPCs and accounts of a Region, through shared rules | Networks that must never meet |
| `network/route53/profile` | All VPCs and accounts of a Region, through `security/ram` | `prod` and `dev`, both in the same account so that the fixed price is paid once |
| `network/load-balancer` | Several apps, with a rule for each name or path | Another kind, much load, or apps that must not share a security group |
| `network/waf` | Many load balancers and APIs of a Region, through `association_arns` | An app needs other rules |
| `security/cloudtrail`, `security/config` | The whole account: a second one is paid again | - |
| `network/arc` with `routing_control_cluster` | All apps: 300 switches in one cluster | - |
| `integration/ses/receiving` | Many addresses and domains | More than 40 rules |
| `security/kms` | Everything of one app and environment | Sensitive data, or another account |
| `security/secrets-manager` | Several values in one secret, as JSON | Not everybody who reads one value may read the others |

Not shareable: `database/rds/proxy` (one for each database, turn it on there with `proxy`), the caches of `integration/api-gateway/rest` and
`integration/appsync/graphql`, `network/transit-gateway/vpc-attachment`, and the paid parts of `network/traffic-mirror` and
`observability/resilience-hub`. The other modules are free or mostly cost by use.

## 2. All modules

125 modules. All of them follow the current standard, with a full example and the same README layout.

### Organization

| Module | Service | What it does |
| --- | --- | --- |
| [`organization`](../modules/aws/organization) | Organizations | OUs, accounts, organization policies (SCP and more), trusted services |

### Account settings

Settings that exist once for a whole account, or once for each Region of it.

| Module | Service | What it does | Call it |
| --- | --- | --- | --- |
| [`account-settings/iam`](../modules/aws/account-settings/iam) | IAM | Settings of one account: alias, password policy, STS tokens | Once per account: IAM is global |
| [`account-settings/s3`](../modules/aws/account-settings/s3) | S3 | Once per account: no public buckets, dashboards of the usage, and S3 Tables for Athena | Once per account. The S3 Tables catalog and the alerts are per Region |
| [`account-settings/ec2`](../modules/aws/account-settings/ec2) | EC2, EBS, VPC | Settings for a whole account and Region: disk encryption, no public snapshots and images, IMDSv2, no public access to VPCs | Once per account and Region |
| [`account-settings/cloudwatch`](../modules/aws/account-settings/cloudwatch) | CloudWatch | Log, metric and trace settings for a whole account | Once per account and Region |
| [`account-settings/resilience`](../modules/aws/account-settings/resilience) | ARC, FIS | A message for every autoshift of AWS, and the emergency stop for failure tests | Once per account and Region |
| [`account-settings/ssm`](../modules/aws/account-settings/ssm) | Systems Manager | No public documents, manage every EC2 instance, tier and speed of Parameter Store, sessions on servers without SSH and who may start them | Once per account and Region |
| [`account-settings/ses`](../modules/aws/account-settings/ses) | SES | Suppression list, paid delivery dashboard (off), alarms for bounces and complaints | Once per account and Region |
| [`account-settings/sns`](../modules/aws/account-settings/sns) | SNS | Limit, sender and logs of SMS | Once per account and Region |
| [`account-settings/backup`](../modules/aws/account-settings/backup) | AWS Backup | Which services may be backed up, and copies between accounts | Once per account and Region |
| [`account-settings/ecr`](../modules/aws/account-settings/ecr) | ECR | Scan every image, copy images to other Regions and accounts | Once per account and Region |
| [`account-settings/ecs`](../modules/aws/account-settings/ecs) | ECS | Defaults for all clusters: metrics, updates of Fargate, IPv6, FIPS, log mode | Once per account and Region |
| [`account-settings/api-gateway`](../modules/aws/account-settings/api-gateway) | API Gateway | Lets REST and WebSocket APIs write logs | Once per account and Region |
| [`account-settings/bedrock`](../modules/aws/account-settings/bedrock) | Bedrock, AgentCore | Form and terms of models, logs of all model calls, one guardrail for every call, key of the token vault | Once per account and Region. Form and terms once per account |
| [`account-settings/data-catalog`](../modules/aws/account-settings/data-catalog) | Glue, Lake Formation | Encryption of the Data Catalog, admins and defaults of Lake Formation, sharing the catalog | Once per account and Region |

### Security and access

| Module | Service | What it does |
| --- | --- | --- |
| [`security/kms`](../modules/aws/security/kms) | KMS | An encryption key with alias, policy, grants and copies in other Regions. **Create it first:** most modules need its `arn` |
| [`security/iam/role`](../modules/aws/security/iam/role) | IAM | A role for a service, another account, GitHub or GitLab, with its policies and instance profile |
| [`security/iam/identity-center`](../modules/aws/security/iam/identity-center) | IAM Identity Center | Who in the company gets into which account. Use it for people |
| [`security/iam/identity-provider`](../modules/aws/security/iam/identity-provider) | IAM | Trust for GitHub, GitLab, EKS, Okta or Entra ID, for roles without AWS keys |
| [`security/iam/user`](../modules/aws/security/iam/user) | IAM | A user with keys. Only for a tool that cannot use a role |
| [`security/iam/group`](../modules/aws/security/iam/group) | IAM | A group of IAM users with shared policies |
| [`security/ram`](../modules/aws/security/ram) | Resource Access Manager | Shares subnets, transit gateways and more with other accounts |
| [`security/cognito`](../modules/aws/security/cognito) | Cognito | Sign-in for the users of your app: user pool, clients, Google, Apple and company logins, sign-in page, AWS credentials |
| [`security/verified-permissions`](../modules/aws/security/verified-permissions) | Verified Permissions | Rules in your own app: may Jane view order 1? |
| [`security/secrets-manager`](../modules/aws/security/secrets-manager) | Secrets Manager | One empty secret: who may read it, its key, copies in other Regions, rotation. You store the value yourself |
| [`security/ssm/parameter-store`](../modules/aws/security/ssm/parameter-store) | Systems Manager | Settings and secrets of an app below one path, with the policy to read them. You store the values of secrets yourself |
| [`security/ssm/patching`](../modules/aws/security/ssm/patching) | Systems Manager | Installs patches on servers on a schedule, with own rules and a message when it fails |
| [`security/ssm/node-management`](../modules/aws/security/ssm/node-management) | Systems Manager | Servers on EC2 and elsewhere: own commands, State Manager, maintenance windows, inventory |
| [`security/acm`](../modules/aws/security/acm) | Certificate Manager | A TLS certificate, public or from a private CA, checked through DNS or email |
| [`security/cloudtrail`](../modules/aws/security/cloudtrail) | CloudTrail | Records who did what, in all Regions or accounts, with messages when somebody stops it |
| [`security/config`](../modules/aws/security/config) | AWS Config | Records settings, and checks them: name a service and all its rules are on. Also repairs, and one view over many accounts |
| [`security/security-hub`](../modules/aws/security/security-hub) | Security Hub | All security findings in one place, with messages to SNS |
| [`security/guardduty`](../modules/aws/security/guardduty) | GuardDuty | Finds threats, such as a stolen key in use, and scans new files for malware. For one account or an organization |
| [`security/inspector`](../modules/aws/security/inspector) | Inspector | Finds known vulnerabilities in EC2, container images and Lambda |
| [`security/macie`](../modules/aws/security/macie) | Macie | Finds personal data in S3, and warns about public buckets |
| [`security/detective`](../modules/aws/security/detective) | Detective | Shows what happened after a finding |
| [`security/security-lake`](../modules/aws/security/security-lake) | Security Lake | Security logs of all accounts and Regions in one place and one format, for tools such as Splunk or for Athena |

### Monitoring and resilience

| Module | Service | What it does |
| --- | --- | --- |
| [`observability/cloudwatch/log-group`](../modules/aws/observability/cloudwatch/log-group) | CloudWatch | An encrypted log group with metrics from logs, masking and subscriptions |
| [`observability/cloudwatch/alarm`](../modules/aws/observability/cloudwatch/alarm) | CloudWatch | Alarms to an SNS topic. Many modules have an `alarms` input already, so look there first |
| [`observability/cloudwatch/dashboard`](../modules/aws/observability/cloudwatch/dashboard) | CloudWatch | Dashboards, and rankings from logs (Contributor Insights) |
| [`observability/cloudwatch/website-monitoring`](../modules/aws/observability/cloudwatch/website-monitoring) | CloudWatch | Checks your site on a schedule (canaries), and measures real visitors (RUM) |
| [`observability/cloudwatch/network-monitoring`](../modules/aws/observability/cloudwatch/network-monitoring) | CloudWatch | Shows if the internet, the line to your data centre or AWS is the problem |
| [`observability/cloudwatch/export`](../modules/aws/observability/cloudwatch/export) | CloudWatch | Sends logs of AWS services, and metrics, to S3, Firehose or a log group |
| [`observability/cloudwatch/cross-account-observability`](../modules/aws/observability/cloudwatch/cross-account-observability) | CloudWatch | Logs and metrics of many accounts in one monitoring account |
| [`observability/resilience-hub`](../modules/aws/observability/resilience-hub) | Resilience Hub, Fault Injection Service | Checks with AI if an app survives failures, and sets up tests that break a zone, a Region, a dependency or single resources on purpose. Costs money for each service |

### Compute and containers

| Module | Service | What it does |
| --- | --- | --- |
| [`compute/lambda`](../modules/aws/compute/lambda) | Lambda | One function with role, logs, alias, event sources, layers, canary and linear releases, and a role for your pipeline |
| [`compute/lambda-web`](../modules/aws/compute/lambda-web) | Lambda Web Functions | Web app or API in Node.js with an HTTPS address, releases and split traffic |
| [`compute/lambda-microvm`](../modules/aws/compute/lambda-microvm) | Lambda MicroVMs | Image, roles and policy for an app that starts one small computer per user or job |
| [`compute/ecs`](../modules/aws/compute/ecs) | ECS | Containers that always run: a cluster and all its apps in one call, with auto scaling and rolling, blue/green, canary or linear releases, on Fargate, managed or own servers |
| [`compute/eks`](../modules/aws/compute/eks) | EKS | A private Kubernetes cluster with node groups, add-ons that each have their own rights, access for people, and rights for apps. Fargate and Argo CD as options |
| [`compute/ecr`](../modules/aws/compute/ecr) | ECR | Many private and public container repositories, with defaults that each one can override, and a cache for other registries |
| [`compute/ec2`](../modules/aws/compute/ec2) | EC2 | Servers: one that keeps its address and disks, or a group that scales and replaces its servers by itself. Login without SSH keys |
| [`compute/batch`](../modules/aws/compute/batch) | Batch | Container jobs that start, work and end, on Fargate, EC2 or EKS, by schedule or event |

### Storage

| Module | Service | What it does |
| --- | --- | --- |
| [`storage/s3/standard`](../modules/aws/storage/s3/standard) | S3 | A private, encrypted bucket that cleans up after itself. Options: log bucket, public files, copies to other Regions or accounts, access points, messages |
| [`storage/s3/table`](../modules/aws/storage/s3/table) | S3 Tables | Tables for Athena, Spark and Redshift (Apache Iceberg), with copies to other Regions |
| [`storage/s3/vector`](../modules/aws/storage/s3/vector) | S3 Vectors | Vectors for AI search, also for Bedrock |
| [`storage/s3/files`](../modules/aws/storage/s3/files) | S3 Files | A bucket, or one folder of it, as a file system for servers, containers and functions |
| [`storage/s3/express`](../modules/aws/storage/s3/express) | S3 Express One Zone | A very fast bucket in one zone, for caches and machine learning. The files are lost when the zone is lost |
| [`storage/s3/multi-region-access-point`](../modules/aws/storage/s3/multi-region-access-point) | S3 | One address for buckets in several Regions, with failover |
| [`storage/efs`](../modules/aws/storage/efs) | EFS | A shared file system over several zones, with a folder for each app and a copy in another Region |
| [`storage/backup`](../modules/aws/storage/backup) | AWS Backup | A vault, and plans that say what is backed up, when and for how long. Copies, locks and restore tests |

### Hosting

| Module | Service | What it does |
| --- | --- | --- |
| [`hosting/amplify`](../modules/aws/hosting/amplify) | Amplify Hosting | Hosts a static website or single-page app, with domains, redirects and headers. Your CI/CD uploads the files. Not the new Amplify (Gen 3) |

### Databases

| Module | Service | What it does |
| --- | --- | --- |
| [`database/rds/instance`](../modules/aws/database/rds/instance) | RDS | One PostgreSQL, MySQL, MariaDB, Oracle, SQL Server or Db2 database, with replicas, copies in another Region, IAM login or Active Directory, and Redshift feeds |
| [`database/rds/aurora`](../modules/aws/database/rds/aurora) | Aurora | A PostgreSQL or MySQL cluster that grows and shrinks with the load, or with fixed instances. Also over several Regions, with a proxy, restore, clones, and Limitless for very many writes |
| [`database/rds/proxy`](../modules/aws/database/rds/proxy) | RDS Proxy | Shares a few database connections between many apps, for Aurora and RDS (not Oracle and Db2), login with IAM or a secret. You pay for it also without traffic |
| [`database/dsql`](../modules/aws/database/dsql) | Aurora DSQL | Serverless SQL database for PostgreSQL apps, in one Region or in two that both write, closed for the internet by default |
| [`database/dynamodb`](../modules/aws/database/dynamodb) | DynamoDB | One key-value table with indexes, copies in other Regions, streams, access for other accounts, and filling from S3 or a backup |
| [`database/dax`](../modules/aws/database/dax) | DynamoDB Accelerator | A cache in front of DynamoDB tables, for very fast reads. You pay for each node, also without traffic |
| [`database/elasticache`](../modules/aws/database/elasticache) | ElastiCache | A cache with Valkey, Redis OSS or Memcached: it grows by itself (`serverless`), or has nodes that you choose (`cluster`), also over several Regions |
| [`database/memorydb`](../modules/aws/database/memorydb) | MemoryDB | A durable database in memory with Valkey or Redis OSS, in one Region or several. You pay for each node, also without traffic |
| [`database/documentdb`](../modules/aws/database/documentdb) | DocumentDB | Documents for MongoDB clients, serverless or with fixed instances, with restore, clones and copies in other Regions. You pay for each instance, also without traffic |
| [`database/neptune`](../modules/aws/database/neptune) | Neptune | A graph database, serverless or with fixed instances, with IAM login, auto scaling and copies in other Regions. Also private access, policies and alarms for graphs of Neptune Analytics |
| [`database/keyspaces`](../modules/aws/database/keyspaces) | Keyspaces | A keyspace with its tables for Apache Cassandra clients, with scaling and copies in other Regions |

### Networking and content delivery

| Module | Service | What it does |
| --- | --- | --- |
| [`network/vpc`](../modules/aws/network/vpc) | VPC | A network: subnets with free names, NAT with fixed IP addresses, network ACLs, flow logs |
| [`network/security-group`](../modules/aws/network/security-group) | VPC | One firewall group with its rules, for one or more VPCs |
| [`network/ipam`](../modules/aws/network/ipam) | IP Address Manager | One address plan for all accounts and Regions, so that networks do not overlap. Private IPv4 needs the paid plan |
| [`network/vpc-endpoint`](../modules/aws/network/vpc-endpoint) | PrivateLink | Private access to AWS services and to services of partners, without the internet |
| [`network/vpc-endpoint-service`](../modules/aws/network/vpc-endpoint-service) | PrivateLink | Offers your own service privately to other VPCs and accounts |
| [`network/vpc-lattice`](../modules/aws/network/vpc-lattice) | VPC Lattice | Apps and private databases that others can call with IAM permissions, across VPCs and accounts, without connecting the networks |
| [`network/vpc-peering`](../modules/aws/network/vpc-peering) | VPC | Connects two VPCs directly |
| [`network/transit-gateway/hub`](../modules/aws/network/transit-gateway/hub) | Transit Gateway | Connects many VPCs, offices and Regions. Can send all traffic through one firewall |
| [`network/transit-gateway/vpc-attachment`](../modules/aws/network/transit-gateway/vpc-attachment) | Transit Gateway | Connects one VPC to that hub, also from another account |
| [`network/vpn`](../modules/aws/network/vpn) | Site-to-Site VPN | Connects offices and data centres to a VPC, a transit gateway or Cloud WAN |
| [`network/client-vpn`](../modules/aws/network/client-vpn) | Client VPN | VPN for people, with your company login or certificates |
| [`network/load-balancer`](../modules/aws/network/load-balancer) | Load balancer | One module for all kinds: for HTTP and HTTPS, for TCP and UDP, or for firewall appliances |
| [`network/cloudfront`](../modules/aws/network/cloudfront) | CloudFront | A fast HTTPS site for a bucket, an app or an API, or one setup for many customers |
| [`network/global-accelerator`](../modules/aws/network/global-accelerator) | Global Accelerator | Fixed IP addresses for an app, and the nearest healthy Region |
| [`network/waf`](../modules/aws/network/waf) | WAF | Blocks bad web requests: rule sets of AWS, IP addresses, countries, too many requests, and your own rules |
| [`network/route53/zone`](../modules/aws/network/route53/zone) | Route 53 | A public or private DNS zone with its records, each with a description, health checks, all kinds of routing and DNSSEC. Also for VPCs of other accounts |
| [`network/route53/resolver`](../modules/aws/network/route53/resolver) | Route 53 | DNS between your VPCs and your data centre, shared rules, a log of all DNS queries, and DNS settings of a VPC |
| [`network/arc`](../modules/aws/network/arc) | Application Recovery Controller | Moves traffic out of a broken zone (free), moves an app to another Region step by step, and switches that work when a Region is down. **The last two have a fixed price** |
| [`network/route53/dns-firewall`](../modules/aws/network/route53/dns-firewall) | Route 53 | Blocks or reports DNS requests for bad domains, for many VPCs |
| [`network/route53/profile`](../modules/aws/network/route53/profile) | Route 53 | One set of DNS settings for many VPCs and accounts. **Has a high fixed price per hour** |
| [`network/traffic-mirror`](../modules/aws/network/traffic-mirror) | VPC | Copies network packets to an analysis tool |

### Messages and APIs

| Module | Service | What it does |
| --- | --- | --- |
| [`integration/sqs`](../modules/aws/integration/sqs) | SQS | A queue with its dead-letter queue, or a dead-letter queue on its own. Decides who sends and receives |
| [`integration/sns`](../modules/aws/integration/sns) | SNS | A topic that sends to queues, functions, Firehose, websites, email and phones. Also the topic for alarms |
| [`integration/eventbridge/rules`](../modules/aws/integration/eventbridge/rules) | EventBridge | Rules that send events of AWS services, or of a classic bus, to functions, queues, workflows and more |
| [`integration/eventbridge/event-bus`](../modules/aws/integration/eventbridge/event-bus) | EventBridge | The new bus for events of your own apps. It keeps events, and has subscribers in this and other accounts |
| [`integration/eventbridge/scheduler`](../modules/aws/integration/eventbridge/scheduler) | EventBridge Scheduler | Starts functions, containers, workflows, messages or any AWS API call at a time |
| [`integration/eventbridge/pipe`](../modules/aws/integration/eventbridge/pipe) | EventBridge Pipes | Moves events from one queue, stream or Kafka topic to one target, with filter and enrichment |
| [`integration/step-functions`](../modules/aws/integration/step-functions) | Step Functions | A workflow of several steps, with a role that may use only what you name, versions, aliases, logs and alarms |
| [`integration/api-gateway/http`](../modules/aws/integration/api-gateway/http) | API Gateway | One HTTP or WebSocket API: routes to functions, web addresses, your VPC or AWS services. Simple and cheaper |
| [`integration/api-gateway/rest`](../modules/aws/integration/api-gateway/rest) | API Gateway | A REST API, public or private, with WAF, API keys and limits for customers, checks of requests, cache and canary |
| [`integration/appsync/graphql`](../modules/aws/integration/appsync/graphql) | AppSync | A GraphQL API: your schema, sign-in, tables, functions and other data sources, and joining the APIs of several teams |
| [`integration/appsync/events`](../modules/aws/integration/appsync/events) | AppSync | Live messages to many people over WebSocket, without a server and without GraphQL |
| [`integration/ses/sending`](../modules/aws/integration/ses/sending) | SES | Lets a domain send email: DKIM, safe settings, the list of DNS records, events, other senders |
| [`integration/ses/receiving`](../modules/aws/integration/ses/receiving) | SES Mail Manager | Receives email for a domain and stores, forwards or refuses it. **Has a fixed monthly price** |

### Data and analytics

| Module | Service | What it does |
| --- | --- | --- |
| [`analytics/kinesis`](../modules/aws/analytics/kinesis) | Kinesis | A stream of live data that several apps read, each at its own pace, also from other accounts |
| [`analytics/firehose`](../modules/aws/analytics/firehose) | Data Firehose | Collects live records and delivers them to S3, Iceberg tables, Redshift, OpenSearch, Splunk or an HTTPS address, without own code |
| [`analytics/pipeline`](../modules/aws/analytics/pipeline) | Step Functions, EventBridge, Athena | Connects functions, jobs and SQL to one pipeline with stages, triggers and a query section |
| [`analytics/glue`](../modules/aws/analytics/glue) | Glue | Spark jobs that extract, clean and join data, crawlers, connections, the list of tables, quality rules, triggers and schemas |
| [`analytics/athena`](../modules/aws/analytics/athena) | Athena | SQL on files in S3, Glue tables and S3 Tables, with a limit for each query, saved queries and policies for users |
| [`analytics/lake-formation`](../modules/aws/analytics/lake-formation) | Lake Formation | Who may see which table, column or row of a data lake, by name or by tag, also for other accounts |
| [`analytics/redshift`](../modules/aws/analytics/redshift) | Redshift | A data warehouse for reports, serverless or with nodes that you choose |
| [`analytics/opensearch/domain`](../modules/aws/analytics/opensearch/domain) | OpenSearch Service | Search, logs and vectors on servers that you choose, with dashboards. **Has a fixed price per hour** |
| [`analytics/opensearch/serverless`](../modules/aws/analytics/opensearch/serverless) | OpenSearch Serverless | Search, logs and vectors without servers. No compute cost without load |
| [`analytics/opensearch/ingestion`](../modules/aws/analytics/opensearch/ingestion) | OpenSearch Ingestion | Collects, changes and loads records into OpenSearch and S3. **Has a price by the hour, also without records** |

### AI

| Module | Service | What it does |
| --- | --- | --- |
| [`ai/bedrock`](../modules/aws/ai/bedrock) | Bedrock | A guardrail that checks what goes in and out of AI models, and model profiles that show the cost of each app |
| [`ai/knowledge-base`](../modules/aws/ai/knowledge-base) | Bedrock Knowledge Bases | Lets an app or AI agent find answers in your own documents: files in S3, SharePoint, Confluence, websites and others |
| [`ai/agentcore/gateway`](../modules/aws/ai/agentcore/gateway) | Bedrock AgentCore | One address for all tools of your AI agents: functions, APIs, MCP servers, knowledge bases and web search, with rules for who may use what |
| [`ai/agentcore/agent`](../modules/aws/ai/agentcore/agent) | Bedrock AgentCore | One AI agent, run by AWS or with your own code, with memory, a browser, a code sandbox, tools and scores for its answers |

### Management

| Module | Service | What it does |
| --- | --- | --- |
| [`management/appconfig`](../modules/aws/management/appconfig) | AppConfig | Feature flags and settings that apps read while they run, rolled out step by step and taken back by alarms |
| [`management/resource-explorer`](../modules/aws/management/resource-explorer) | Resource Explorer | **Finds** resources by name, type or tag, in all Regions or accounts |
| [`management/resource-group`](../modules/aws/management/resource-group) | Resource Groups | A **named list** of resources, by tags, for Systems Manager and others. Not like in Azure |
| [`management/license-manager`](../modules/aws/management/license-manager) | License Manager | Counts the licenses that you own, and shares licenses of AWS Marketplace |

## 3. Later

We would build these when a project needs them.

| Service | What it is | Until then |
| --- | --- | --- |
| Network Firewall | A firewall for all traffic of a VPC. Costs money per hour | `network/security-group`, `network/route53/dns-firewall`, and an example in `network/transit-gateway/hub` |
| DocumentDB elastic clusters | DocumentDB with shards, for very many writes | `database/documentdb`, or `database/dynamodb` for very many writes |
| Route 53 Global Resolver | DNS for clients anywhere, with filters. The provider has no resource for it yet. Would be a new module, `network/route53/global-resolver` | `network/route53/resolver` for DNS of a VPC |
| Amazon Managed Grafana | Grafana dashboards | `observability/cloudwatch/dashboard` |
| Amazon Managed Service for Prometheus | Prometheus metrics | CloudWatch metrics |
| Amazon MSK | Apache Kafka | `analytics/kinesis` or `integration/eventbridge/event-bus` |
| Managed Service for Apache Flink | Calculations on streams | `analytics/kinesis` with `compute/lambda`, or `analytics/glue` |
| Amazon EMR | Spark, Hadoop, Trino and Hive | `analytics/glue`, `analytics/athena` or `analytics/redshift` |
| Amazon Timestream for InfluxDB | Time series. The other kind, LiveAnalytics, is closed to new customers | - |
| Amazon FSx | Ready-made file systems: Windows File Server, Lustre, NetApp ONTAP and OpenZFS | `storage/efs` or `storage/s3/files` for Linux |
| Amazon AppFlow | Copies data between SaaS apps, such as Salesforce, Zendesk or SAP, and AWS without code. Build it when a project needs one of them, because Terraform cannot make these connections in Glue yet | A script in `analytics/glue` or `compute/lambda` that reads the API |
| AWS End User Messaging | Sends SMS, voice and WhatsApp messages from an app | `integration/ses/sending` for email |
| Amazon MQ | RabbitMQ and ActiveMQ | `integration/sqs`, `integration/sns` or `integration/eventbridge/event-bus` |
| Managed Workflows for Apache Airflow | Airflow | `integration/step-functions` |
| SageMaker AI | Train and run your own models | `ai/bedrock` for ready-made models |
| SageMaker Unified Studio | One web app for data and AI teams | `analytics/athena`, `analytics/glue` and `ai/bedrock` |

Parts of a service that the modules do not cover:

| Service | Covered | Not covered |
| --- | --- | --- |
| RDS | Every engine as one server, PostgreSQL and MySQL also with Aurora | RDS Custom (for Oracle it ends on 2027-03-31), Multi-AZ DB clusters with three nodes |
| ECS | Fargate, Managed Instances, own EC2 servers, all release types | ECS Anywhere (servers outside AWS), Express Mode (makes its own load balancer and scaling), Service Connect with TLS (its keys would be in the account) |
| Batch | Fargate, EC2 and EKS | ECS Managed Instances: the provider has no setting for it yet |
| EKS | Control plane, managed node groups, add-ons, access, Pod Identity, Fargate profiles, Argo CD, ACK and kro | Auto Mode |
| ElastiCache | Valkey, Redis OSS and Memcached, with and without nodes | Reserved nodes, Outposts |
| Neptune | Neptune Database, and what a graph of Neptune Analytics needs around it | Making the graph itself: you do it with one AWS CLI command, because the provider has only the deprecated size setting |
| Systems Manager | Parameters, patching, documents, State Manager, maintenance windows, sessions, inventory | OpsCenter, Automation runs, hybrid activations (their code would be in the state) |
| Transit Gateway | VPCs, VPN, peering, metering | Multicast, Connect (GRE), policy tables |
| Global Accelerator | Standard accelerators | Custom routing: it blocks all traffic until allowed, and Terraform cannot allow it. A load balancer in another account needs one plain resource there |

## 4. Left out on purpose

AWS still offers these, but we decided against a module. Most are niche, or a module that we have does the job.

### Security, Identity, & Compliance

| Service | Why | Use instead |
| --- | --- | --- |
| Security Hub CSPM | Paid for each check, and overlaps with AWS Config rules | `security/config`, `security/security-hub` |
| Shield | Standard is free and always on. Advanced is a paid subscription | `network/waf` |
| Network Security Manager | Central WAF rules, paid for each account and protected resource | `network/waf` |
| Firewall Manager | Security rules for many accounts at once. No project needs it | `network/waf`, `network/security-group` |
| Private Certificate Authority | Own private certificates. No project needs it | `security/acm` for public certificates |
| CloudHSM | Own hardware for keys. No project needs it | `security/kms` |
| Directory Service | Microsoft Active Directory. No project needs it | `security/iam/identity-center` |
| Artifact, Continuum, Payment Cryptography, Security Agent, Security Incident Response, Signer | Niche. No project needs them | - |
| Verified Access | Access to single web apps without a VPN, paid for each app and hour. No project needs it | `network/client-vpn` |

### Other services

| Service | Why | Use instead |
| --- | --- | --- |
| CloudWatch Omni | A separate web app on top of CloudWatch, with its own alerts and dashboards | The CloudWatch modules |
| Direct Connect | A private line to your data centre. No project needs it | `network/vpn` |
| VPC Route Server | Routes from your own network appliances with BGP. Costs money per hour, and no project needs it | Routes in `network/vpc` and `network/transit-gateway/hub` |
| Cloud WAN | A network over many Regions with one policy. No project needs it | `network/transit-gateway/hub` with peering |
| Cloud Map | A list of services and their addresses. No project needs it | `network/vpc-lattice`, `network/route53/zone` |
| Data Transfer Terminal, RTB Fabric | Niche. No project needs them | - |
| Lightsail, Elastic Beanstalk, Serverless Application Repository | Simpler ways to run an app, with less control | `compute/ecs`, `compute/lambda`, `compute/ec2` |
| Outposts, Parallel Computing Service, Red Hat OpenShift Service on AWS | Niche. No project needs them | `compute/batch`, `compute/eks` |
| EC2 Image Builder | Makes server images. We only use images | `compute/ec2` |
| Recycle Bin, Storage Gateway | Niche. No project needs them | `storage/backup`, `storage/s3/standard` |
| Oracle Database@AWS | Niche. No project needs it | `database/rds/instance` |
| Simple Workflow Service (SWF), B2B Data Interchange | Niche. No project needs them | `integration/step-functions` |
| Database Migration Service, DataSync, Transfer Family, AWS Transform, Elastic VMware Service | For migrations. No project needs them | - |
| Control Tower | Sets up and rules many accounts. No project needs it | `organization` |
| Compute Optimizer | Advice about the size of servers. No project needs it | - |
| CloudFormation, Service Catalog, Launch Wizard | Other ways to create resources. We use Terraform. `network/vpn` and `security/cognito` use a small CloudFormation stack inside | The modules on this page |
| Amazon Q Developer in chat applications, AWS Health Dashboard, Service Quotas, Trusted Advisor, User Notifications, Well-Architected Tool | Tools for the console or the account. No project needs a module | - |
| Elastic Disaster Recovery | For servers outside AWS or in another Region. No project needs it | `storage/backup` |
| Device Farm, Location Service | Niche. No project needs them | - |
| Comprehend, Lex, Personalize, Polly, Rekognition, Textract, Transcribe, Translate | Ready-made AI services that an app calls directly. Bedrock can do most of it | `ai/bedrock`, or `security/iam/role` for the permission |
| AWS Agent Registry, Amazon Nova Act, Amazon Q | Niche AI services. No project needs them | `ai/agentcore/agent`, `ai/knowledge-base` |
| Claude Platform on AWS | A second way to use Claude models | `ai/bedrock` |
| Bio Discovery, Comprehend Medical, HealthImaging, HealthLake, HealthOmics | Only for health and science data. No project needs them | - |
| Amazon Quick (QuickSight), AWS Context | Niche. No project needs them | - |
| Clean Rooms, DataZone, Entity Resolution, Glue DataBrew | Niche. No project needs them | `analytics/glue`, `analytics/lake-formation` |

### Never use

AWS closed these to new customers, ends them or has shut them down. Checked on 2026-12-25 against the AWS lists of services in
[maintenance](https://docs.aws.amazon.com/general/latest/gr/maintenance_services.html),
[sunset](https://docs.aws.amazon.com/general/latest/gr/sunset_services.html) and
[full shutdown](https://docs.aws.amazon.com/general/latest/gr/full_shutdown_services.html). Those lists also name parts of services
and are always right; this table has only what somebody could look for here.

| Status | Services |
| --- | --- |
| Closed to new customers | App Runner (use `compute/ecs`), Application Discovery Service, Audit Manager, Augmented AI, Bedrock Agents Classic (use `ai/agentcore/agent`), Cloud9, CloudSearch (use `analytics/opensearch`), CloudTrail Lake, CodeCatalyst, CodeGuru Reviewer, Forecast, Fraud Detector, Glue for Ray, IoT FleetWise, Kendra (use `ai/knowledge-base`), Mainframe Modernization, Migration Hub, Monitron, Q Business, S3 Glacier vaults (use `lifecycle_rules` of `storage/s3/standard`), S3 Object Lambda, S3 Select, Simple AD, SNS message data protection, Systems Manager Application Manager, Change Manager and Incident Manager, Timestream for LiveAnalytics, WorkSpaces Secure Browser |
| Ending, with a date | Data Exchange (2028-02-28), DevOps Guru (2027-09-29), Firehose to Snowflake (2027-12-15), Managed Blockchain (2027-09-29), RDS Custom for Oracle (2027-03-31), re:Post Private (2027-06-30), WorkMail (2027-03-31), WorkSpaces Thin Client (2027-03-31) |
| Shut down | App Mesh, Chime, CloudWatch Evidently (use `management/appconfig`), Infrastructure Composer in the console, Kinesis Data Analytics for SQL, MediaStore, Pinpoint, Proton, Snow Family, WAF Classic (use `network/waf`), WorkDocs |

## 5. Areas that we do not consider

These whole areas are out of scope, because **no project uses these niche services**. The services are examples, not a full
list. If a project needs one, decide first and then move it to section 3.

| Area | For example |
| --- | --- |
| Media Services | Elemental MediaConvert, MediaLive, MediaPackage, Interactive Video Service |
| Business Applications | Amazon Connect, AppFabric, Chime SDK, Wickr |
| Internet of Things (IoT) | IoT Core, IoT Greengrass, IoT SiteWise |
| Quantum Technologies | Amazon Braket |
| Game Development | GameLift Servers |
| End User Computing | WorkSpaces |
| Blockchain | Managed Blockchain, which AWS is ending |
| Developer Tools | CodeBuild, CodeCommit, CodePipeline, CodeDeploy, CodeArtifact, Kiro. AppConfig is the exception: it has a module. `compute/lambda` uses CodeDeploy for its releases |
| Satellite | Ground Station |
| Customer Enablement | AWS Support |
| Cloud Financial Management | Billing Conductor, Budgets, Cost Explorer, Marketplace |

## Keep this page up to date

Change this page and the [overview](../modules/aws/README.md) together:

- **New, renamed or removed module:** section 2, and section 1 if it is the best answer for a task.
- **Decision for or against a service:** move it to section 3, 4 or 5, with the reason.

[Documentation index](../README.md#documentation)
