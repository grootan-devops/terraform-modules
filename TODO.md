# TODO

## `security/security-hub`: visit later

- [ ] **Add an `alerts` input**, off by default, when the CloudWatch module is set up. Today findings reach EventBridge, but nobody is told.
  - A map, so that each entry has its own filter and SNS topic: `critical = { sns_topic_arn, severities, account_ids }`.
  - It creates the EventBridge rule and target. The caller owns the SNS topic, whose policy must allow `events.amazonaws.com`.
  - Write `event_bus_name = "default"` in the code. Security Hub sends only to that bus; another bus needs a rule that forwards.
  - Match `source = aws.securityhub`, `detail-type = Findings Imported V2` and `status = New`, so that hidden findings send nothing.
  - Only Security Hub as source: GuardDuty and Inspector findings are in it, and matching them too would alert twice.
  - AWS sends an event again when a finding changes. Decide how to avoid repeated emails.
  - No CloudWatch alarm is possible: Security Hub, Inspector and Detective publish no metrics.
- [ ] **Make `aggregation.mode` required.** `aggregation = {}` looks like "off" but turns on every Region.
- [ ] **Use the free plan in the complete example**, and show `essentials` in its own example marked as paid.

## Goal: multi-account setup

Every account sends its data to a few central accounts. Workload accounts keep nothing that only they can see.

```text
Dev / Staging / Prod
  |-- logs, metrics, traces --> Monitoring --> alarms --> email or chat
  |-- security findings ------> Security ----> alerts --> email or chat
  |-- audit history, config --> Log archive (S3)
  |-- backups ----------------> Backup
```

### Accounts

Start with the ones marked *. Security can also be Monitoring at first.

| Account | Holds | Runs (delegated admin) |
| --- | --- | --- |
| Management * | Organizations, billing. No workloads | Control Tower, RAM, Service Quotas, cost reports: these cannot be delegated |
| Security * | Findings | GuardDuty, Inspector, Security Hub, Detective, Macie, Access Analyzer, Firewall Manager, Config, CloudTrail, Security Lake |
| Log archive * | S3 buckets for audit and network logs. Almost nobody can delete | Nothing |
| Monitoring | CloudWatch logs, metrics, alarms, dashboards | CloudWatch, Health, Trusted Advisor |
| Network | Transit Gateway, VPN, firewall, DNS | IPAM, Network Manager |
| Backup | Copies of backups | AWS Backup |
| Shared services | CI/CD, container images | Identity Center, Systems Manager, Resource Explorer, StackSets, Storage Lens, Compute Optimizer |
| Dev *, Staging, Prod * | Applications | Nothing |

### Build order

Finish one before the next. Each module must meet the module standard, including "Accounts and Regions".

- [ ] 1. Audit history: `security/cloudtrail` (organization trail), then `management/config`. First, because history starts only when they are on
- [ ] 2. Findings: `security/guardduty`, then `security/macie`. `inspector`, `detective` and `security-hub` are reworked
- [ ] 3. View everything in Monitoring: `observability/cloudwatch/cross-account-observability` (logs, metrics, traces, Application Signals, Internet Monitor)
- [ ] 4. Copy logs to Monitoring: new module for `aws_observabilityadmin_centralization_rule_for_organization`
- [ ] 5. Alarms and dashboards in Monitoring, and the `alerts` input of `security/security-hub` above
- [ ] 6. Backups copied to the Backup account: `storage/backup`
- [ ] 7. When needed: events to a central EventBridge bus, Health, Resource Explorer, Systems Manager, IPAM, Security Lake

### How logs get to a central account

| Way | Use for | Limit |
| --- | --- | --- |
| Cross-account observability | Seeing logs, metrics and traces | Nothing is copied. Set up in each Region |
| Logs centralization | Copying CloudWatch logs | New logs only |
| Written straight to a central S3 bucket | CloudTrail, Config, VPC flow logs, load balancers | The bucket policy must allow each account. A load balancer needs a bucket in its Region |
| CloudWatch, then Firehose, then S3 | Everything else that must be in S3 | Every step costs money |

Where each service can send its logs:

- **CloudWatch, S3 or Firehose:** VPC flow logs, ALB, NLB, WAF, Network Firewall, VPN, VPC Lattice, CloudFront, Lambda, MSK, EventBridge, SES, Transfer Family, Bedrock Agents and AgentCore.
- **CloudWatch only, so centralize them:** ECS, Fargate, EKS control plane, CodeBuild, Glue, RDS PostgreSQL, Aurora MySQL, OpenSearch Service, API Gateway, AppSync, Cognito, Step Functions, SNS, Amazon MQ.
- **Special:** S3 access logs stay in the same account and Region, unless sent to CloudWatch. ElastiCache has no S3. Route 53 Resolver has no Firehose. Global Accelerator has only S3. EC2 needs the CloudWatch agent.

### Decide first

- [ ] Which accounts exist today, and what each one is for
- [ ] Which Regions are used. Most of this is set up once in each Region
- [ ] How long to keep logs, for each kind
- [ ] Which accounts need Detective and Macie, because they are paid for each account

Not to use: Audit Manager (closed to new customers), DevOps Guru (ends September 2027).

Checked 2026-12-23: [services that work with Organizations](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_integrate_services_list.html), [where services can send logs](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/AWS-logs-destinations-table.html).
