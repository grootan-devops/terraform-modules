# Account settings

Settings that exist once for a whole account, or once for each Region of it. They belong to the layer `account`: the platform team sets them up
before the first project, and they know no dev or prod.

| Module | Service | What it does | Call it |
| --- | --- | --- | --- |
| [`iam`](iam/README.md) | IAM | Settings of one account: alias, password policy, STS tokens | Once per account: IAM is global |
| [`s3`](s3/README.md) | S3 | Once per account: no public buckets, dashboards of the usage, and S3 Tables for Athena | Once per account. The S3 Tables catalog and the alerts are per Region |
| [`ec2`](ec2/README.md) | EC2, EBS, VPC | Settings for a whole account and Region: disk encryption, no public snapshots and images, IMDSv2, no public access to VPCs | Once per account and Region |
| [`cloudwatch`](cloudwatch/README.md) | CloudWatch | Log, metric and trace settings for a whole account | Once per account and Region |
| [`resilience`](resilience/README.md) | ARC, FIS | A message for every autoshift of AWS, and the emergency stop for failure tests | Once per account and Region |
| [`ssm`](ssm/README.md) | Systems Manager | No public documents, manage every EC2 instance, tier and speed of Parameter Store, sessions on servers without SSH and who may start them | Once per account and Region |
| [`ses`](ses/README.md) | SES | Suppression list, paid delivery dashboard (off), alarms for bounces and complaints | Once per account and Region |
| [`sns`](sns/README.md) | SNS | Limit, sender and logs of SMS | Once per account and Region |
| [`backup`](backup/README.md) | AWS Backup | Which services may be backed up, and copies between accounts | Once per account and Region |
| [`ecr`](ecr/README.md) | ECR | Scan and sign every image, copy images to other Regions and accounts | Once per account and Region |
| [`ecs`](ecs/README.md) | ECS | Defaults for all clusters: metrics, updates of Fargate, IPv6, FIPS, log mode | Once per account and Region |
| [`api-gateway`](api-gateway/README.md) | API Gateway | Lets REST and WebSocket APIs write logs | Once per account and Region |
| [`bedrock`](bedrock/README.md) | Bedrock, AgentCore | Form and terms of models, logs of all model calls, one guardrail for every call, key of the token vault | Once per account and Region. Form and terms once per account |
| [`data-catalog`](data-catalog/README.md) | Glue, Lake Formation | Encryption of the Data Catalog, admins and defaults of Lake Formation, sharing the catalog | Once per account and Region |

## Order

1. `organization` makes the accounts, if you have more than one.
2. `iam`, `s3`, `ec2` and `ssm` in each new account: they close what AWS leaves open.
3. The others when an account gets its first use of the service: `api-gateway` before the first log of a REST API, `backup` before the first
   plan, `data-catalog` before the first table, `bedrock` before the first call of a model.

**Two calls of one module in the same account and Region overwrite each other.** So they never belong into the project of one app or
environment. The services that watch an account, such as CloudTrail and GuardDuty, are in [`security`](../security/README.md).
