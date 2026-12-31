# AWS module guide

Which modules belong together, what to create only once, and what to use in place of a service without a module. What each module does is
in the README of its group: [the overview](../modules/aws/README.md) links to them.

## Modules that belong together

| You need | Use |
| --- | --- |
| A serverless API | The blueprint [`serverless-api`](../blueprints/serverless-api/README.md) |
| A web app or API in containers with a database | The blueprint [`web-app`](../blueprints/web-app/README.md), wired and with values for dev to prod |
| A phone app with a GraphQL API, login and a SQL database, without servers | The blueprint [`mobile-app`](../blueprints/mobile-app/README.md) |
| Kubernetes | `network/vpc`, `compute/eks`, and `network/client-vpn` to reach it |
| A website with files in S3 | `storage/s3/standard`, `network/cloudfront`, `network/waf`, `security/acm`, `network/route53/zone` |
| Backups of many resources, with copies elsewhere | `account-settings/backup`, `storage/backup` |
| To see how many modules work together in one company, with EKS, events, AI, reports and a VPN | The blueprint [`online-shop`](../blueprints/online-shop/README.md) |
| Work in the background | The blueprint [`worker`](../blueprints/worker/README.md) |
| To send email | `integration/ses/sending`, `network/route53/zone` |
| To receive email, or to open unsafe files in isolation | The blueprint [`document-inbox`](../blueprints/document-inbox/README.md) |
| A database, and you do not know which one yet | [Which one](../modules/aws/database/README.md), and the blueprint [`databases`](../blueprints/databases/README.md) with eight of them |
| Small files or a few table items that belong to the infrastructure, such as settings or a mapping | `files` in `storage/s3/standard`, `items` in `database/dynamodb` |
| A server, or a group of servers | `compute/ec2`, with `network/vpc`, `network/security-group` and `security/kms` |
| Servers with the newest patches | `security/ssm/patching`. For your own rules on every server: `account-settings/ssm` |
| Logs and alarms | `observability/cloudwatch/log-group`, `observability/cloudwatch/alarm`, `integration/sns` |
| An alarm that rings when a search finds something in the logs | `log_alarms` in `observability/cloudwatch/alarm` |
| Log searches at fixed times, with the results in a bucket | `scheduled_queries` in `observability/cloudwatch/log-group`, and `storage/s3/standard` |
| An index inside an OpenSearch collection, also the vector index of a knowledge base | `indexes` in `analytics/opensearch/serverless`, and `ai/knowledge-base` |
| Many VPCs, accounts or offices connected | `network/ipam`, `network/transit-gateway/hub`, `network/transit-gateway/vpc-attachment`, `network/vpn`, `security/ram` |
| Many AWS accounts, or one system in two Regions | The blueprint [`many-accounts`](../blueprints/many-accounts/README.md): `organization`, `security/iam/identity-center`, `security/ram` and all that connects them |
| Basic security for an account, a zone, a registry and logins for pipelines | The blueprint [`account`](../blueprints/account/README.md) |
| One firewall for the traffic of all VPCs | The blueprint [`central-firewall`](../blueprints/central-firewall/README.md) |
| A data lake | The blueprint [`data-lake`](../blueprints/data-lake/README.md), and for rights on single columns or rows `analytics/lake-formation` |
| An AI agent with tools and memory, or answers from your own documents | The blueprint [`ai-agent`](../blueprints/ai-agent/README.md) |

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
| `network/route53/zone` with `health_check_sources` | 200 private health checks. AWS allows 5 sources for each account | Another VPC that cannot reach the addresses |
| `network/route53/profile` | All VPCs and accounts of a Region, through `security/ram` | `prod` and `dev`, both in the same account so that the fixed price is paid once |
| `network/load-balancer` | Several apps, with a rule for each name or path | Another kind, much load, or apps that must not share a security group |
| `network/waf` | Many load balancers and APIs of a Region, through `association_arns` | An app needs other rules |
| `security/cloudtrail`, `security/config` | The whole account: a second one is paid again | - |
| `network/arc` with `routing_control_cluster` | All apps: 300 switches in one cluster | - |
| `integration/ses/receiving` | Many addresses and domains | More than 40 rules |
| `security/kms` | Everything in one layer of an app | Another layer or environment, sensitive data, or another account |
| `security/secrets-manager` | Several values in one secret, as JSON | Not everybody who reads one value may read the others |

Not shareable: `database/rds/proxy` (one for each database, turn it on there with `proxy`), the caches of `integration/api-gateway/rest` and
`integration/appsync/graphql`, `network/transit-gateway/vpc-attachment`, and the paid parts of `network/traffic-mirror` and
`observability/resilience-hub`. Other modules may have a fixed price too: read "Price while idle" in their README.

## Later

We would build these when a project needs them.

| Service | What it is | Until then |
| --- | --- | --- |
| Network Firewall | A firewall for all traffic of a VPC. Costs money per hour | `network/security-group`, `network/route53/dns-firewall`. For all VPCs of an organization the blueprint [`central-firewall`](../blueprints/central-firewall/README.md) |
| DocumentDB elastic clusters | DocumentDB with shards, for very many writes | `database/documentdb`, or `database/dynamodb` for very many writes |
| Route 53 Global Resolver | DNS for clients anywhere, with filters. The provider has no resource for it yet. Would be a new module, `network/route53/global-resolver` | `network/route53/resolver` for DNS of a VPC |
| Amazon Managed Grafana | Grafana dashboards | `observability/cloudwatch/dashboard` |
| Amazon Managed Service for Prometheus | Prometheus metrics | CloudWatch metrics |
| Amazon MSK | Apache Kafka | `integration/sns` for simple messages to several receivers, `integration/eventbridge/event-bus` for events of apps, `analytics/kinesis` for streams that are read again |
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
| Global Accelerator | Standard accelerators | Custom routing: it blocks all traffic until allowed, and Terraform cannot allow it. A load balancer of another account opens the way with `global_accelerator_account_ids` |

## Left out on purpose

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
| Artifact, Continuum, Payment Cryptography, Security Agent, Security Incident Response | Niche. No project needs them | - |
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
| Lambda@Edge | Code at the edge locations of CloudFront. Slow to change, and without most settings of Lambda | Functions of `network/cloudfront` |
| CodeBuild, CodePipeline, CodeCommit, CodeArtifact | Developer tools. Pipelines run in GitHub or GitLab, and get their rights without keys | `security/iam/identity-provider` and `security/iam/role` for the pipeline |
| Connect, Chime SDK, WorkSpaces, AppStream | For call centres and desktops. No project needs them | - |
| IoT Core, IoT Greengrass, IoT SiteWise | Internet of Things. No project needs them | - |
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

[Documentation index](../README.md#documentation)
