# AWS Security Lake Module

Collects the security logs of all your accounts and Regions in buckets of one account, all in the same format (OCSF), and lets
other accounts and tools read them. One call sets up the data lake, the logs to collect, the readers and all roles.

With only the required inputs you get an empty data lake in one Region, encrypted with your KMS key. Logs are deleted after a year.
Nothing is collected until you add `sources`, and nobody else can read it.

> **Call this module once, in one account.** With an organization this is the delegated administrator of Security Lake, best the
> account for log archives, never the management account. See [Before the first apply](#before-the-first-apply).

### Architecture & Managed Resources

```mermaid
flowchart LR
  aws["AWS logs of all accounts: CloudTrail, VPC, DNS, EKS, WAF, Security Hub"] -->|sources| main[Bucket in the main Region]
  aws -->|sources| other[Bucket in another Region]
  tool[Other tool, such as Okta] -->|custom_sources| main
  other -->|copy_to_main_region| main
  kms[security/kms] -->|kms_key_arn| main
  main -->|subscribers, access data| siem[Tool that reads the files]
  main -->|subscribers, access query| athena[Athena in another account]
  main -->|notification| queue[SQS queue or HTTPS address]
  main -->|size| alarms[observability/cloudwatch/alarm]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_securitylake_data_lake.this` | Always, in the Region of the provider (the main Region) | `encryption`, `kms_key_arn`, `retention` |
| `aws_securitylake_data_lake.other["<region>"]` | One for each Region | `other_regions` |
| `aws_securitylake_aws_log_source.this["<source>"]` | One for each source | `sources` |
| `aws_securitylake_custom_log_source.this["<name>-<region>"]` | One for each custom source and Region | `custom_sources` |
| `aws_securitylake_subscriber.this["<label>"]` | One for each reader | `subscribers` |
| `aws_securitylake_subscriber_notification.this["<label>"]` | With `notification` | `subscribers[*].notification` |
| `module.metastore_role[0]` ([`security/iam/role`](../iam/role/README.md)) | Always, unless you bring your own | `roles.metastore` |
| `module.replication_role[0]` | With `copy_to_main_region` | `roles.replication` |
| `module.crawler_role["<name>"]` | One for each custom source | `roles.crawler` |
| `module.notification_role[0]` | With an HTTPS address in `notification` | `roles.notification` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` and a threshold | `alarms` |

AWS creates more itself: the buckets, Glue tables, SQS queues, Lambda functions, and a role for each custom source and subscriber.

The order is fixed with `depends_on`: roles, main Region, other Regions, sources, subscribers. AWS refuses a copy to a Region without a
data lake, and a reader without its source.

#### Before the first apply

| Step | Where | How |
| --- | --- | --- |
| 1. Trust Security Lake | Management account | `securitylake.amazonaws.com` in `trusted_services` of `organization` |
| 2. Name the administrator | Management account | `aws securitylake register-data-lake-delegated-administrator --account-id <account>`. **Not with `organization`:** AWS does not support it that way |
| 3. A CloudTrail trail | Management account | Only for `CLOUD_TRAIL_MGMT`: a trail of the organization for all Regions, with read and write events |
| 4. This module | The administrator account | `terraform apply`. It can take an hour |
| 5. New accounts | The administrator account | See [What this module cannot set](#what-this-module-cannot-set) |

**One account without an organization:** skip steps 1, 2 and 5.

#### Choosing inputs

| You need | Use |
| --- | --- |
| Logs of all accounts | `sources = { VPC_FLOW = {} }` |
| Logs of some accounts, or only this one | `accounts = ["<account>"]` in the source |
| Logs of more Regions | `other_regions`. Every source then collects there too, unless it has `regions` |
| One place to read all Regions | `copy_to_main_region = true`. You pay for the storage twice |
| Logs of a tool that is not from AWS | `custom_sources` |
| A tool such as Splunk that reads new files | A subscriber with `notification = {}` |
| A team that asks questions with SQL | A subscriber with `access = "query"` |

#### Sources

| Name | Logs | Good to know |
| --- | --- | --- |
| `CLOUD_TRAIL_MGMT` | Who changed what in AWS | Needs the trail of step 3 |
| `EKS_AUDIT` | Calls to Kubernetes clusters | |
| `LAMBDA_EXECUTION` | Calls of Lambda functions | |
| `ROUTE53` | DNS queries from VPCs | |
| `S3_DATA` | Reads and writes of files in S3 | **Many logs, high cost.** Limit `accounts` |
| `SH_FINDINGS` | Findings of Security Hub CSPM | |
| `VPC_FLOW` | Network connections | Can be many |
| `WAF` | Web requests that WAF checked | **Many logs, high cost.** Limit `accounts` |

- You do not have to turn on these logs in the services, only the trail. Your own logging there does not change.
- **Without `accounts`, a source collects from every account of the organization.**
- A change of a source replaces it. Collected files stay, and new ones come after a short gap.
- The provider can hold each source only once, so all its accounts and Regions are in one entry.

#### Custom sources

The tool, or your own code, converts its logs to OCSF and writes Parquet files itself. AWS gives it a role and a folder: the output
`custom_sources`.

1. The writer takes on `role_arn` with its `external_id`.
2. It writes to `<location>/region=<region>/accountId=<account>/eventDay=<YYYYMMDD>/`.
3. A Glue crawler adds the files to the table. Start it by hand when the logs get new fields.

Use one source for each kind of event. After you remove a source, delete its crawler by hand before you use the name again.

#### Subscribers

| | `access = "data"` | `access = "query"` |
| --- | --- | --- |
| Reads | Files in the bucket | Tables with Athena, through Lake Formation |
| For | Splunk and other tools | People and reports |
| Gets | A role, and with `notification` a message for each new file | A share in RAM, which it must accept **within 12 hours** |
| You give it | `role_arn` and `endpoint` of the output `subscribers` | `resource_share_name` of the output `subscribers` |

- `principal` is its account. `external_id` is an ID that the subscriber chooses. It is not a password, but do not share it.
- **A subscriber reads only one Region**: the main one, or `region`. To let it read all, copy the Regions to the main one.
- At most 10 sources for each.
- For `query`, the account needs version 2 or 3 of the cross-account settings of Lake Formation, and the subscriber makes a resource link
  to the shared database. The role that runs Terraform must be a data lake administrator.
- `notification = {}` makes an SQS queue. With `endpoint`, EventBridge calls your HTTPS address.
- **An API key for the HTTPS address is not possible here**, because the provider would save it in the state. Use the queue, or set
  the key in the console.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call, in the administrator account. It collects from all accounts of the organization |
| Use it from another account | `subscribers` to read, `custom_sources` to write |
| Create it in another Region | `other_regions`, in the same call. No other provider is needed |
| Copy it to other Regions | `copy_to_main_region`. All copies go to the main Region |

**Do not change the Region of the provider later:** the main data lake would be made again there.

#### Key policy

Each Region needs a key of its own there. AWS takes no multi-Region key (`mrk-`), and the plan refuses one.

| Who | Needs on the key |
| --- | --- |
| The role that runs Terraform | `kms:CreateGrant`, `kms:DescribeKey`, `kms:GenerateDataKey` |
| `role/AmazonSecurityLake*` and `role/service-role/AmazonSecurityLake*` | `kms:Decrypt`, `kms:GenerateDataKey` |
| `AWSServiceRoleForLakeFormationDataAccess` | `kms:Decrypt`, for `query` |

The [complete example](#complete-production-example) allows the last two rows with one statement, by the name of the role, because these
roles do not exist yet when you create the key.

#### Role names

`security/iam/role` normally gives a role the name of your app. Here AWS looks for fixed names, and its policy
`AmazonSecurityLakeAdministrator` allows only these:

| Role | Name, always below `/service-role/` |
| --- | --- |
| `metastore` | `AmazonSecurityLakeMetaStoreManagerV2` |
| `replication` | `AmazonSecurityLakeS3ReplicationRole` |
| `crawler` | `AmazonSecurityLakeCustomDataGlueCrawler-<name>` |
| `notification` | `AmazonSecurityLakeSubscriberEventBridge` |

If somebody used the console before, some exist already. Then pass them: `roles = { metastore = { role = { arn = "..." } } }`.

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_securitylake_data_lake` | `configuration.region` | The provider, and the keys of `other_regions` |
| | `encryption_configuration` | `encryption`, `kms_key_arn`, `other_regions[*].kms_key_arn` |
| | `lifecycle_configuration` | `retention`, `other_regions[*].retention` |
| | `replication_configuration` | `other_regions[*].copy_to_main_region`, `roles.replication` |
| | `meta_store_manager_role_arn` | `roles.metastore` |
| `aws_securitylake_aws_log_source` | `source_name`, `accounts`, `regions`, `source_version` | The key and the fields of `sources` |
| `aws_securitylake_custom_log_source` | `source_name`, `source_version`, `event_classes`, `provider_identity` | The key and the fields of `custom_sources` |
| | `crawler_configuration` | `roles.crawler` |
| `aws_securitylake_subscriber` | `subscriber_name`, `subscriber_description`, `access_type`, `source`, `subscriber_identity` | The key and the fields of `subscribers` |
| `aws_securitylake_subscriber_notification` | `sqs_notification_configuration`, `https_notification_configuration` | `subscribers[*].notification` |
| | `authorization_api_key_name`, `authorization_api_key_value` | Not used: the key would be in the state |
| All | `region` | `subscribers[*].region`, `custom_sources[*].regions`, else the provider |
| | `tags` | `tags` plus the governance tags, where AWS takes tags |
| | `timeouts` | Not used: the defaults are 60 to 180 minutes |

#### Not covered

| Left out | Reason |
| --- | --- |
| Copies to another Region than the main one | One place for all logs is the normal case, and it keeps the module simple |
| Changes in Lake Formation, such as administrators | They belong to the account: `lake_formation.admins` of `account-settings/data-catalog` |
| Finding threats in the logs | `security/guardduty` and `security/security-hub` |

#### What this module cannot set

The Terraform provider has no resource for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| The administrator account | `aws securitylake register-data-lake-delegated-administrator` in the management account | Needed once. **Removing it deletes the data lake** |
| Collect from accounts that join later | `aws securitylake create-data-lake-organization-configuration --auto-enable-new-account '[{"region":"us-east-1","sources":[{"sourceName":"VPC_FLOW"}]}]'` | Do it for each Region and source, or new accounts are missing |
| A message when something fails | `aws securitylake create-data-lake-exception-subscription`, for example by email | Turn it on: AWS sends no event that a module could use |
| Encryption of the SQS queues with your key | Console or AWS CLI, on the queues `AmazonSecurityLake*` | AWS recommends it. The queues hold only the names of files |

#### What Terraform does not show

- If logs really arrive. Look at the page "Issues" in the console, or run `aws securitylake list-data-lake-exceptions`.
- Accounts that joined after the source was made.
- The resources that AWS creates itself. Do not change the lifecycle rules of the buckets by hand: AWS warns that this can break the tables.

### Security & Compliance Guardrails

- **Nobody else reads the logs by default.** Each subscriber names one account and needs an external ID.
- **Your key by default**, checked before anything is created: enabled, yours, symmetric, for one Region, and in the right one.
- **Each role has only what it needs.** A crawler reads only the folder of its source, and the copy role only the Regions that copy.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none. **After a destroy the buckets with all logs stay**, but nothing new is collected |
| Backup and recovery | No own backup. `copy_to_main_region` gives a second copy of the logs of the other Regions |
| KMS encryption | Your key by default, `aws_key` as a choice. No `off`: AWS always encrypts |
| Encryption in transit | Always HTTPS |
| Logs | This module collects logs. It has no log group. CloudTrail records its own calls |
| Alarms and alerts | Alarms for the size of a source, off by default. No alerts: see [What this module cannot set](#what-this-module-cannot-set) |
| IAM | Four kinds of roles, each only when in use, with your policies and boundary, or your own role |
| Public access | Never. AWS creates the buckets private |
| High availability | More than one zone, managed by AWS |
| Secrets | None. An API key for HTTPS messages is refused, because it would be in the state |
| Cost | You pay for each GB that is collected and converted, and for S3, Glue, Lambda and queries. Logs are deleted after 365 days. See [prices](https://aws.amazon.com/security-lake/pricing/) |

#### Alarms

Off by default. The key is `<source in lowercase>_size`, such as `vpc_flow_size`, and the alarm exists only with a threshold in GiB. It
watches the main Region. AWS does not show how it writes the names of the sources in this metric, so the first alarm needs a look.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider.

## Usage Examples

### Minimal Working Example

```hcl
module "security_lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-lake?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "logs"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"

  sources = {
    ROUTE53     = {}
    SH_FINDINGS = {}
  }
}
```

### Complete Production Example

The administrator account `111122223333` collects from the organization in three Regions:

1. Ireland copies its logs to `us-east-1`. Sydney keeps its own.
2. High-volume logs come only from the shop account. Okta writes its own files.
3. `siem` gets a queue, `archive` an HTTPS call, and `analysts` ask Sydney with Athena.

The policy `platform-boundary` and the role `AmazonSecurityLakeSubscriberEventBridge` must exist. All IDs are placeholders.

These cannot be combined: `kms_key_arn` with `encryption = "aws_key"`, `notification` with `access = "query"`, and an own `role` with
more policies.

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = local.region
}

provider "aws" {
  alias  = "ireland"
  region = "eu-west-1"
}

provider "aws" {
  alias  = "sydney"
  region = "ap-southeast-2"
}

locals {
  account_id      = "111122223333"
  shop_account    = "444455556666"
  siem_account    = "777788889999"
  region          = "us-east-1"
  alarm_topic_arn = "arn:aws:sns:${local.region}:${local.account_id}:platform-prod-security-lake-alarms"

  key_policy_statements = {
    security-lake-roles = {
      principals = { AWS = ["*"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringEquals", variable = "kms:CallerAccount", values = [local.account_id] },
        {
          test     = "ArnLike"
          variable = "aws:PrincipalArn"
          values = [
            "arn:aws:iam::${local.account_id}:role/AmazonSecurityLake*",
            "arn:aws:iam::${local.account_id}:role/service-role/AmazonSecurityLake*",
            "arn:aws:iam::${local.account_id}:role/aws-service-role/lakeformation.amazonaws.com/AWSServiceRoleForLakeFormationDataAccess",
          ]
        },
      ]
    }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application           = "platform"
  environment           = "prod"
  name                  = "security-lake"
  key_policy_statements = local.key_policy_statements
}

module "kms_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.ireland }

  application           = "platform"
  environment           = "prod"
  name                  = "security-lake"
  key_policy_statements = local.key_policy_statements
}

module "kms_sydney" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.sydney }

  application           = "platform"
  environment           = "prod"
  name                  = "security-lake"
  key_policy_statements = local.key_policy_statements
}

module "kms_alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "security-lake-alarms"

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.alarm_topic_arn }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "security-lake-alarms"
  kms_key_arn = module.kms_alarms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }
}

module "security_lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-lake?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "logs"
  tags        = { Team = "security" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  retention = {
    delete_after_days = 365
    move_after_days   = { STANDARD_IA = 30, GLACIER_IR = 90 }
  }

  other_regions = {
    eu-west-1 = {
      kms_key_arn         = module.kms_ireland.arn
      copy_to_main_region = true
      retention           = { delete_after_days = 30 }
    }

    ap-southeast-2 = {
      kms_key_arn = module.kms_sydney.arn
    }
  }

  sources = {
    CLOUD_TRAIL_MGMT = {}
    EKS_AUDIT        = {}
    ROUTE53          = {}
    SH_FINDINGS      = {}
    LAMBDA_EXECUTION = { accounts = [local.shop_account] }
    S3_DATA          = { accounts = [local.shop_account], regions = [local.region] }
    VPC_FLOW         = { regions = [local.region, "eu-west-1"], version = "2.0" }
    WAF              = { regions = [local.region] }
  }

  custom_sources = {
    OKTA = {
      principal     = local.shop_account
      external_id   = "okta-7f3c"
      event_classes = ["AUTHENTICATION"]
      regions       = [local.region, "eu-west-1"]
      version       = "1.0"
    }
  }

  subscribers = {
    siem = {
      principal      = local.siem_account
      external_id    = "siem-91ab"
      description    = "The SIEM reads new files from a queue."
      access         = "data"
      sources        = ["CLOUD_TRAIL_MGMT", "SH_FINDINGS", "VPC_FLOW"]
      custom_sources = ["OKTA"]
      notification   = {}
    }

    archive = {
      principal    = local.siem_account
      external_id  = "archive-20cd"
      sources      = ["WAF"]
      notification = { endpoint = "https://siem.example.com/new-files", method = "PUT" }
    }

    analysts = {
      principal   = local.shop_account
      external_id = "analysts-5e6f"
      access      = "query"
      region      = "ap-southeast-2"
      sources     = ["ROUTE53", "SH_FINDINGS"]
    }
  }

  roles = {
    metastore    = { managed_policy_arns = [], permissions_boundary_arn = null }
    replication  = { permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/platform-boundary" }
    crawler      = { permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/platform-boundary" }
    notification = { role = { arn = "arn:aws:iam::${local.account_id}:role/service-role/AmazonSecurityLakeSubscriberEventBridge" } }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    thresholds    = { vpc_flow_size = 500, s3_data_size = 200 }
    disabled      = ["s3_data_size"]
  }
}

output "subscribers" {
  description = "Give each subscriber its entry."
  value       = module.security_lake.subscribers
}

output "custom_sources" {
  description = "Role and folder for the tool that writes the files."
  value       = module.security_lake.custom_sources
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-` | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 50 characters | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`, for all Regions | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your key in the main Region, not a multi-Region key. Needed with `customer_key`, not allowed with `aws_key` | `string` | `null` | No |
| `retention` | `{ delete_after_days = 365, move_after_days = {} }`. `0` keeps logs forever. `move_after_days` is storage class to days | `object({...})` | `{}` | No |
| `other_regions` | Region to `{ kms_key_arn, copy_to_main_region = false, retention = null }` | `map(object({...}))` | `{}` | No |
| `sources` | Source to `{ accounts = null, regions = null, version = "2.0" }`. `null` means all, see [Sources](#sources) | `map(object({...}))` | `{}` | No |
| `custom_sources` | Name to `{ principal, external_id, event_classes = null, regions = null, version = "1.0" }`, see [Custom sources](#custom-sources) | `map(object({...}))` | `{}` | No |
| `subscribers` | Label to `{ principal, external_id, access = "data", sources, custom_sources, region = null, description, notification = { endpoint = null, method = "POST" } }`, see [Subscribers](#subscribers) | `map(object({...}))` | `{}` | No |
| `roles` | `metastore`, `replication`, `crawler` and `notification`, each `{ role = { arn }, managed_policy_arns = [], permissions_boundary_arn = null }` | `object({...})` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |

## Outputs Specification

AWS has no ID for a data lake besides its ARN, so there is no `id`.

| Name | Description | Sensitive |
| --- | --- | --- |
| `arn` | ARN of the data lake in the main Region | No |
| `bucket_arns` | Region to the ARN of the bucket. For `inline_policies` of `security/iam/role` | No |
| `metastore_role_arn` | For `lake_formation.admins` of `account-settings/data-catalog`. AWS asks for it with `copy_to_main_region` | No |
| `custom_sources` | `<name>-<region>` to `{ role_arn, location }`, for the tool that writes | No |
| `subscribers` | Label to `{ role_arn, resource_share_arn, resource_share_name, endpoint }`, for the reader | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `terraform destroy`, or a Region removed from `other_regions` | Collecting stops. **The bucket and its logs stay, and you keep paying for them** |
| Create it again after a destroy | AWS makes a **new, empty bucket**. First delete the old Glue database `amazon_security_lake_glue_db_<region>`, or queries fail |
| Another Region in the provider | The main data lake is made again there |
| `retention`, `kms_key_arn`, `copy_to_main_region` | In place |
| Any field of `sources` or `custom_sources` | The source is made again. Files stay, with a short gap |
| `access` of a subscriber | The subscriber is made again, with a new role or share |
| Other fields of a subscriber | In place. For `query`, AWS can make a new share that the subscriber must accept again |

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `must be the delegated administrator account` | Wrong account, or step 2 is missing | [Before the first apply](#before-the-first-apply) |
| No logs of `CLOUD_TRAIL_MGMT` | No trail of the organization for all Regions | Step 3 |
| `EntityAlreadyExists` for a role | The console made it before | Pass it in `roles`, see [Role names](#role-names) |
| `failed to add caller's principal ARN to Lake Formation` | A deleted role is still an administrator in Lake Formation | Remove it there, then apply again |
| `Table not found` for a subscriber | The source was not collected in that Region yet | Apply again |
| `AccessDenied` for a custom source | The role that runs Terraform may not create tables in Lake Formation | Give it "Create table" on the Security Lake database |
| A `query` subscriber sees nothing | The share was not accepted within 12 hours | Remove the subscriber, apply, and add it again |

#### Quotas

50 custom sources for each account and 10 sources for each subscriber. Security Lake is not in every Region: see
[the list](https://docs.aws.amazon.com/general/latest/gr/securitylake.html).

#### Sandbox test

`tests/sandbox` creates a data lake in two Regions with a copy, two sources, a custom source, and two subscribers. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1` and `us-west-2`, and can take two hours.
- **Only in an account that has no Security Lake and is no member of an organization with one.** The test would change it.
- **It leaves things behind:** the buckets `aws-security-data-lake-*`, the Glue databases `amazon_security_lake_glue_db*`, and the
  administrators in Lake Formation. Delete them by hand. The KMS keys are deleted after 7 days, and the logs then cannot be read any more.
- It does not test other accounts, `query`, or if logs arrive.

## AWS References

- Security Lake: https://docs.aws.amazon.com/security-lake/latest/userguide/what-is-security-lake.html
- Many accounts: https://docs.aws.amazon.com/security-lake/latest/userguide/multi-account-management.html
- Copies between Regions: https://docs.aws.amazon.com/security-lake/latest/userguide/add-rollup-region.html
- Sources: https://docs.aws.amazon.com/security-lake/latest/userguide/internal-sources.html
- Custom sources: https://docs.aws.amazon.com/security-lake/latest/userguide/custom-sources.html
- Subscribers: https://docs.aws.amazon.com/security-lake/latest/userguide/subscriber-management.html
- KMS: https://docs.aws.amazon.com/security-lake/latest/userguide/data-protection.html
- Turn it off: https://docs.aws.amazon.com/security-lake/latest/userguide/disable-security-lake.html
