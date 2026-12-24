# AWS Config Module

Records the settings of your resources, and checks them with rules. You name a service, and **all** rules of AWS for it are on. You can leave single ones out.

With only the required inputs it records everything and stores the history in your bucket. **No service is checked until you name it in `resources`.**

### Architecture & Managed Resources

```mermaid
flowchart LR
  res[Your resources] --> recorder["aws_config_configuration_recorder.this"]
  role["module.role"] --> recorder
  recorder --> channel["aws_config_delivery_channel.this"] --> bucket[storage/s3/standard]
  recorder --> rules["aws_config_config_rule.catalog[rule]"]
  resources[resources] -->|rules.json| rules
  own[rules] --> ownrules["aws_config_config_rule.own[key]"]
  rules --> fix["aws_config_remediation_configuration.this[rule]"]
  ownrules --> fix
  packs[conformance_packs] --> pack["aws_config_conformance_pack.this[key]"]
  rules --> alert["aws_cloudwatch_event_rule.alert[label]"] --> topic[integration/sns]
  aggregator[aggregator] --> view["aws_config_configuration_aggregator.this"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_config_configuration_recorder.this`, `aws_config_configuration_recorder_status.this`, `aws_config_delivery_channel.this` | On | `create_recorder`, `recording`, `bucket_name` |
| `module.role` ([`security/iam/role`](../iam/role/README.md)) | On | Off with `role` |
| `aws_config_config_rule.catalog["<rule>"]` | Off: all rules of each service that you name | `resources` |
| `aws_config_config_rule.own["<key>"]`, `aws_lambda_permission.config["<key>"]` | One per entry | `rules` |
| `aws_config_remediation_configuration.this["<rule>"]` | One per entry | `remediations` |
| `aws_config_conformance_pack.this["<key>"]` | One per entry | `conformance_packs` |
| `aws_config_organization_managed_rule.this`, `aws_config_organization_custom_policy_rule.this`, `aws_config_organization_custom_rule.this` | One per entry | `organization_rules` |
| `aws_config_organization_conformance_pack.this["<key>"]` | One per entry | `organization_conformance_packs` |
| `aws_config_configuration_aggregator.this`, `module.aggregator_role` | Off | `aggregator` |
| `aws_config_aggregate_authorization.this["<label>"]` | One per entry | `allow_aggregation_by` |
| `aws_config_connector.azure["<label>"]` | One per entry | `azure_connectors` |
| `aws_config_retention_configuration.this` | Off | `retention_days` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | One per entry | `alerts` |
| `terraform_data.region` | On. Nothing in AWS: it keeps the name of the role | - |

**Call it once for each account and Region with a recorder.** AWS allows only one. Other calls use `create_recorder = false`.

#### Rules by service

```hcl
resources = {
  s3  = {}
  rds = { disabled_rules = ["rds-multi-az-support"] }
  ec2 = { parameters = { "desired-instance-type" = { instanceType = "t4g.small,m8g.large" } } }
}
```

- A service turns on all its rules. `disabled_rules` leaves some out.
- **Some rules need a value from you.** They stay off until `parameters` has it. The output `waiting_rules` names them.
- **Some rules do not exist in every Region.** They stay off there. The output `missing_rules` names them.
- `parameters` also changes the values that AWS uses, such as `maxAccessKeyAge` of `access-keys-rotated`.
- Some rules contradict what you want, such as `s3-bucket-cross-region-replication-enabled` for a small app. Look at the first results, then use `disabled_rules`.

555 rules in 60 services. [`rules.json`](rules.json) has their names, with a sentence about each.

| Service | Rules | Rules that need a value: their parameters |
| --- | --- | --- |
| `acm` | 5 | - |
| `amplify` | 13 | `amplify-app-platform-check`: `approvedPlatform` |
| `api_gateway` | 16 | `api-gw-endpoint-type-check`: `endpointConfigurationTypes` |
| `appconfig` | 13 | - |
| `appsync` | 7 | `appsync-authorization-check`: `AllowedAuthorizationTypes` |
| `athena` | 7 | - |
| `aurora` | 24 | `aurora-meets-restore-time-target`: `maxRestoreTime`, `rds-global-cluster-aurora-mysql-supported-version`: `minSupportedEngineVersion`, `rds-global-cluster-aurora-postgresql-supported-version`: `minSupportedEngineVersion` |
| `auto_scaling` | 5 | - |
| `backup` | 4 | - |
| `batch` | 10 | `batch-managed-compute-env-allocation-strategy-check`: `allocationStrategy`, `batch-managed-spot-compute-environment-max-bid`: `maxBidPercentage` |
| `bedrock` | 1 | - |
| `bedrock_agentcore` | 8 | - |
| `cloudfront` | 14 | `cloudfront-ssl-policy-check`: `securityPolicies` |
| `cloudtrail` | 11 | - |
| `cloudwatch` | 10 | `cloudwatch-alarm-resource-check`: `metricName`, `resourceType`, `cloudwatch-alarm-settings-check`: `metricName` |
| `cognito` | 8 | - |
| `dax` | 2 | - |
| `documentdb` | 6 | - |
| `dsql` | 3 | - |
| `dynamodb` | 11 | `dynamodb-meets-restore-time-target`: `maxRestoreTime` |
| `ebs` | 11 | `ebs-meets-restore-time-target`: `maxRestoreTime` |
| `ec2` | 24 | `approved-amis-by-id`: `amiIds`, `approved-amis-by-tag`: `amisByTagKeyAndValue`, `desired-instance-tenancy`: `tenancy`, `desired-instance-type`: `instanceType`, `ec2-meets-restore-time-target`: `maxRestoreTime` |
| `ecr` | 5 | - |
| `ecs` | 17 | `ecs-no-environment-secrets`: `secretKeys` |
| `efs` | 14 | `efs-meets-restore-time-target`: `maxRestoreTime` |
| `eks` | 10 | `eks-cluster-oldest-supported-version`: `oldestVersionSupported`, `eks-cluster-supported-version`: `oldestVersionSupported`, `eks-nodegroup-supported-version-check`: `oldestVersionSupported` |
| `elasticache` | 10 | `elasticache-supported-engine-version`: `latestMemcachedVersion`, `latestRedisVersion` |
| `eventbridge` | 5 | - |
| `firehose` | 1 | - |
| `glue` | 4 | `glue-spark-job-supported-version`: `minimumSupportedGlueVersion` |
| `guardduty` | 11 | - |
| `iam` | 26 | `iam-customer-policy-blocked-kms-actions`: `blockedActionsPatterns`, `iam-inline-policy-blocked-kms-actions`: `blockedActionsPatterns`, `iam-oidc-provider-client-id-list-check`: `allowedClientIds`, `iam-policy-in-use`: `policyARN`, `iam-role-managed-policy-check`: `managedPolicyArns` |
| `inspector` | 4 | - |
| `keyspaces` | 1 | - |
| `kinesis` | 2 | - |
| `kms` | 4 | - |
| `lambda` | 13 | `lambda-function-application-log-level-check`: `logLevel`, `lambda-function-settings-check`: `runtime`, `lambda-function-system-log-level-check`: `logLevel` |
| `load_balancer` | 22 | `alb-desync-mode-check`: `desyncMode`, `elbv2-predefined-security-policy-ssl-check`: `sslPolicies` |
| `macie` | 2 | - |
| `memorydb` | 1 | - |
| `neptune` | 10 | - |
| `opensearch` | 12 | - |
| `organization` | 2 | - |
| `rds` | 29 | `rds-meets-restore-time-target`: `maxRestoreTime` |
| `redshift` | 21 | - |
| `resilience` | 4 | - |
| `route53` | 9 | - |
| `s3` | 30 | `s3-bucket-blacklisted-actions-prohibited`: `blacklistedActionPattern`, `s3-bucket-policy-not-more-permissive`: `controlPolicy`, `s3-meets-restore-time-target`: `maxRestoreTime` |
| `secrets_manager` | 5 | - |
| `security_hub` | 1 | - |
| `ses` | 2 | - |
| `sns` | 3 | - |
| `sqs` | 3 | - |
| `ssm` | 11 | `ec2-managedinstance-applications-blacklisted`: `applicationNames`, `ec2-managedinstance-applications-required`: `applicationNames`, `ec2-managedinstance-inventory-blacklisted`: `inventoryNames`, `ec2-managedinstance-platform-check`: `platformType` |
| `step_functions` | 2 | - |
| `tags` | 1 | `required-tags`: `tag1Key` |
| `transit_gateway` | 2 | - |
| `vpc` | 32 | `service-vpc-endpoint-enabled`: `serviceName`, `vpc-endpoint-enabled`: `serviceNames` |
| `vpn` | 7 | - |
| `waf` | 4 | - |

The list is that of AWS from 2026-12-25, for the services of this repository. Left out: rules that AWS has stopped or is removing, and rules for old features, such as launch
configurations, origin access identities and CloudTrail Lake. For another service, such as SageMaker, use `rules` with `managed_rule`.

#### Your own rules

| Field of `rules` | Use it for |
| --- | --- |
| `managed_rule` | A rule of AWS that is in none of the services, such as `CLOUDFORMATION_TERMINATION_PROTECTION_CHECK` |
| `policy` | A short text in the [Guard language](https://docs.aws.amazon.com/cfn-guard/latest/ug/writing-rules.html). No function needed |
| `lambda_function_arn` | A check that needs code |

#### Repairs

`remediations` starts a runbook of Systems Manager for a resource that breaks a rule. By default a person clicks on it in the console. **With `automatic = true` AWS changes your resources by itself**, also
those of other Terraform code, which then shows a change. Try it by hand first.

#### Many accounts

| You want | Do |
| --- | --- |
| The same rules everywhere | `organization_rules`, `organization_conformance_packs`, in the management account or the delegated administrator |
| One view | `aggregator = { organization = true }` in one account |
| One view without an organization | `aggregator = { account_ids = [...] }`, and `allow_aggregation_by` in each of these accounts |

Another account becomes delegated administrator with `delegated_administrators` of [`organization`](../../organization/README.md): `config.amazonaws.com` for the view, and `config-multiaccountsetup.amazonaws.com` for rules.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `aggregator` there, and `allow_aggregation_by` here |
| Create it in another Region | One call for each Region, with `recording = { global_resources = false }` in all but one |
| Copy it to other Regions | Not needed: `aggregator` shows all Regions. The bucket can be the same for all |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Checks before a resource is made (proactive mode) | Console or CLI | |
| Saved queries | Console or CLI | |

### Security & Compliance Guardrails

- The role trusts only AWS Config for this account. It may read settings, and write only into its folder of the bucket.
- The bucket can be in another account, such as one for audits, so that nobody here can change the history.

#### Key policy

The key needs `config.amazonaws.com` with `kms:Decrypt` and `kms:GenerateDataKey`, as in the complete example. A bucket in another account needs a key that the role of this account may use.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AWS. The files in the bucket stay after a destroy. |
| Backup | The bucket keeps the history. |
| Encryption | Your key by default. `encryption = "aws_key"` leaves it to the bucket. |
| Encryption in transit | AWS Config uses only TLS. |
| Logging | Calls are in CloudTrail. |
| Alarms | AWS does not document the dimensions of the metrics of Config, so there is none. `alerts` tells you when the history cannot be stored. |
| IAM | One role for the recorder, or yours. |
| Public access | None. |
| High availability | Regional, run by AWS. |
| Secrets | None. |
| Cost | For each recorded change, and **for each check of each rule**: [prices](https://aws.amazon.com/config/pricing/). `every = "day"` and `disabled_rules` make it cheaper. |

#### Alerts

| Event | You get a message when |
| --- | --- |
| `non_compliant` (default) | A resource breaks a rule. **After the first apply that can be many** |
| `compliant` | A resource is right again |
| `delivery_failed` (default) | The history cannot be stored in the bucket |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "config" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/config?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "main"
  bucket_name = "shop-dev-config-history"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  resources = {
    s3  = {}
    rds = { disabled_rules = ["rds-multi-az-support"] }
  }
}
```

### Complete Production Example

Seven services with their rules, two own rules, a repair by click, a view over two accounts and alerts.

These cannot be combined: `create_recorder = false` and `bucket_name`; `role` and `managed_policy_arns` or `permissions_boundary_arn`; `account_ids` and `organization`; two of `managed_rule`, `policy` and `lambda_function_arn`.

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "config"
  service_principals = {
    config = {
      service         = "config.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-config-alerts" }
    }
  }
}

module "history" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "config-history"
  kms_key_arn  = module.kms.arn
  log_delivery = ["config"]
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "config-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "repair_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "config-repair"
  trusted_services    = ["ssm.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AmazonSSMAutomationRole"]
}

module "config" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/config?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "main"
  bucket_name    = module.history.ready.name
  kms_key_arn    = module.kms.arn
  retention_days = 365

  recording = {
    every                = "change"
    day_types            = ["AWS::EC2::NetworkInterface"]
    snapshot_every_hours = 24
  }

  resources = {
    s3         = { disabled_rules = ["s3-bucket-mfa-delete-enabled", "s3-bucket-cross-region-replication-enabled"] }
    rds        = {}
    iam        = { parameters = { "access-keys-rotated" = { maxAccessKeyAge = "60" } } }
    kms        = {}
    cloudtrail = {}
    tags       = { parameters = { "required-tags" = { tag1Key = "Application", tag2Key = "Environment" } } }
    ec2        = { parameters = { "desired-instance-type" = { instanceType = "t4g.small,m8g.large" } } }
  }

  rules = {
    table-recovery = {
      description    = "Every table can go back in time"
      resource_types = ["AWS::DynamoDB::Table"]
      policy         = <<-GUARD
        rule recovery when resourceType == "AWS::DynamoDB::Table" {
          supplementaryConfiguration.ContinuousBackupsDescription.pointInTimeRecoveryDescription.pointInTimeRecoveryStatus == "ENABLED"
        }
      GUARD
    }

    stack-protection = { managed_rule = "CLOUDFORMATION_TERMINATION_PROTECTION_CHECK" }
  }

  remediations = {
    s3-bucket-versioning-enabled = {
      document           = "AWS-ConfigureS3BucketVersioning"
      role_arn           = module.repair_role.arn
      resource_parameter = "BucketName"
      parameters         = { VersioningState = "Enabled" }
    }
  }

  aggregator = { account_ids = ["444455556666"] }

  alerts = { team = { sns_topic_arn = module.alerts.arn } }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `create_recorder` | Record settings. `false` when somebody else does already. | `bool` | `true` | No |
| `bucket_name` | Bucket for the history. | `string` | `null` | With `create_recorder` |
| `bucket_prefix` | Folder in the bucket. | `string` | `null` | No |
| `encryption` | `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key, in the Region of the bucket. | `string` | `null` | With `customer_key` |
| `changes_topic_arn` | SNS topic for every change, in JSON. | `string` | `null` | No |
| `recording` | `{ record = "all", resource_types = [], global_resources = true, every = "change", day_types = [], change_types = [], snapshot_every_hours = 24 }`. | `object({...})` | `{}` | No |
| `retention_days` | How long AWS Config keeps the history: 30 to 2557. | `number` | `null` | No |
| `resources` | Service to `{ disabled_rules = [], parameters = {} }`. See [Rules by service](#rules-by-service). **Paid.** | `map(object({...}))` | `{}` | No |
| `rules` | Name to `{ description, managed_rule, policy, lambda_function_arn, parameters, resource_types, resource_id, tag_key, tag_value, on_change = true, every_hours, debug_logs = false }`. | `map(object({...}))` | `{}` | No |
| `remediations` | Name of a rule to `{ document, document_version, automatic = false, role_arn, resource_parameter, parameters, list_parameters, resource_type, attempts = 5, retry_seconds = 60, parallel_percent = 10, error_percent = 50 }`. | `map(object({...}))` | `{}` | No |
| `conformance_packs` | Name to `{ template, template_s3_uri, parameters, bucket_name, bucket_prefix }`. | `map(object({...}))` | `{}` | No |
| `organization_rules` | As `rules`, with `excluded_accounts` and without `debug_logs`. | `map(object({...}))` | `{}` | No |
| `organization_conformance_packs` | As `conformance_packs`, with `excluded_accounts`. | `map(object({...}))` | `{}` | No |
| `aggregator` | `{ account_ids }` or `{ organization = true }`, with `regions` (all when empty). | `object({...})` | `null` | No |
| `allow_aggregation_by` | Label to `{ account_id, region }`. | `map(object({...}))` | `{}` | No |
| `azure_connectors` | Label to `{ client_id, tenant_id }`. | `map(object({...}))` | `{}` | No |
| `role` | `{ arn }` of your own role. | `object({...})` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module. | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Limits the roles of the module. | `string` | `null` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the recorder. Null without one. | No |
| `role_arn` | Role of the recorder. Null without one. | No |
| `rule_arns` | Rule to ARN. | No |
| `waiting_rules` | Rules that are off, to the parameters they need. | No |
| `missing_rules` | Rules that AWS does not have in this Region. | No |
| `conformance_pack_arns` | Pack to ARN. | No |
| `organization_rule_arns` | Rule of the organization to ARN. | No |
| `aggregator_arn` | Null without one. | No |
| `azure_connector_arns` | Label to ARN, for Security Hub. | No |
| `alert_rule_arns` | Label of each alert to the ARN of its rule. | No |
