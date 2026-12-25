# AWS S3 Account Settings Module

Settings of Amazon S3 that exist once per AWS account: Block Public Access for the whole account and Storage Lens
dashboards. It can also create the Glue catalog that shows S3 Tables to Athena, Redshift and EMR, which exists once per
account **and Region**.

With only the required inputs, it turns on all four Block Public Access settings of the account. Nothing else is created.

**Read this before the first apply:** the block also closes buckets that are public on purpose. The first apply
overwrites what the account has now, and destroy removes the block instead of bringing old values back.

### Architecture & Managed Resources

```mermaid
flowchart LR
  bpa[block_public_access] --> block[aws_s3_account_public_access_block.this]
  lens[storage_lens] --> dash[aws_s3control_storage_lens_configuration.this]
  kms[security/kms] -->|kms_key_arn| dash
  dash -->|daily export| bucket[your bucket, or the S3 Tables bucket aws-s3]
  cat[s3_tables_catalog] --> glue[aws_glue_catalog.s3_tables]
  cat --> role[module.lake_formation_role] -->|role_arn| reg[aws_lakeformation_resource.s3_tables]
  reg --> glue
  alerts[alerts] --> rule[aws_cloudwatch_event_rule.alert] -->|sns_topic_arn| sns[integration/sns]
  dash -->|storage_lens_arns| out1[bucket and key policies]
  glue -->|s3_tables_catalog_arn| out2[IAM policies for queries]
  reg -->|lake_formation_role_arn| out3[key policy of table buckets]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_s3_account_public_access_block.this[0]` | By default | `block_public_access` |
| `aws_s3control_storage_lens_configuration.this["<label>"]` | One for each entry | `storage_lens` |
| `aws_s3control_access_grants_instance.this[0]` | When asked | `access_grants.create` |
| `aws_s3control_access_grants_instance_resource_policy.this[0]` | With other accounts | `access_grants.account_ids` |
| `aws_glue_catalog.s3_tables[0]` | When asked | `s3_tables_catalog.create` |
| `aws_lakeformation_resource.s3_tables[0]` | When asked | `s3_tables_catalog.lake_formation.create` |
| `module.lake_formation_role[0]` (`security/iam/role`) | With Lake Formation, without `role` | `s3_tables_catalog.lake_formation` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `aws_cloudwatch_event_rule.alert["<label>"]`, `aws_cloudwatch_event_target.alert["<label>"]` | One for each entry | `alerts` |

#### For the account or for one Region

Get this right before you call the module a second time.

| Input | Applies to | In how many calls |
| --- | --- | --- |
| `block_public_access` | The whole account, **all Regions** | **Exactly one call of the account** |
| `storage_lens` | The data of all Regions of the account or the organization. The dashboard is stored in the Region of the provider | One call for each dashboard |
| `s3_tables_catalog` | One Region | One call for each Region |
| `access_grants` | One Region | One call for each Region |
| `alerts` | The rule of one Region | One call for each Region that you watch |

**Two Regions:** the first call keeps the default. Every other call of the same account sets
`block_public_access = null`:

```hcl
module "s3_account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/s3?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "s3"

  s3_tables_catalog = { create = true }
}

module "s3_account_settings_europe" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/s3?ref=<version>"
  providers = { aws = aws.europe }

  application = "platform"
  environment = "prod"
  name        = "s3"

  block_public_access = null
  s3_tables_catalog   = { create = true }
}
```

If you forget `null`, two resources manage one setting: they change it back and forth, and **destroying the second call
removes the block of the whole account**.

#### Block Public Access

| `block_public_access` | Result |
| --- | --- |
| Left out, or `{}` | All four settings on |
| `{ restrict_public_buckets = false }` | That one off, the other three on |
| All four `false` | The block exists with everything off |
| `null` | The module does not manage it. The account keeps what it has |

| Setting | What it does |
| --- | --- |
| `block_public_acls` | Refuses new public ACLs, on buckets and objects |
| `ignore_public_acls` | Makes public ACLs that exist have no effect |
| `block_public_policy` | Refuses a new public bucket or access point policy |
| `restrict_public_buckets` | A bucket with a public policy is reachable only by AWS services and by its own account |

In plain words:

- **Buckets that are public on purpose stop being public**, such as a website bucket or `public_read` of `storage/s3/standard`.
  A new public policy is refused, so that apply fails. A public policy that exists stays stored and has no effect.
- **No bucket can be an exception.** S3 takes the strictest of organization, account, bucket and access point.
- `restrict_public_buckets` also cuts off **other accounts** that a bucket with one public statement allows by name.
- **CloudFront with origin access control keeps working.** A policy for the CloudFront service with a fixed
  `aws:SourceArn` is not public. This is the way to serve public files while the block is on.
- To keep public buckets: serve them through CloudFront, or keep them in their own account, or turn off only
  `block_public_policy` and `restrict_public_buckets`. Then every bucket of the account can be made public, unless its
  own block stops it.
- Before the first apply, find public buckets with IAM Access Analyzer for S3.
- **Destroy, or `null` after it was set, removes the block.** Old public policies and ACLs take effect again.
- To hand the setting to another tool without removing it, set `null` and run
  `terraform state rm 'module.s3_account_settings.aws_s3_account_public_access_block.this[0]'` before the next apply.

**The organization can force it.** An S3 policy (`S3_POLICY`) sets all four on or all four off for the accounts below
it, and the account cannot change that. Set `block_public_access = null` there, and run `terraform state rm` as above if
Terraform managed it before. The `organization` module creates the policy:

```hcl
  policies = {
    s3-block-public-access = {
      type = "S3_POLICY"
      root = true
      json = jsonencode({
        s3_attributes = {
          public_access_block_configuration = { "@@assign" = "all" }
        }
      })
    }
  }
```

`"all"` cannot be limited to single settings. `"none"` turns all four off and also overrides the account. When the
policy is detached, the old values of the account come back.

#### Storage Lens

Each entry of `storage_lens` is one dashboard. Its name is `<application>-<environment>-<name>-<label>`.

| You need | Use |
| --- | --- |
| Summary numbers of all buckets of the account, free | `{}` |
| Request, status code and cost details, 15 months of history | `tier = "advanced"` and `advanced_metrics`. **Costs money** |
| Numbers for large folders | Also `prefix_metrics = {}`. **Costs money** |
| All accounts of the organization | `organization = { arn }` |
| Only some buckets or Regions, or all but some | `include` or `exclude`, not both |
| A daily file in your bucket | `export.bucket` |
| SQL over the numbers | `export.table = true`: AWS writes to its own table bucket `aws-s3` |
| Graphs and alarms in CloudWatch | `export.cloudwatch = true`, advanced only |

- **AWS has no filter for single accounts.** A dashboard covers this account, or with `organization` the whole
  organization. For some accounts only, call the module in each of them.
- A dashboard of the organization can be limited only by Region.
- It must be created in the management account or a delegated administrator of Storage Lens, with trusted access for
  `storage-lens.s3.amazonaws.com`: `trusted_services` or `delegated_administrators` of the `organization` module.
- `tier` only guards your choice: AWS has no tier switch, the chosen metrics are what it bills.
- **The default dashboard** `default-account-dashboard` exists in every account without this module, and the module
  does not manage it. AWS does not allow to delete it or to change its scope. Its metrics, export and on or off can be
  changed in the console or with the AWS CLI.
- The dashboard is stored in the Region of the provider. It must be one of: `us-east-1`, `us-east-2`, `us-west-1`,
  `us-west-2`, `ap-south-1`, `ap-northeast-1`, `ap-northeast-2`, `ap-southeast-1`, `ap-southeast-2`, `ca-central-1`,
  `eu-central-1`, `eu-west-1`, `eu-west-2`, `eu-west-3`, `eu-north-1`, `sa-east-1`, `cn-north-1`, `cn-northwest-1`. It
  cannot move later.
- AWS allows 50 dashboards for each home Region. First data can take 48 hours.
- CloudWatch metrics are in the namespace `AWS/S3/Storage-Lens`, once a day. For an alarm, use
  `observability/cloudwatch/alarm` with a period of 86400 seconds.

#### Export bucket and key

The module does not create the export bucket and does not change its policy. The bucket must be in the Region of the
dashboard. Its policy needs this statement. AWS shows this shape for Storage Lens for Tables, and the principal and ARN
form of this dashboard on its key policy page; an export with it is not tested.

```hcl
# in the call of storage/s3/standard for the export bucket
policy_statements = {
  StorageLens = {
    actions           = ["s3:PutObject"]
    resource_suffixes = ["/lens/*"]
    principals        = [{ type = "Service", identifiers = ["storage-lens.s3.amazonaws.com"] }]
    conditions = [
      { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
      { test = "StringEquals", variable = "aws:SourceArn", values = ["arn:aws:s3:us-east-1:111122223333:storage-lens/platform-prod-s3-costs"] },
      { test = "StringEquals", variable = "s3:x-amz-acl", values = ["bucket-owner-full-control"] },
    ]
  }
}
```

Build the dashboard ARN from its name, as in the example, so that the policy can exist before the dashboard. Give the
export bucket a lifecycle rule: a new file arrives every day.

With `encryption = "customer_key"`, the key of `kms_key_arn` needs these statements:

| Export | Principal | Actions | Condition |
| --- | --- | --- | --- |
| `bucket` | `storage-lens.s3.amazonaws.com` | `kms:GenerateDataKey` | `aws:SourceAccount`, `aws:SourceArn` of the dashboard |
| `table` | `systemtables.s3.amazonaws.com` | `kms:DescribeKey`, `kms:GenerateDataKey`, `kms:Decrypt` | `aws:SourceAccount` |
| `table` | `maintenance.s3tables.amazonaws.com` | `kms:GenerateDataKey`, `kms:Decrypt` | `StringLike` of `kms:EncryptionContext:aws:s3:arn` with `arn:<partition>:s3tables:<region>:<account>:bucket/aws-s3/*` |

For `table = true`, the Terraform role also needs `s3tables:CreateTableBucket` and `s3tables:PutTableBucketPolicy`, and
with a key `kms:DescribeKey`. AWS creates a service-linked role that writes the tables. The table records do not expire
unless you set record expiration.

#### S3 Tables catalog

`s3_tables_catalog = { create = true }` creates the federated catalog `s3tablescatalog` in the Glue Data Catalog. All
table buckets of the account and Region, also old ones, then appear in Athena, Redshift and EMR: the catalog is
`s3tablescatalog/<bucket>`, the database is the namespace. Names with capital letters do not appear.

| Mode | Input | Who controls access |
| --- | --- | --- |
| IAM (default) | `{ create = true }` | IAM policies only |
| Lake Formation | `{ create = true, lake_formation = { create = true } }` | IAM and Lake Formation grants |

- **IAM mode:** people and roles that query need `glue:GetCatalog`, `glue:GetDatabase`, `glue:GetDatabases`,
  `glue:GetTable` and `glue:GetTables` on the catalog (`s3_tables_catalog_arn` and the objects below it), the
  `s3tables` read actions, and the key of the table bucket.
- **IAM mode exists only in some Regions**: `af-south-1`, `ap-east-1`, `ap-east-2`, `ap-northeast-1` to `-3`,
  `ap-south-1`, `ap-south-2`, `ap-southeast-1` to `-7`, `ca-central-1`, `ca-west-1`, `eu-central-1`, `eu-central-2`,
  `eu-north-1`, `eu-south-1`, `eu-south-2`, `eu-west-1` to `-3`, `il-central-1`, `mx-central-1`, `sa-east-1`,
  `us-east-1`, `us-east-2`, `us-west-1`, `us-west-2`. Elsewhere the plan asks for Lake Formation.
- **Lake Formation mode** registers `bucket/*` with Lake Formation, with privileged access for the Terraform role, as
  AWS does. The Terraform role needs `lakeformation:RegisterResource`,
  `lakeformation:RegisterResourceWithPrivilegedAccess` and `lakeformation:CreateCatalog`, or is a data lake
  administrator. Grants are not part of this module: use `table_bucket_arn` in `grants` of
  `analytics/lake-formation`.
- **The role:** it trusts `lakeformation.amazonaws.com` for this account and holds the S3 Tables actions that AWS
  lists, also the ones that create and delete. Lake Formation grants limit what a user gets. Name the keys of your table
  buckets in `kms_key_arns`, add policies with `managed_policy_arns`, cap it with `permissions_boundary_arn`, or bring
  `role = { arn }`. These cannot be combined with `role`.
- **The trust policy** also has `sts:SetSourceIdentity` and `sts:SetContext`, as AWS lists them, so users of IAM Identity Center work too.
- A key policy that does not leave access to IAM must name `lake_formation_role_arn`.
- **The catalog exists already** if somebody enabled the integration in the S3 console. Import it, or the apply fails:
  `terraform import 'module.s3_account_settings.aws_glue_catalog.s3_tables[0]' s3tablescatalog`.
- The Terraform role also needs `glue:CreateCatalog` and `glue:PassConnection`.

#### S3 Access Grants

`access_grants = { create = true }` makes the instance of S3 Access Grants, which exists **once per account and Region**. It gives nobody access: the grants are `access_grants` of [`storage/s3/standard`](../../storage/s3/standard/README.md#access-grants), next to their bucket. The instance has no fixed price; AWS charges [each request for access](https://aws.amazon.com/s3/pricing/).

- Pass `access_grants_instance_arn` to each bucket, and `access_grants_user_policy_json` to each role that asks for access.
- `identity_center_arn` is needed only when your IAM Identity Center uses the [legacy experience](https://docs.aws.amazon.com/singlesignon/latest/userguide/simplified-tip-overview.html). New ones start with it until you turn on the simplified one.
- `account_ids` lets other accounts ask. For a whole organization share the ARN with `security/ram` instead, and leave `account_ids` empty.
- An instance that exists already stops the apply. Import it: `terraform import 'module.<name>.aws_s3control_access_grants_instance.this[0]' <account ID>`.
- AWS deletes the instance only when no bucket has a location in it. Remove `access_grants` from the buckets first.

#### Alerts

A rule on the default event bus sends a message when the Block Public Access of the account is changed or removed.
AWS records `PutAccountPublicAccessBlock` and `DeleteAccountPublicAccessBlock` in CloudTrail.

- A trail must exist, or EventBridge gets no CloudTrail events.
- A rule sees only calls that are recorded in its own Region. Add alerts in each Region you use. That the event is
  recorded in the Region that received the call is not confirmed.
- Changes by this module are reported too.
- A topic with your key needs `events.amazonaws.com` in the key policy, with only the condition
  `kms:EncryptionContext:aws:sns:topicArn`, and `SNS:Publish` in the topic policy.
- There are no alerts for the dashboards and the catalog.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Does not apply to the block and the catalog settings. A dashboard with `organization` reads all accounts; an `S3_POLICY` forces the block on many |
| Create it in another Region | One more call with `providers = { aws = aws.<alias> }` and `block_public_access = null`. See [For the account or for one Region](#for-the-account-or-for-one-region) |
| Copy it to other Regions | Not supported by AWS: the block is already for all Regions, the catalog is made in each Region |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Storage Lens groups inside a dashboard | Console or AWS CLI | None |
| Publishing to AWS Billing and Cost Management | Console or AWS CLI | None |
| Intelligent-Tiering access tier metrics | AWS CLI (`IntAccessTiers`) | None |

**Not covered:** the expanded prefixes report of Storage Lens, and permissions of Lake Formation.

#### What Terraform does not show

- Buckets that are public although the block is off, and the settings that the organization forces.
- The default dashboard of AWS.

### Security & Compliance Guardrails

- **All four public access settings are on by default.**
- Exports are encrypted with your key by default, and the key is checked: enabled, yours, symmetric, in the same
  account and Region.
- The Lake Formation role works only for this account. Its one `*` resource is `s3tables:ListTableBuckets`, which has
  no resource type.
- External engines get no full table access unless you set `external_engine_access`.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for these settings. Destroy removes the block, the dashboards with their history, and the catalog |
| Backup | Nothing to back up: the code is the copy. Table data stays in the table buckets |
| KMS encryption | Storage Lens exports: your key (default) or `aws_key` (SSE-S3). The other settings store no data |
| Encryption in transit | All calls to AWS use HTTPS |
| Logs | The module creates no log group. CloudTrail records every change |
| Alarms and alerts | No alarms: the module runs nothing. `alerts` for changes of the public access block, off by default |
| IAM | One role, only with Lake Formation, with your policies and boundary |
| Public access | Blocked for the whole account by default |
| High availability | Managed by AWS |
| Secrets | None |
| Cost | The block and free dashboards are free. Advanced metrics, export storage, table storage, Glue requests and a KMS key cost money, all off by default |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet.
On 2026-12-24 none of the resources or arguments was marked deprecated in the provider docs, and the features were not
on the AWS maintenance list.

## Usage Examples

### Minimal Working Example

This turns on all four Block Public Access settings for the whole account. Check for public buckets first.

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
  region = "us-east-1"
}

module "s3_account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/s3?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "s3"
}
```

### Complete Production Example

Every input, with the key for the exports, the topic for the alerts, and a second Region. The account ID, the
organization, the bucket, the key and the policies are placeholders.

- The export bucket must exist and have [its policy](#export-bucket-and-key).
- The `organization` dashboard works only in the management account or a delegated administrator. Leave it out
  elsewhere.
- `role` of Lake Formation is not shown: it cannot be combined with `kms_key_arns`, `managed_policy_arns` and
  `permissions_boundary_arn`.
- Also not together: `include` with `exclude`, `organization` with `bucket_arns`, `kms_key_arn` with
  `encryption = "aws_key"`, advanced inputs with `tier = "free"`.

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
  region = "us-east-1"
}

provider "aws" {
  alias  = "europe"
  region = "eu-west-1"
}

locals {
  account_id        = "111122223333"
  organization_arn  = "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5"
  export_bucket_arn = "arn:aws:s3:::example-storage-lens-reports"
  costs_dashboard   = "arn:aws:s3:us-east-1:111122223333:storage-lens/platform-prod-s3-costs"
  topic_arn         = "arn:aws:sns:us-east-1:111122223333:platform-prod-s3-alerts"
  europe_table_key  = "arn:aws:kms:eu-west-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
  extra_policy_arn  = "arn:aws:iam::111122223333:policy/lake-formation-extra"
  role_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
}

module "exports_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "storage-lens"
  description = "Storage Lens exports."

  service_principals = {
    storage_lens = {
      service         = "storage-lens.s3.amazonaws.com"
      actions         = ["kms:GenerateDataKey"]
      source_accounts = [local.account_id]
      source_arns     = [local.costs_dashboard]
    }

    table_export = {
      service         = "systemtables.s3.amazonaws.com"
      actions         = ["kms:DescribeKey", "kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
  }

  key_policy_statements = {
    table_maintenance = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [{
        test     = "StringLike"
        variable = "kms:EncryptionContext:aws:s3:arn"
        values   = ["arn:aws:s3tables:us-east-1:111122223333:bucket/aws-s3/*"]
      }]
    }
  }
}

module "alerts_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "s3-alerts"
  description = "Alerts about S3 account settings."

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "alerts_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "s3-alerts"
  kms_key_arn = module.alerts_key.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "s3_account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/s3?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "s3"
  tags        = { Team = "platform" }

  block_public_access = {
    block_public_acls       = true
    block_public_policy     = true
    ignore_public_acls      = true
    restrict_public_buckets = true
  }

  storage_lens = {
    all = {
      enabled = true
      tier    = "free"
    }

    costs = {
      tier             = "advanced"
      advanced_metrics = ["activity", "cost_optimization", "data_protection", "performance", "status_code"]
      prefix_metrics = {
        min_storage_bytes_percentage = 1
        max_depth                    = 5
        delimiter                    = "/"
      }
      include = { regions = ["us-east-1", "eu-west-1"] }
      export = {
        bucket = {
          arn        = local.export_bucket_arn
          account_id = local.account_id
          prefix     = "lens"
          format     = "Parquet"
        }
        table      = true
        cloudwatch = true
      }
    }

    organization = {
      organization = { arn = local.organization_arn }
      exclude      = { regions = ["ap-south-1"] }
    }
  }

  encryption  = "customer_key"
  kms_key_arn = module.exports_key.arn

  s3_tables_catalog = {
    create                 = true
    external_engine_access = false
  }

  access_grants = {
    create              = true
    identity_center_arn = "arn:aws:sso:::instance/ssoins-1234567890abcdef"
    account_ids         = ["444455556666"]
  }

  alerts = {
    public-access = {
      sns_topic_arn = module.alerts_topic.arn
      events        = ["changed", "removed"]
      enabled       = true
    }
  }
}

module "s3_account_settings_europe" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/s3?ref=<version>"
  providers = { aws = aws.europe }

  application = "platform"
  environment = "prod"
  name        = "s3"

  block_public_access = null

  s3_tables_catalog = {
    create                 = true
    external_engine_access = true

    lake_formation = {
      create                   = true
      kms_key_arns             = { analytics = local.europe_table_key }
      managed_policy_arns      = [local.extra_policy_arn]
      permissions_boundary_arn = local.role_boundary_arn
    }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the names of dashboards, role and alerts. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the names. | `string` | `**Required**` | Yes |
| `tags` | More tags for dashboards, catalog, role and alerts. | `map(string)` | `{}` | No |
| `block_public_access` | `block_public_acls`, `block_public_policy`, `ignore_public_acls`, `restrict_public_buckets`, each `true`. `null` leaves the account setting alone. | `object({...})` | `{}` | No |
| `storage_lens` | Dashboards by label: `enabled` (`true`), `tier` (`"free"`), `advanced_metrics` (`activity`, `cost_optimization`, `data_protection`, `performance`, `status_code`), `prefix_metrics` (`min_storage_bytes_percentage` 1, `max_depth` 5, `delimiter` `/`), `organization` (`arn`), `include` or `exclude` (`bucket_arns`, `regions`), `export` (`bucket` with `arn`, `account_id`, `prefix`, `format` `Parquet` or `CSV`; `table`; `cloudwatch`). | `map(object({...}))` | `{}` | No |
| `encryption` | Encryption of the exports: `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Key ARN. Needed while a dashboard exports to a bucket or a table with `customer_key`, not allowed otherwise. | `string` | `null` | No |
| `s3_tables_catalog` | `create` (`false`), `external_engine_access` (`false`), `lake_formation` (`create`, `role`, `kms_key_arns`, `managed_policy_arns`, `permissions_boundary_arn`). | `object({...})` | `{}` | No |
| `access_grants` | `create` (`false`), `identity_center_arn`, `account_ids` (`[]`). See [S3 Access Grants](#s3-access-grants). | `object({...})` | `{}` | No |
| `alerts` | By label: `sns_topic_arn`, `events` (`changed`, `removed`), `enabled` (`true`). | `map(object({...}))` | `{}` | No |

## Outputs Specification

The module has several main resources and some calls create none of them, so there is no single `id` and `arn`.

| Name | Description | Sensitive |
| --- | --- | --- |
| `storage_lens_arns` | Label to dashboard ARN. Used by the policy of the export bucket and by `security/kms`. | No |
| `s3_tables_catalog_arn` | ARN of `s3tablescatalog`, or `null`. Used by `security/iam/role` for query roles. | No |
| `lake_formation_role_arn` | Role of the Lake Formation registration, or `null`. Used by `security/kms` of table buckets. | No |
| `access_grants_instance_arn` | ARN of the S3 Access Grants instance, or `null`. Used by `storage/s3/standard` and `security/ram`. | No |
| `access_grants_user_policy_json` | Policy for a role that asks for access, or `null`. Used by `security/iam/role`. | No |
| `alert_rule_arns` | Label to EventBridge rule ARN. Used by the policy of `integration/sns`. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| First apply | **Overwrites the Block Public Access of the account** |
| `block_public_access` values | Changed in place |
| `block_public_access = null` after it was set, or destroy | Removes the block of the account |
| Label of a dashboard, `application`, `environment` or `name` | Replaces the dashboard. **Its history is lost** |
| Region of the provider | A dashboard cannot move: it is created again |
| `s3_tables_catalog.external_engine_access` or `lake_formation.create` | Replaces the catalog. Lake Formation grants on it are lost, table data stays. `tags` change in place |
| Role of Lake Formation | Replaces the registration |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| Access denied on the public access block | An `S3_POLICY` of the organization forces it | Set `null` and `terraform state rm` |
| A bucket policy is refused, or a website returns access denied | The block | See [Block Public Access](#block-public-access) |
| The catalog already exists | The console integration | Import it |
| The block changes back and forth | Two calls manage it | Set `null` in all but one |
| No export file | Missing bucket or key statement, or the first 48 hours | See [Export bucket and key](#export-bucket-and-key) |
| Lake Formation refuses the role on the first apply | IAM was not ready yet | Apply again |

### Sandbox test

`tests/sandbox` changes the account and Region you are logged in to. How to run it: [module standard, file
07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **Use an account without public buckets and without an S3 integration of S3 Tables.** At the end the Block Public
  Access of the account is removed: set it again by hand if the account had it.
- It uses an advanced dashboard for a short time, which costs money.
- The table bucket `aws-s3` and the service-linked role of Storage Lens can stay. The KMS key stays for 7 days.
- It does not test the export to your own bucket.
- It does not work where an `S3_POLICY` applies, or in a Region without a Storage Lens home.

## AWS References

- Block Public Access: https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-control-block-public-access.html
- S3 policies of the organization: https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_s3.html
- Storage Lens: https://docs.aws.amazon.com/AmazonS3/latest/userguide/storage_lens_basics_metrics_recommendations.html
- Export encryption: https://docs.aws.amazon.com/AmazonS3/latest/userguide/storage_lens_encrypt_permissions.html
- Export to S3 Tables: https://docs.aws.amazon.com/AmazonS3/latest/userguide/storage-lens-s3-tables-permissions.html
- S3 Tables with analytics services: https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-tables-integration-overview.html
- S3 Tables with Lake Formation: https://docs.aws.amazon.com/lake-formation/latest/dg/enable-s3-tables-catalog-integration.html
- CloudTrail events of S3: https://docs.aws.amazon.com/AmazonS3/latest/userguide/cloudtrail-logging-s3-info.html
