# AWS Modules

What we have, what may come later, and what we ignore. The README of each area says what its modules do. The
[AWS module guide](../../docs/aws-module-guide.md) says which modules belong together, and what to use in place of a missing service.

- Open the README of a module to see how to use it. Do not write plain resources for something that a module does.
- **A service is not under "Available"? Ask first**, and do not build it without a decision.
- A whole project, wired and with values for dev to prod: [`blueprints/`](../../blueprints/README.md). For tools and AI:
  [`catalog.json`](catalog.json) has the inputs, outputs and connections of every module.
- How everything connects:
  - "Connects to" in each README says which output of which module fits an input.
  - An output that ends with `_policy_json` is a right. It fits `inline_policies` of every compute module and of `security/iam/role`.
  - `kms_key_arn` takes a key of [`security/kms`](security/kms/README.md), one for each layer of an app.
  - "Values by environment" has what differs between dev and prod. All the rest, above all security, is the same everywhere.
- New and changed modules follow the [module standard](../../docs/module-standard/README.md).

## Other accounts, Regions and organizations

Every module works in any account and Region: pass a provider with `providers = { aws = aws.<alias> }`. Two calls in two Regions of one account
never take the same name. "Accounts and Regions" in each README says which input lets another account in, and what the other side sets.

| You want | How |
| --- | --- |
| Another account uses something of yours | The input that the README names, such as `reader_arns`, `shared_with` or `policy_statements`. Everything is closed by default |
| Whole organizations, also several | `organization_ids`, or one entry for each in a map. With your own statements: the condition `aws:PrincipalOrgID` with a list |
| Networks, address pools, DNS rules and other things that AWS shares by itself | [`security/ram`](security/ram/README.md), and `accept_shares` outside your organization |
| A private path into another account | [`network/vpc-endpoint-service`](network/vpc-endpoint-service/README.md) and [`network/vpc-endpoint`](network/vpc-endpoint/README.md), [`network/vpc-lattice`](network/vpc-lattice/README.md), or [`network/transit-gateway/hub`](network/transit-gateway/hub/README.md) |
| Logs and metrics of all accounts in one place | [`cross-account-observability`](observability/cloudwatch/cross-account-observability/README.md) |
| Security findings of all accounts in one place | `delegated_admin_account_id` and `members` of `guardduty`, `inspector`, `macie`, `detective`, and `aggregator` of `config` |
| A role that another account takes | `trusted_principals` of [`security/iam/role`](security/iam/role/README.md). This works for every service, also when AWS has no other way |
| A copy in another Region | "Copy it to other Regions" in the README, such as `replicas`, `replication`, `global` or `copy_to` |

**A key belongs to it:** an encrypted queue, bucket or table opens for another account only when its KMS key does too. See "Key policy" in the
README, and [`security/kms`](security/kms/README.md).

## Available

125 modules, all finished.

| Area | Modules |
| --- | --- |
| **[Accounts (once per account)](account-settings/README.md)** | [`organization`](organization), [`account-settings/iam`](account-settings/iam), [`account-settings/s3`](account-settings/s3), [`account-settings/ec2`](account-settings/ec2), [`account-settings/cloudwatch`](account-settings/cloudwatch), [`account-settings/resilience`](account-settings/resilience), [`account-settings/ssm`](account-settings/ssm), [`account-settings/ses`](account-settings/ses), [`account-settings/sns`](account-settings/sns), [`account-settings/backup`](account-settings/backup), [`account-settings/ecr`](account-settings/ecr), [`account-settings/ecs`](account-settings/ecs), [`account-settings/api-gateway`](account-settings/api-gateway), [`account-settings/bedrock`](account-settings/bedrock), [`account-settings/data-catalog`](account-settings/data-catalog) |
| **[Security and access](security/README.md)** | [`security/kms`](security/kms), [`security/iam/role`](security/iam/role), [`security/iam/identity-center`](security/iam/identity-center), [`security/iam/identity-provider`](security/iam/identity-provider), [`security/iam/user`](security/iam/user), [`security/iam/group`](security/iam/group), [`security/ram`](security/ram), [`security/cognito`](security/cognito), [`security/verified-permissions`](security/verified-permissions), [`security/secrets-manager`](security/secrets-manager), [`security/ssm/parameter-store`](security/ssm/parameter-store), [`security/ssm/patching`](security/ssm/patching), [`security/ssm/node-management`](security/ssm/node-management), [`security/acm`](security/acm), [`security/cloudtrail`](security/cloudtrail), [`security/config`](security/config), [`security/security-hub`](security/security-hub), [`security/guardduty`](security/guardduty), [`security/inspector`](security/inspector), [`security/macie`](security/macie), [`security/detective`](security/detective), [`security/security-lake`](security/security-lake) |
| **[Monitoring and resilience](observability/README.md)** | [`observability/cloudwatch/log-group`](observability/cloudwatch/log-group), [`observability/cloudwatch/alarm`](observability/cloudwatch/alarm), [`observability/cloudwatch/dashboard`](observability/cloudwatch/dashboard), [`observability/cloudwatch/website-monitoring`](observability/cloudwatch/website-monitoring), [`observability/cloudwatch/network-monitoring`](observability/cloudwatch/network-monitoring), [`observability/cloudwatch/export`](observability/cloudwatch/export), [`observability/cloudwatch/cross-account-observability`](observability/cloudwatch/cross-account-observability), [`observability/resilience-hub`](observability/resilience-hub) |
| **[Compute, containers and hosting](compute/README.md)** | [`compute/lambda`](compute/lambda), [`compute/lambda-web`](compute/lambda-web), [`compute/lambda-microvm`](compute/lambda-microvm), [`compute/ecs`](compute/ecs), [`compute/eks`](compute/eks), [`compute/ecr`](compute/ecr), [`compute/ec2`](compute/ec2), [`compute/batch`](compute/batch), [`hosting/amplify`](hosting/amplify) |
| **[Storage](storage/README.md)** | [`storage/s3/standard`](storage/s3/standard), [`storage/s3/table`](storage/s3/table), [`storage/s3/vector`](storage/s3/vector), [`storage/s3/files`](storage/s3/files), [`storage/s3/express`](storage/s3/express), [`storage/s3/multi-region-access-point`](storage/s3/multi-region-access-point), [`storage/efs`](storage/efs), [`storage/backup`](storage/backup) |
| **[Databases](database/README.md)** | [`database/rds/instance`](database/rds/instance), [`database/rds/aurora`](database/rds/aurora), [`database/rds/proxy`](database/rds/proxy), [`database/dsql`](database/dsql), [`database/dynamodb`](database/dynamodb), [`database/dax`](database/dax), [`database/elasticache`](database/elasticache), [`database/memorydb`](database/memorydb), [`database/documentdb`](database/documentdb), [`database/neptune`](database/neptune), [`database/keyspaces`](database/keyspaces) |
| **[Networking and content delivery](network/README.md)** | [`network/vpc`](network/vpc), [`network/security-group`](network/security-group), [`network/ipam`](network/ipam), [`network/vpc-endpoint`](network/vpc-endpoint), [`network/vpc-endpoint-service`](network/vpc-endpoint-service), [`network/vpc-lattice`](network/vpc-lattice), [`network/vpc-peering`](network/vpc-peering), [`network/transit-gateway/hub`](network/transit-gateway/hub), [`network/transit-gateway/vpc-attachment`](network/transit-gateway/vpc-attachment), [`network/vpn`](network/vpn), [`network/client-vpn`](network/client-vpn), [`network/load-balancer`](network/load-balancer), [`network/cloudfront`](network/cloudfront), [`network/global-accelerator`](network/global-accelerator), [`network/waf`](network/waf), [`network/route53/zone`](network/route53/zone), [`network/route53/resolver`](network/route53/resolver), [`network/arc`](network/arc), [`network/route53/dns-firewall`](network/route53/dns-firewall), [`network/route53/profile`](network/route53/profile), [`network/traffic-mirror`](network/traffic-mirror) |
| **[Messages and APIs](integration/README.md)** | [`integration/sqs`](integration/sqs), [`integration/sns`](integration/sns), [`integration/eventbridge/rules`](integration/eventbridge/rules), [`integration/eventbridge/event-bus`](integration/eventbridge/event-bus), [`integration/eventbridge/scheduler`](integration/eventbridge/scheduler), [`integration/eventbridge/pipe`](integration/eventbridge/pipe), [`integration/step-functions`](integration/step-functions), [`integration/api-gateway/http`](integration/api-gateway/http), [`integration/api-gateway/rest`](integration/api-gateway/rest), [`integration/appsync/graphql`](integration/appsync/graphql), [`integration/appsync/events`](integration/appsync/events), [`integration/ses/sending`](integration/ses/sending), [`integration/ses/receiving`](integration/ses/receiving) |
| **[Data and analytics](analytics/README.md)** | [`analytics/kinesis`](analytics/kinesis), [`analytics/firehose`](analytics/firehose), [`analytics/pipeline`](analytics/pipeline), [`analytics/glue`](analytics/glue), [`analytics/athena`](analytics/athena), [`analytics/lake-formation`](analytics/lake-formation), [`analytics/redshift`](analytics/redshift), [`analytics/opensearch/domain`](analytics/opensearch/domain), [`analytics/opensearch/serverless`](analytics/opensearch/serverless), [`analytics/opensearch/ingestion`](analytics/opensearch/ingestion) |
| **[AI](ai/README.md)** | [`ai/bedrock`](ai/bedrock), [`ai/knowledge-base`](ai/knowledge-base), [`ai/agentcore/gateway`](ai/agentcore/gateway), [`ai/agentcore/agent`](ai/agentcore/agent) |
| **[Management](management/README.md)** | [`management/appconfig`](management/appconfig), [`management/resource-explorer`](management/resource-explorer), [`management/resource-group`](management/resource-group), [`management/license-manager`](management/license-manager) |

## Later

Not needed by a project yet. We build one when a project needs it.

| Area | Services |
| --- | --- |
| **Data and analytics** | MSK (Kafka), Managed Service for Apache Flink, EMR, Managed Airflow |
| **AI** | SageMaker AI, SageMaker Unified Studio |
| **Databases** | Timestream for InfluxDB, DocumentDB elastic clusters |
| **Storage** | FSx |
| **Monitoring** | Managed Grafana, Managed Service for Prometheus |
| **Messages** | Amazon MQ, AppFlow, End User Messaging (SMS) |
| **Networking** | Network Firewall, Route 53 Global Resolver (Terraform cannot create it yet) |

## Ignored

| Reason | Services |
| --- | --- |
| **Niche** | Outposts, Parallel Computing Service, Red Hat OpenShift Service on AWS, Oracle Database@AWS, Storage Gateway, Recycle Bin, Elastic Disaster Recovery, RTB Fabric, Data Transfer Terminal, Cloud WAN, VPC Route Server, Verified Access, B2B Data Interchange, Device Farm, Location Service, Clean Rooms, DataZone, Entity Resolution, Glue DataBrew, QuickSight, AWS Context, CloudWatch Omni, AWS Agent Registry, Amazon Nova Act, HealthLake, HealthOmics, HealthImaging, Comprehend Medical, Bio Discovery, Payment Cryptography, Signer, Artifact, Continuum, Security Agent, Security Incident Response |
| **Niche areas** | Internet of Things, media, satellite, quantum, blockchain, game development, end user computing (WorkSpaces), business applications (Connect, Chime SDK), developer tools (CodeBuild, CodePipeline), billing and support |
| **Not needed** | Control Tower, Compute Optimizer, Private CA, Firewall Manager, Directory Service, CloudHSM, Direct Connect, Cloud Map, Shield Advanced, Security Hub CSPM, Network Security Manager |
| **A module that we have does it** | Lightsail, Elastic Beanstalk, Serverless Application Repository, EC2 Image Builder, SWF |
| **Bedrock does it, or an app calls it directly** | Comprehend, Lex, Personalize, Polly, Rekognition, Textract, Transcribe, Translate, Amazon Q, Claude Platform on AWS |
| **Only for migrations** | DMS, DataSync, Transfer Family, AWS Transform, Elastic VMware Service |
| **Console tools, or Terraform does it** | CloudFormation, Service Catalog, Launch Wizard, Trusted Advisor, Well-Architected Tool, Health Dashboard, Service Quotas, User Notifications, Amazon Q Developer in chat applications |
| **AWS ends or closed it** | App Runner, App Mesh, CloudSearch, Kendra, Q Business, Audit Manager, DevOps Guru, Data Exchange, Managed Blockchain, Proton, Pinpoint, WorkMail, Snow Family and more: [full list with dates](../../docs/aws-module-guide.md#never-use) |
