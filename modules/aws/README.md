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

## What only Cloud Control and awscc have

The provider `hashicorp/aws` is written by hand, so new settings of AWS come later. The provider `hashicorp/awscc` is made from the schemas of AWS and has them at once. **We do not use `awscc`.** Where one
of these is worth it, a module uses `aws_cloudcontrolapi_resource`: it is part of `hashicorp/aws`, reads the same schemas, and needs no second provider.

Compared on 2026-12-27: `hashicorp/aws` 6.75.0, the newest release, with the schemas of AWS in `us-east-1`. Look again after each new release.

### Built in already, with Cloud Control

| Module | What | Type |
| --- | --- | --- |
| `account-settings/ecr` | Signing of images | `AWS::ECR::SigningConfiguration` |
| `ai/agentcore/agent` | A harness and its endpoints | `AWS::BedrockAgentCore::Harness`, `HarnessEndpoint` |
| `ai/agentcore/gateway` | Rate limits | `AWS::BedrockAgentCore::GatewayRateLimit` |
| `ai/knowledge-base` | Policy for other accounts | `AWS::Bedrock::KnowledgeBasePolicy` |
| `analytics/athena` | Reserved capacity | `AWS::Athena::CapacityReservation` |
| `analytics/glue` | Zero-ETL integrations | `AWS::Glue::Integration` |
| `analytics/opensearch/serverless` | Indexes inside a collection, also with vectors for a knowledge base | `AWS::OpenSearchServerless::CollectionIndex` |
| `compute/ec2` | Times when AWS may do maintenance | `AWS::EC2::InstanceEventWindow` |
| `database/keyspaces` | User-defined types | `AWS::Cassandra::Type` |
| `integration/api-gateway/rest` | Keys of a usage plan | `AWS::ApiGateway::UsagePlanKey` |
| `integration/eventbridge/event-bus` | Subscribers, event sources and the policy | `AWS::EventsV2::Subscriber`, `EventSource`, `ResourcePolicy` |
| `integration/ses/receiving` | Address lists | `AWS::SES::MailManagerAddressList` |
| `integration/ses/sending` | Email templates | `AWS::SES::Template` |
| `network/route53/zone` | Protection of single records, health checks of private addresses | `AWS::Route53::RecordSetProtection`, `HealthCheckSource`, `HealthCheck` |
| `observability/cloudwatch/alarm` | Alarms on a search in logs | `AWS::CloudWatch::LogAlarm` |
| `observability/cloudwatch/log-group` | Searches in logs at fixed times | `AWS::Logs::ScheduledQuery` |
| `security/acm` | ACME endpoints, their domains and clients | `AWS::CertificateManager::AcmeEndpoint`, `AcmeDomainValidation`, `AcmeExternalAccountBinding` |
| `security/guardduty` | Lists of trusted and dangerous addresses with domain names | `AWS::GuardDuty::TrustedEntitySet`, `ThreatEntitySet` |
| `security/inspector` | CIS scans of servers | `AWS::InspectorV2::CisScanConfiguration` |
| `security/security-hub` | The hub itself | `AWS::SecurityHub::HubV2` |
| `security/ssm/parameter-store` | Parameters | `AWS::SSM::Parameter` |
| `security/verified-permissions` | The policy store | `AWS::VerifiedPermissions::PolicyStore` |
| `storage/backup` | Legal hold: backups that nobody may delete | `AWS::Backup::LegalHold` |

### Possible, not built in yet

These are resources of their own that the provider does not have, so a module can add them without a change to the others. All 44 types can be made, read and deleted through Cloud Control:

| Module | What | Type |
| --- | --- | --- |
| `account-settings/s3` | Groups of files for Storage Lens | `AWS::S3::StorageLensGroup` |
| `ai/agentcore/agent` | Test data for evaluations, own servers for a runtime, bundles of settings | `AWS::BedrockAgentCore::Dataset`, `CapacityProvider`, `ConfigurationBundle` |
| `ai/bedrock` | Checks of answers against written rules, a router that picks the model | `AWS::Bedrock::AutomatedReasoningPolicy`, `IntelligentPromptRouter` |
| `analytics/athena` | System tables with the history of queries | `AWS::Athena::SystemTables` |
| `analytics/glue` | Limits for each team, own patterns for private data | `AWS::Glue::UsageProfile`, `CustomEntityType` |
| `analytics/kinesis` | Queues and channels | `AWS::Kinesis::Queue`, `Channel` |
| `analytics/opensearch/domain` | A copy of a domain in another Region | `AWS::OpenSearchService::ReplicationPeer` |
| `compute/batch` | Licenses that jobs share, quotas for each team | `AWS::Batch::ConsumableResource`, `QuotaShare` |
| `compute/ec2` | A health check of the app on a server | `AWS::EC2::ApplicationStatusCheck` |
| `compute/ecs` | Gateways of ECS | `AWS::ECS::Gateway`, `GatewayClusterAssociations` |
| `compute/eks` | A new certificate authority of a cluster | `AWS::EKS::CertificateAuthority` |
| `compute/lambda` | An own runtime from an image | `AWS::Lambda::Runtime`, `RuntimeVersion`, `RuntimeAlias` |
| `integration/api-gateway/rest`, `integration/api-gateway/http` | A portal for developers | `AWS::APIPortal::Portal`, `Product` |
| `integration/ses/receiving` | Scanners of partners | `AWS::SES::MailManagerAddonInstance` |
| `integration/ses/sending` | Signed mail with S/MIME | `AWS::SES::EmailIdentityCertificate` |
| `management/appconfig` | Experiments | `AWS::AppConfig::ExperimentDefinition` |
| `management/license-manager` | Reports | `AWS::LicenseManager::ReportGenerator` |
| `management/resource-group` | Tags that follow the group | `AWS::ResourceGroups::TagSyncTask` |
| `network/ipam` | Prefix lists that follow the address plan | `AWS::EC2::IPAMPrefixListResolver`, `IPAMPrefixListResolverTarget` |
| `observability/resilience-hub` | Own test templates, weights of the score | `AWS::ResilienceHubV2::TestTemplate`, `ScoringConfiguration` |
| `security/cloudtrail` | Events from other tools, dashboards | `AWS::CloudTrail::Channel`, `Dashboard` |
| `security/cognito` | A copy of the users in another Region, terms of use, sessions | `AWS::Cognito::UserPoolReplica`, `Terms`, `UserPoolSessionConfigurationAttachment` |
| `security/config` | Saved searches | `AWS::Config::StoredQuery` |
| `security/ssm/node-management` | Servers in other clouds | `AWS::SSM::CloudConnector` |
| `security/verified-permissions` | A name for a policy store | `AWS::VerifiedPermissions::PolicyStoreAlias` |
| `storage/backup` | Older backups in cheaper storage, read access to an S3 backup, approval by several people | `AWS::Backup::TieringConfiguration`, `BackupAccessPoint`, `AWS::MPA::ApprovalTeam` |
| `storage/s3/table` | Storage Lens for tables | `AWS::S3Tables::StorageLens` |

Left out: types that the module covers in another way, old ones, and single actions such as a snapshot. Also `AWS::Macie::AllowList`, because no job can use such a list yet, and `AWS::SecurityHub::SecurityControl`,
which belongs to the older Security Hub CSPM that `security/security-hub` does not turn on, and `AWS::RDS::Deployment`
for blue/green updates, because it cannot switch over. The READMEs of `database/rds/instance` and `database/rds/aurora` have the steps by hand.

These are settings of a resource that the module makes with `hashicorp/aws`. Two resources cannot own the same thing, so the **whole resource** would have to move to Cloud Control. For most of them it is better to wait.
**Be careful with databases:** Cloud Control sends only the changed fields, and AWS cannot read a setting such as the key of `database/dsql` back. A later change could lose it, so that module stays on `hashicorp/aws`:

| Module | What is missing | Type and setting |
| --- | --- | --- |
| `account-settings/ecr` | Copies also delete images | `ReplicationConfiguration: DeleteReplication` |
| `ai/agentcore/agent` | Hooks of a harness, own namespace variables of a memory, hooks and processor of a runtime | `Harness: Hooks`, `Memory: NamespaceKeys`, `Runtime: HooksConfiguration, CpuConfigurations` |
| `ai/agentcore/gateway` | WAF in front of the gateway, private certificates of a target | `Gateway: WafConfiguration`, `GatewayTarget: CertificateConfigurations` |
| `ai/bedrock` | Automated Reasoning in a guardrail | `Guardrail: AutomatedReasoningPolicyConfig` |
| `analytics/athena` | Type of the connection of a federated catalog | `DataCatalog: ConnectionType` |
| `analytics/kinesis` | How records are spread over the shards | `Stream: RecordDistributionStrategy` |
| `analytics/opensearch/domain` | Engine mode, pause of snapshots, accepted warnings | `Domain: EngineMode, AutomatedSnapshotPauseOptions, AcceptedWarnings` |
| `analytics/opensearch/ingestion` | Sources inside a VPC | `Pipeline: VpcAttachmentOptions` |
| `analytics/opensearch/serverless` | Deletion protection | `Collection: DeletionProtection` |
| `analytics/redshift` | Serverless: last snapshot, copies in another Region, restore | `Namespace: FinalSnapshotName, SnapshotCopyConfigurations`, `Workgroup: SnapshotArn` |
| `compute/batch` | ECS Managed Instances, access entries of EKS | `ComputeEnvironment: ManagedInstancesProvider, AccessEntry` |
| `compute/ec2` | Deletion protection of a group, what to do with servers in a broken zone | `AutoScalingGroup: DeletionProtection, AvailabilityZoneImpairmentPolicy` |
| `compute/ecs` | Daemons that are not critical, faster metrics, early success and thresholds of a release | `Daemon: Critical`, `Service: Monitoring, EarlySuccessCriteria, ThresholdConfiguration` |
| `compute/eks` | Gateway API of the built-in load balancing | `Cluster: GatewayApi` |
| `compute/lambda-microvm` | Own key, size, hooks and build logs of an image | `MicrovmImage: KmsKeyIdentifier, Resources, Hooks, Logging` |
| `compute/lambda-web`, `compute/lambda-microvm` | Fixed public addresses | `NetworkConnector: ElasticIpConfiguration` |
| `compute/lambda` | Consumption mode of Kafka, storage mode of the code in S3 | `EventSourceMapping: ConsumptionMode`, `Function: S3ObjectStorageMode` |
| `database/dax` | IPv4, IPv6 or both | `Cluster: NetworkType` |
| `database/dsql` | Point-in-time recovery, restore, more metrics | `Cluster: RecoveryPeriodInDays, Source, MetricGroups` |
| `database/dynamodb` | Vector indexes | `Table: VectorIndexes` |
| `database/elasticache` | Last backup of a serverless cache | `ServerlessCache: FinalSnapshotName` |
| `database/keyspaces` | Stream of changes, warm throughput | `Table: CdcSpecification, WarmThroughput` |
| `database/neptune` | Restore to a point in time | `DBCluster: RestoreToTime, UseLatestRestorableTime` |
| `database/rds/instance` | More than one disk for the data | `DBInstance: AdditionalStorageVolumes` |
| `database/rds/proxy` | IPv4 or IPv6 of an additional endpoint | `DBProxyEndpoint: EndpointNetworkType` |
| `integration/eventbridge/scheduler` | The new event bus as a target | `Schedule: EventBridgePutEventsV2Parameters` |
| `integration/ses/sending` | Keep sent mail in an archive | `ConfigurationSet: ArchivingOptions` |
| `network/client-vpn` | Checks of the device, an authorization policy | `ClientVpnEndpoint: DevicePostureOptions, AuthorizationPolicy` |
| `network/cloudfront` | Tenants: take over a domain, a fallback for viewers | `DistributionTenant: OnDomainTakeover`, `ConnectionGroup: ViewerFallback` |
| `network/route53/profile` | Priority of a second profile | `ProfileAssociation: Priority` |
| `network/route53/resolver` | Delegation rules, server name of a DoH target, DNS64 | `ResolverRule: DelegationRecord, ServerNameIndication`, `ResolverEndpoint: Dns64Enabled` |
| `network/route53/zone` | Answers by zone, features of a zone | `RecordSet: AZAffinity`, `HostedZone: HostedZoneFeatures` |
| `network/transit-gateway/hub` | Several paths at the same time to another transit gateway | `TransitGatewayPeeringAttachment: MultipathResilienceMode` |
| `network/vpc-endpoint-service` | Who pays | `VPCEndpointService: PayerResponsibility` |
| `network/vpc-lattice` | Longest time of a request | `Service: MaxRequestDurationSeconds` |
| `network/vpc` | How long a NAT gateway waits before it goes | `NatGateway: MaxDrainDurationSeconds` |
| `observability/cloudwatch/cross-account-observability` | Keep the mask on copied logs, deletion protection of the copy | `OrganizationCentralizationRule: CentralizeWithDataProtection, LogGroupDeletionProtection` |
| `observability/cloudwatch/website-monitoring` | Canaries in several Regions | `Canary: Replicas` |
| `observability/resilience-hub` | Reports in S3 | `Service: ReportConfiguration` |
| `security/cloudtrail` | Summaries of many equal events | `Trail: AggregationConfigurations` |
| `security/cognito` | Own key, passkeys with a required second factor, SMS by End User Messaging, routing of a domain | `UserPool: KeyConfiguration, WebAuthnFactorConfiguration, EumsSms`, `UserPoolDomain: Routing` |
| `security/config` | Resources in Google Cloud | `Connector: Gcp` |
| `security/iam/role` | Longest time of a sign-in | `Role: MaxSigninSessionDuration` |
| `security/macie` | Automated discovery | `Session: AutomatedDiscoveryStatus` |
| `security/ssm/patching`, `security/ssm/node-management` | Own role for State Manager | `Association: AssociationDispatchAssumeRole` |
| `storage/backup` | Index for the search in backups | `BackupPlan: IndexActions` |
| `storage/s3/table` | Metrics, access logs, storage class | `TableBucket: MetricsConfiguration, LoggingConfiguration, StorageClassConfiguration` |
| `storage/s3/vector` | Full-text search, access logs | `Index: TextSearchConfigurations`, `VectorBucket: LoggingConfiguration` |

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
