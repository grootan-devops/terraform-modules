# AWS Lake Formation Module

Decides **who may see which table, column or row** of your data lake: for Athena, Glue, Redshift and EMR, in one place. It also registers the folders in S3 that Lake Formation guards, and puts tags such as `layer = gold` on your data.

With only the required inputs it creates nothing. Each entry of `grants` gives one team its rights.

### Architecture & Managed Resources

```mermaid
flowchart LR
  settings[account-settings/data-catalog] -->|admins, default_access| lf((Lake Formation))
  bucket[storage/s3/standard] -->|locations| loc["aws_lakeformation_resource.this[label]"] --> lf
  role["module.location_role"] -->|role_arn| loc
  tags[data_tags] --> tag["aws_lakeformation_lf_tag.this[key]"]
  tagged[tagged] --> on["aws_lakeformation_resource_lf_tags.this[label]"] --> lf
  tag --> on
  grants[grants] --> perm["aws_lakeformation_permissions"] --> lf
  grants -->|rows| filter["aws_lakeformation_data_cells_filter.this"] --> perm
  grants -->|opt_in| opt["aws_lakeformation_opt_in.this"] --> lf
  lf --> use[Athena, Glue, Redshift, EMR]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_lakeformation_resource.this["<label>"]` | One per entry | `locations` |
| `module.location_role[0]` ([`security/iam/role`](../../security/iam/role/README.md)) | With `locations`, without an own role | `location_role` |
| `aws_lakeformation_permissions.creators["<location>/<who>"]` | One per creator | `locations[*].creators` |
| `aws_lakeformation_lf_tag.this["<key>"]` | One per tag | `data_tags` |
| `aws_lakeformation_resource_lf_tags.this["<label>"]` | One per entry | `tagged` |
| `aws_lakeformation_permissions.database`, `.tables`, `.columns`, `.rows`, `.data_tags` | One for each principal and target | `grants` |
| `aws_lakeformation_data_cells_filter.this["<label>/<table>"]` | One per table | `grants[*].rows` |
| `aws_lakeformation_opt_in.this["<label>/<who>..."]` | When asked | `grants[*].opt_in` |
| `terraform_data.location`, `terraform_data.principals` | Always | Keep the Region and account, and check the grants |

#### IAM alone, or Lake Formation?

| | IAM alone | Lake Formation |
| --- | --- | --- |
| Rights for | Buckets, databases and tables | Also columns and rows |
| Written in | The policy of each role | One list, here |
| People of the company directory | No | Groups of IAM Identity Center |
| Good for | One team, few roles | Several teams that must see different things |

**You do not need this module for one team.** `user_policy_json` of [`analytics/athena`](../athena/README.md) and `access` of [`analytics/glue`](../glue/README.md) are enough then.

#### What must be on first

A grant alone protects nothing. A table is guarded only when all of this is true:

1. **The role that runs Terraform is an admin**: `lake_formation.admins` of [`account-settings/data-catalog`](../../account-settings/data-catalog/README.md#lake-formation).
2. **The files are registered**: `locations` here, or `lake_formation.create` in `s3_tables_catalog` of [`account-settings/s3`](../../account-settings/s3/README.md#s3-tables-catalog) for S3 Tables.
3. **Everybody else is kept out**, in one of two ways:

| Way | How | Others |
| --- | --- | --- |
| **Hybrid** (default) | `hybrid = true`, and `opt_in = true` in the grants | Go on with their IAM rights. Only the roles with `opt_in` are guarded |
| **Closed** | `hybrid = false`, and `default_access = "lake_formation"` in `account-settings/data-catalog` | Get in only with a grant |

4. **The role has no other way to the files**: no `s3:GetObject` on the bucket in its own policy.

- **Old tables stay open.** AWS gives the group `IAMAllowedPrincipals` the right `Super` on tables that were made with the default `iam`. Then everybody with IAM rights gets in, and even a grant for some columns shows **all** columns. In a closed location take this right away, for each old table and database:

  ```bash
  aws lakeformation revoke-permissions --principal DataLakePrincipalIdentifier=IAM_ALLOWED_PRINCIPALS \
    --permissions ALL --resource '{"Table":{"DatabaseName":"gold","Name":"customers"}}'
  ```

- In a hybrid location this right **must** stay, or the others lose access.
- Start with hybrid. `hybrid = false` stops every job and person without a grant at once.

#### Team analysts sees gold without the email column

| Step | Where | Set |
| --- | --- | --- |
| Admin | `account-settings/data-catalog` | `lake_formation = { admins = [<Terraform role>] }` |
| Guard the files | Here | `locations = { gold = { bucket_arn, prefix = "gold/" } }` |
| The right | Here | `grants = { analysts = { to = { analysts = <role> }, database = "gold", tables = ["customers"], without_columns = ["email"], opt_in = true } }` |
| Let the role ask | `security/iam/role` | `inline_policies = { ask = { json = module.data_access.user_policy_json } }` |
| Run queries | `analytics/athena` | `user_policy_json`, **without** `access.buckets` for this data |

`SELECT * FROM customers` then shows every column but `email`.

#### Choosing inputs

| You need | Set in `grants` |
| --- | --- |
| One or more tables | `database`, `tables` |
| All tables of a database, also new ones | `database`, `all_tables = true` |
| Everything with a tag, also later | `data_tags = { layer = ["gold"] }` |
| Only some columns | `columns`, or `without_columns` |
| Only some rows | `rows = "country = 'DE'"`, also together with columns |
| S3 Tables | `table_bucket_arn`, with the namespace as `database` |
| A job that makes tables | `database` with `access = "create_tables"`, and `creators` of the location |
| Another account | Its ID, the ARN of an organization or OU, or of one role in `to` |
| Data that another account shares with you | `account_id` of the owner |

| `access` | On a database alone | On tables | With `data_tags` |
| --- | --- | --- | --- |
| `see` | Its name and settings | Names and types of columns, no data | Both |
| `read` (default) | Fails at plan | Read | Read tables, see databases |
| `write` | Fails at plan | Read, add, change and delete rows, change the schema | The same, see databases |
| `create_tables` | Make tables. Who makes one may do everything with it | Fails at plan | On databases |
| `manage` | Change and **delete** it, make tables | Also **delete** the table | Both |

- **Tags of one grant must all fit.** Values of one tag are "or". For "or" between tags make two grants.
- **Grants add up.** Two grants for the same table give the higher right, so a grant for all columns beats `without_columns`. For one principal and table use one entry; the plan refuses two of them. It cannot see that a tag also opens the table: tag the column too, as `customer-emails` in the complete example does.
- A row filter counts only for reading. Its condition is [PartiQL](https://docs.aws.amazon.com/lake-formation/latest/dg/data-filtering.html), without `array` and `map` columns.
- Columns of partitions cannot be hidden.
- **Glue reads limited columns and rows only with Glue 5.0 or newer**, for Iceberg and Hive tables.
- With another account, Athena and Redshift follow `columns`, but **not `without_columns`**.

#### What roles need besides a grant

| Role | Needs |
| --- | --- |
| Every role | `user_policy_json` of this module, and IAM rights on the Glue Data Catalog. Both sides must allow |
| Job of `analytics/glue` | `access.lake_formation = true` and its database in `access`. Put its ARN from `job_role_arns` into `to`, with `write` or `create_tables` |
| Crawler of `analytics/glue` | `lake_formation = true`, a grant with `create_tables`, and `creators` of the location |
| Users of `analytics/athena` | `user_policy_json` of Athena with `access.databases`, but without `access.buckets`. For S3 Tables `access.lake_formation = true` |
| Another account | An admin there accepts the share in AWS RAM, not needed inside an organization with sharing on, makes a resource link, and gives rights to its own roles |

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | An account ID, organization, OU or role in `to`. Needs `cross_account_version` 3 or higher in `account-settings/data-catalog`, 4 for hybrid locations, which the plan checks only for 3. The catalog must not use the AWS key |
| Create it in another Region | `providers = { aws = aws.<alias> }`. Tags, grants and locations are per Region |
| Copy it to other Regions | Not supported by AWS: call the module in each Region |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Rights for single people of IAM Identity Center | AWS CLI. The provider makes the grant and then [fails to read it](https://github.com/hashicorp/terraform-provider-aws/issues/49319) | Use a group |
| Saved LF-Tag expressions in a grant | AWS CLI (`LFTagPolicy.ExpressionName`) | List the tags in `data_tags`, at most 900 bytes |
| Rights on a whole catalog, such as `s3tablescatalog` | AWS CLI ([issue](https://github.com/hashicorp/terraform-provider-aws/issues/46246)) | Grant each namespace |
| Taking away the right of `IAMAllowedPrincipals` | AWS CLI, see above | - |
| Grants by attributes of the principal, row-level policies and functions | Console or AWS CLI | - |

#### Not covered

| Left out | Reason |
| --- | --- |
| Admins, default rights, Identity Center, sharing version | Once per account and Region: `account-settings/data-catalog` |
| `ALL` (`Super`) | AWS gives it back in other words, and [every plan shows a change](https://github.com/hashicorp/terraform-provider-aws/issues/49453). `manage` names each right |
| Rights for others to change or use tags | Only admins tag data here |
| The service-linked role for locations | AWS recommends an own role. It also loses folders when [several are registered at once](https://github.com/hashicorp/terraform-provider-aws/issues/49685) |

#### Lifecycle and recreation

| Change | Result |
| --- | --- |
| `grants` | The old right is taken away first, then the new one is given. Queries can fail for some seconds |
| `locations[*].bucket_arn`, `prefix`, `hybrid`, `location_role.role` | The folder is registered again. **In between IAM alone decides** |
| Removing a location | IAM alone decides again. Files stay |
| `application`, `environment`, `name` | A new role, so locations are registered again, and new row filters |
| Removing a value of `data_tags` | AWS takes it off all data and grants that use it |
| Removing a grant | Queries that run may finish. **Look once if it is really gone**, see [Known caveats](#known-caveats) |

### Security & Compliance Guardrails

- Nobody gets a right by default, and nobody may pass it on without `can_grant`.
- The role of the locations may use only their folders and keys, and only Lake Formation of this account may use it.
- `user_policy_json` has `Resource = "*"`, because `lakeformation:GetDataAccess` knows no resource.
- The plan stops for admins in `grants`, for the same data twice, and for other accounts while the sharing version is too old. It reads the settings of Lake Formation for that.
- Writers always see the whole table: AWS ignores columns and rows for them, so the plan refuses the mix.

#### Key policy

A key of `security/kms` needs nothing more in the same account: name it in `kms_key_arns`. A key policy or bucket policy that names single roles, or belongs to another account, must allow `location_role_arn`.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS. A destroy takes all rights and registrations away. Databases, tables and files stay, and IAM alone decides about them. |
| Backup | Nothing to back up: the code is the copy. |
| Encryption | The module stores no data. The role uses the keys of your files. |
| Encryption in transit | All calls to AWS use HTTPS. |
| Logging | No log of its own. CloudTrail records each grant and each `GetDataAccess` with the role and table. |
| Alarms and alerts | No metrics. Changes of the account settings: `alerts` of `account-settings/data-catalog`. |
| IAM | One role for the locations, with your boundary and policies in `location_role`, or your own. |
| Public access | None. Other accounts get in only when you name them in `to` or `creators`. |
| High availability | Managed by AWS. |
| Secrets | None. |
| Cost | No fixed price. AWS lists what costs money, such as filtering of rows, on the page with the [prices](https://aws.amazon.com/lake-formation/pricing/). |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: Lake Formation is on the AWS lists only with governed tables, which ended in 2024 and are not used here. No resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "data_access" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/lake-formation?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "lake"

  grants = {
    analysts = {
      to              = { analysts = "arn:aws:iam::111122223333:role/analysts" }
      database        = "gold"
      tables          = ["customers"]
      without_columns = ["email"]
    }
  }
}
```

### Complete Production Example

A guarded folder, tags for the layers, a job that writes bronze, analysts that see gold without emails and only German orders, S3 Tables, a partner account, and data that another account shares.

These cannot be combined: `database` and `data_tags`; `tables` and `all_tables`; `table_bucket_arn` and `account_id`; `columns` and `without_columns`; `without_columns` and `can_grant`; `opt_in` and `data_tags`, groups or other accounts; `location_role.role` and its other fields.

```hcl
provider "aws" {
  region = "eu-west-1"
}

locals {
  analysts_group = "arn:aws:identitystore:::group/a1b2c3d4-5678-90ab-cdef-1234567890ab"
  table_bucket   = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-prod-lake"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
}

module "bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
  kms_key_arn = module.kms.arn
}

module "data_catalog" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/data-catalog?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "catalog"
  kms_key_arn = module.kms.arn

  lake_formation = {
    admins                = ["arn:aws:iam::111122223333:role/terraform"]
    default_access        = "iam"
    cross_account_version = 4
  }
}

module "etl_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "etl"
  trusted_services = ["glue.amazonaws.com"]

  inline_policies = {
    ask-lake-formation = { json = module.data_access.user_policy_json }
  }
}

module "analyst_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "analysts"
  trusted_principals = { company = { account_ids = ["111122223333"] } }

  inline_policies = {
    ask-lake-formation = { json = module.data_access.user_policy_json }
  }
}

module "data_access" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/lake-formation?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
  tags        = { Team = "data" }

  locations = {
    files = {
      bucket_arn   = module.bucket.arn
      prefix       = "lake/"
      hybrid       = true
      write        = true
      kms_key_arns = [module.kms.arn]
      creators     = { etl = module.etl_role.arn }
    }
  }

  location_role = {
    managed_policy_arns      = []
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  data_tags = {
    layer   = ["bronze", "silver", "gold"]
    privacy = ["open", "personal"]
  }

  tagged = {
    bronze          = { database = "shop_prod_bronze", tags = { layer = "bronze", privacy = "personal" } }
    gold            = { database = "shop_prod_gold", tags = { layer = "gold", privacy = "open" } }
    customer-emails = { database = "shop_prod_gold", table = "customers", columns = ["email"], tags = { privacy = "personal" } }
    lake-gold       = { database = "gold", table_bucket_arn = local.table_bucket, tags = { layer = "gold", privacy = "open" } }
  }

  grants = {
    company-gold = {
      to        = { analysts = local.analysts_group }
      data_tags = { layer = ["gold"], privacy = ["open"] }
      access    = "read"
    }

    etl-bronze = {
      to       = { etl = module.etl_role.arn }
      database = "shop_prod_bronze"
      access   = "create_tables"
      opt_in   = true
    }

    etl-bronze-tables = {
      to         = { etl = module.etl_role.arn }
      database   = "shop_prod_bronze"
      all_tables = true
      access     = "write"
      opt_in     = true
    }

    customers-without-email = {
      to              = { analysts = module.analyst_role.arn }
      database        = "shop_prod_gold"
      tables          = ["customers"]
      without_columns = ["email"]
      opt_in          = true
    }

    german-orders = {
      to       = { analysts = module.analyst_role.arn }
      database = "shop_prod_gold"
      tables   = ["orders"]
      columns  = ["id", "country", "total"]
      rows     = "country = 'DE'"
      opt_in   = true
    }

    lake-sales = {
      to               = { analysts = module.analyst_role.arn }
      database         = "gold"
      tables           = ["sales"]
      table_bucket_arn = local.table_bucket
      access           = "read"
    }

    partner = {
      to         = { partner = "444455556666" }
      database   = "shop_prod_partner"
      all_tables = true
      access     = "read"
      can_grant  = true
    }

    from-finance = {
      to         = { analysts = module.analyst_role.arn }
      database   = "finance_reports"
      tables     = ["budget"]
      account_id = "777788889999"
    }
  }

  depends_on = [module.data_catalog]
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new role and new row filters. | `string` | `**Required**` | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. | `string` | `**Required**` | Yes |
| `name` | Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new role and new row filters. | `string` | `**Required**` | Yes |
| `tags` | Additional tags for the role, at most 46. The governance tags Application, Environment, Name and ManagedBy always win. For tags of data see data_tags. | `map(string)` | `{}` | No |
| `locations` | Folders in S3 that Lake Formation guards, by label. bucket_arn, prefix (whole bucket) such as gold/, write (true) lets the role of the location also write, kms_key_arns of the files. hybrid = true (default) changes nothing for others: only roles with opt_in in grants are guarded, and everybody else goes on with IAM. **hybrid = false closes the folder for everybody without a grant.** creators, a label to an ARN, may make databases and tables there. A changed bucket_arn, prefix or hybrid registers the folder again. Not for S3 Tables: account-settings/s3 registers those. | `map(object({...}))` | `{}` | No |
| `location_role` | Role with which Lake Formation reads and writes the locations. The module makes one with only these folders and keys. role = { arn } uses your own. managed_policy_arns and permissions_boundary_arn are for the role of the module. Another role registers the locations again. | `object({...})` | `{}` | No |
| `data_tags` | Tags for data (LF-Tags) and the values that each may have, such as { layer = ["bronze", "silver", "gold"] }. Only lowercase. They exist once per account and Region, so define each one in only one call. They are not the tags of the bill. | `map(set(string))` | `{}` | No |
| `tagged` | Which data has which tags, by label: database, table (null for the whole database), columns (null for the whole table), table_bucket_arn for S3 Tables, and tags with one value each, such as { layer = "gold" }. Tables take over the tags of their database, and columns those of their table. The tags must exist: in data_tags, or made elsewhere. | `map(object({...}))` | `{}` | No |
| `grants` | Who may do what, by label. to: a label to the ARN of a role, user, group of IAM Identity Center (arn:aws:identitystore:::group/<id>), organization or OU, or an account ID. What: database alone, database with tables or all_tables, or data_tags such as { layer = ["gold"] } in place of a database. table_bucket_arn for S3 Tables, where the database is the namespace, and account_id for a database that another account shares. access: see (names and columns), read (default), write, create_tables or manage. columns or without_columns, and rows, such as country = 'DE', limit reading. can_grant (false) lets them pass it on. opt_in = true is needed in hybrid locations. See the README for what fits together. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `location_arns` | Label of each location to the ARN that is registered with Lake Formation. | No |
| `location_role_arn` | ARN of the role with which Lake Formation uses the locations. A bucket policy or key policy that names single roles must allow it. Null without locations. | No |
| `user_policy_json` | IAM policy that every role with a grant needs, next to its rights on the Glue Data Catalog: it lets it ask Lake Formation for data. What it gets is decided by the grants. Attach it with inline_policies of security/iam/role. | No |

There is no `id` or `arn`: a call has no main resource.

## Known caveats

| What you see | Why | Do |
| --- | --- | --- |
| A grant for some columns shows all of them | `IAMAllowedPrincipals` still has rights on the table, or a second grant or tag opens it | [What must be on first](#what-must-be-on-first) |
| Every plan makes a grant again | The same reason, or [AWS answers late](https://github.com/hashicorp/terraform-provider-aws/issues/50153) with hundreds of grants | Remove the right of `IAMAllowedPrincipals`. Use `all_tables` or tags in place of many grants |
| A right is still there after its grant was removed | The provider [reports success](https://github.com/hashicorp/terraform-provider-aws/issues/51507) also when AWS refused, mostly because of `IAMAllowedPrincipals` | `aws lakeformation list-permissions --principal DataLakePrincipalIdentifier=<ARN>`, then revoke it |
| "Insufficient Lake Formation permission(s)" in the apply | The role of Terraform is no admin | `lake_formation.admins` of `account-settings/data-catalog` |
| The same in a query | No grant, or the database itself is hidden | A grant with `access = "see"` on the database |
| A job cannot make a table | The folder is registered, and it is no creator | `locations[*].creators` |
| A rights error for a role that Terraform just made | IAM needs some seconds. The provider tries again by itself | Apply again |
| Shared data is not in Athena | The other account needs a resource link | [What roles need](#what-roles-need-besides-a-grant) |

Call `account-settings/data-catalog` first. In the same configuration add `depends_on = [module.data_catalog]`, as in the complete example.

[Quotas](https://docs.aws.amazon.com/general/latest/gr/lake-formation.html): 30 admins, 10,000 locations, 1,000 tags with 1,000 values each, 50 grants by tag for one principal, and 100 row filters for one principal on a table.

### Sandbox test

`tests/sandbox` makes a key, a bucket and a role, registers a folder, tags a database, and gives the role rights by name, tag, column and row. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- The role that runs it must be an admin of Lake Formation, and a Glue database with a table must exist. Pass `-var` for `sandbox_database`, `sandbox_table` and `sandbox_column`, a column of that table.
- The key stays in "Pending deletion" for 7 days.
- It runs no query, so it does not show what the role really sees.

## AWS References

- Rights: https://docs.aws.amazon.com/lake-formation/latest/dg/lf-permissions-reference.html
- Hybrid access: https://docs.aws.amazon.com/lake-formation/latest/dg/hybrid-access-mode.html
- Role for locations: https://docs.aws.amazon.com/lake-formation/latest/dg/registration-role.html
- Tags for data: https://docs.aws.amazon.com/lake-formation/latest/dg/lf-tag-considerations.html
- Columns and rows: https://docs.aws.amazon.com/lake-formation/latest/dg/data-filtering-notes.html
- Other accounts: https://docs.aws.amazon.com/lake-formation/latest/dg/cross-account-prereqs.html
- S3 Tables: https://docs.aws.amazon.com/lake-formation/latest/dg/s3-tables-grant-permissions.html
- From IAM alone to Lake Formation: https://docs.aws.amazon.com/lake-formation/latest/dg/upgrade-glue-lake-formation.html
