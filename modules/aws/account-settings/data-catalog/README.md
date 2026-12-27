# AWS Data Catalog Account Settings Module

Settings of the AWS Glue Data Catalog and AWS Lake Formation that exist **once per account and Region**: encryption of the catalog and of connection passwords, admins and defaults of Lake Formation, IAM Identity Center, and sharing the catalog with other accounts. The catalog is the list of all tables that Glue, Athena, Redshift and EMR use.

With only the required inputs it encrypts new entries of the catalog and passwords of Glue connections with your key. Lake Formation and sharing stay as they are.

**Read this before the first apply:** call it once per account and Region, from one place. The settings overwrite what is there, but [an old policy must be imported](#share-the-catalog). `lake_formation` also replaces the list of admins, and a destroy does not bring old values back.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `account` |
| Create it | Once for each account and Region with Glue, Athena or Redshift, before the first table |
| Price while idle | None |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `password_key.arn` | `security/kms` `arn` | An own key for the passwords of connections |
| `lake_formation.admins` | `security/iam/role` `arn` | Who may give rights on data |
| `identity_center.instance_arn` | `security/iam/identity-center` `instance_arn` | Rights for people and groups of your company |
| `zero_etl[*].source_arns` | `database/dynamodb` `arn` | Tables that Glue may copy into the lake |
| `zero_etl[*].table_buckets` | `storage/s3/table` `name` | Where the copies may go |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the catalog |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a changed setting |

## Used by

No other module takes an output of this one yet.

## Values by environment

The catalog of an account has the tables of all its environments, so each one has its own databases. Only own accounts hold them fully apart.

## Architecture & Managed Resources

```mermaid
flowchart LR
  key[security/kms] -->|kms_key_arn, password_key| enc["aws_glue_data_catalog_encryption_settings.this"]
  role["module.encryption_role"] -->|encryption_role| enc
  lf[lake_formation] --> set["aws_lakeformation_data_lake_settings.this"]
  idc[identity_center] --> conn["aws_lakeformation_identity_center_configuration.this"]
  share[catalog_access, zero_etl] --> pol["aws_glue_resource_policy.this"]
  alerts[alerts] --> rule["aws_cloudwatch_event_rule.alert"] --> sns[integration/sns]
  enc -->|id, user_policy_json| use[analytics/glue, analytics/athena, analytics/lake-formation]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_glue_data_catalog_encryption_settings.this` | Always | `encryption`, `kms_key_arn`, `password_key` |
| `module.encryption_role[0]` ([`security/iam/role`](../../security/iam/role/README.md)) | With `customer_key` | `encryption_role` |
| `aws_lakeformation_data_lake_settings.this[0]` | When asked | `lake_formation` |
| `aws_lakeformation_identity_center_configuration.this[0]` | When asked | `identity_center` |
| `aws_glue_resource_policy.this[0]` | When asked | `catalog_access`, `zero_etl` |
| `aws_cloudwatch_event_rule.alert["<label>"]`, `aws_cloudwatch_event_target.alert["<label>"]` | One for each entry | `alerts` |
| `terraform_data.region`, `terraform_data.default_access` | Always | Keep the name of the role, and make the settings again when `default_access` changes |

### What belongs where

| You need | Use |
| --- | --- |
| Settings once per account and Region | This module |
| Databases, tables, crawlers, jobs, connections | `analytics/glue` |
| Who may see which table, column or row | `analytics/lake-formation` |
| S3 Tables in Athena and Redshift | `s3_tables_catalog` of [`account-settings/s3`](../s3/README.md#s3-tables-catalog). That catalog has its own defaults and keys |

### Encryption

- It covers names, columns and other details in the catalog, **not the files**. Files are encrypted by their bucket.
- **Only new objects are encrypted.** Old ones stay as they are, and objects with an older key still need that key. Never delete it.
- **With `encryption_role` (default)** Glue uses the key through a role, so nobody who uses the catalog needs rights on it. AWS warns: with such a role you can no longer open objects that were encrypted with the key of AWS (`aws_key`) before. In an account that used `aws_key`, set `encryption_role = { create = false }`.
- **With `create = false`** each user, job and crawler needs `user_policy_json`. Without it they get "access denied" for new tables.
- With `aws_key` the search and business context of the catalog are not available, and people of IAM Identity Center cannot use it.
- **Passwords of connections:** who makes a connection needs `kms:Encrypt`, and jobs and crawlers need `kms:Decrypt`, also with the role. `user_policy_json` has the second one. Better keep passwords in Secrets Manager and give the connection only the secret.
- The role that runs Terraform needs `iam:PassRole` for the role, and `kms:CreateGrant`, `kms:DescribeKey` and `kms:Decrypt` on the key.

### Lake Formation

| `default_access` | New databases and tables | Good for |
| --- | --- | --- |
| `iam` (default) | Everybody with IAM rights for Glue and S3 gets in, as in a new account | Few teams, or an account that runs already |
| `lake_formation` | Nobody gets in without a grant of `analytics/lake-formation` | Many teams with different rights |

- **It counts only for new databases and tables.** Old ones keep the right `Super` for `IAMAllowedPrincipals`, until you revoke it table by table. AWS describes [the way](https://docs.aws.amazon.com/lake-formation/latest/dg/upgrade-glue-lake-formation.html).
- **With `lake_formation` jobs and crawlers also need grants**, for example to make tables. Without them they fail for new databases.
- **A change of `default_access` makes the settings again.** For a moment there are no admins. The provider cannot remove the old default in another way.
- If somebody turns "Use only IAM access control" on in the console, the plan stops with a message that says what to do.
- **Admins:** add the role that runs Terraform, or it cannot grant rights later. For Redshift add its service-linked role to `read_only_admins`, if you use Redshift with Lake Formation.
- **`cross_account_version`:** 3 is the oldest that shares with single roles, 4 also shares tables that still use IAM, and 5 has no limit for the number of tables. **5 cannot go back**, and then a change of `default_access` and a destroy probably fail, because both set version 1 first. That is not confirmed.
- **`full_table_access_engines`** is needed for jobs of `analytics/glue` with `access.lake_formation = true`, because AWS counts Spark there as an outside engine. It and `data_filtering` trust such engines to follow the rules: keep them off when only Athena and Redshift read the data.

### Share the catalog

`catalog_access` opens databases for roles of other accounts with IAM rights. For rights by column or row, or for whole organizations, use grants of `analytics/lake-formation`.

1. Name the roles, or the whole account, and the databases here.
2. The other account gives its role the same `glue:` actions on the ARNs of this catalog.
3. The files need a bucket policy too: `policy_statements` of `storage/s3/standard`, and the key policy.

There is one policy for the catalog. **If one exists already, the first apply fails**: import it, and the next apply replaces it: `terraform import '<module>.aws_glue_resource_policy.this[0]' <region>`. The policy of the module always lets AWS RAM share (`glue:ShareResource`), so grants of Lake Formation to other accounts go on working.

### Zero-ETL

[`zero_etl` of `analytics/glue`](../../analytics/glue/README.md#zero-etl) copies tables of DynamoDB and objects of other systems into the lake. The [policy of the catalog](https://docs.aws.amazon.com/glue/latest/dg/zero-etl-target.html) must allow it, or the copy never starts. Apply this first:

```hcl
zero_etl = {
  orders = { source_arns = [module.orders.arn], table_buckets = [module.lake.name] }
}
```

- `glue.amazonaws.com` gets only `glue:AuthorizeInboundIntegration`, only for these sources and targets.
- Write `databases` as names, such as `"shop_prod_lake_crm"`. The output of `analytics/glue` would make a circle, because the copy waits for this policy.
- For a source with a connection, the ARN is `arn:aws:glue:<region>:<account>:connection/<name>`.
- The person who makes the copy needs `glue:CreateInboundIntegration`. A copy from another account is not covered.

### Alerts

| Event | Sent when somebody changes |
| --- | --- |
| `encryption` | The key or the encryption of the catalog |
| `lake_formation` | Admins, defaults, or the connection to IAM Identity Center |
| `sharing` | The policy of the catalog |

They need a CloudTrail trail in the Region ([`security/cloudtrail`](../../security/cloudtrail/README.md)). Changes by this module are reported too.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `catalog_access`, or grants of `analytics/lake-formation` |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | Not supported by AWS: each Region has its own catalog |

### Not covered

| Left out | Reason |
| --- | --- |
| `catalog_id` | The module always sets up the catalog of the account of its provider. For another account pass its provider |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it |
| --- | --- |
| Accounts and apps that may use the connection to IAM Identity Center (`share-recipients`, `external-filtering`, Redshift) | `aws lakeformation update-lake-formation-identity-center-configuration` |
| Lake Formation for people of an outside identity provider (`IdpSettings`) | `aws lakeformation put-data-lake-settings` |
| Auto-discovery, search and business context of the catalog | Glue console |

### What Terraform does not show

- `enable_hybrid` of the policy: the provider does not read it back.
- Grants that others made, and the old right of `IAMAllowedPrincipals` on old tables.

## Security & Compliance Guardrails

- The key is checked: enabled, yours, symmetric, in the same account and Region.
- The encryption role may use only this key, and Glue may pass it on only for this catalog. It trusts `glue.amazonaws.com` without a limit to the account, because AWS does not document that Glue sends one here.
- Nothing is shared by default. `catalog_access` takes only exact roles, users or accounts, never everybody. `zero_etl` takes only exact sources and targets.
- The lists of admins are complete: a plan shows everybody who was added by hand.

### Key policy

A key of `security/kms` needs nothing more in the same account. For the search of the catalog, and for a key policy that names single roles, allow `encryption_role_arn`.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for these settings. A destroy keeps databases and tables. See [Lifecycle and Recreation](#lifecycle-and-recreation) |
| Backup | Nothing to back up: the code is the copy |
| KMS encryption | Your key by default, `aws_key`, or `off` |
| Encryption in transit | All calls to AWS use HTTPS |
| Logs | The module creates no log group. CloudTrail records every change. `log_query_roles` adds the role of a query to the S3 data events |
| Alarms and alerts | No metrics. `alerts` for changes, off by default |
| IAM | One role, with your policies and boundary, or your own |
| Public access | None. Other accounts get in only with `catalog_access` |
| High availability | Managed by AWS |
| Secrets | None |
| Cost | The settings are free. Calls to your key cost money |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: none of these settings is on the AWS lists of ending services, and no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

Two keys, an admin role, Lake Formation as the guard of new tables, IAM Identity Center, two shares, two sources for zero-ETL and alerts.

These cannot be combined: `encryption_role.role` and its other fields; `encryption_role` settings and `aws_key` or `off`; the same role in `admins` and `read_only_admins`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of `<application>-<environment>-<name>`, which starts the names of the role and the alerts. Changing it replaces them. | `string` | `**Required**` | Yes |
| `environment` | Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. | `string` | `**Required**` | Yes |
| `name` | Last part of `<application>-<environment>-<name>`. Letters, digits and _ . -. Changing it replaces the role and the alerts. | `string` | `**Required**` | Yes |
| `tags` | Additional tags for the encryption role and the alerts: the settings themselves take none. The tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `encryption` | Encryption of the names, columns and other details in the Data Catalog, not of the data: customer_key uses kms_key_arn, aws_key uses the key of AWS for Glue, off stores them without KMS. A change counts only for new objects, so old keys must stay. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key for the catalog, in the same account and Region. Needed with encryption customer_key. It also encrypts the passwords of connections, unless password_key names another key. Create it with security/kms. | `string` | `null` | With `customer_key` |
| `encryption_role` | Role with which Glue uses kms_key_arn, so that users of the catalog need no rights on the key. On by default with customer_key, and the module makes the role. create = false asks each user for rights on the key instead. role = { arn } uses your own. managed_policy_arns and permissions_boundary_arn are for the created role. | `object({...})` | `{}` | No |
| `password_key` | Another KMS key, as { arn }, for the passwords of Glue connections. Null (default) uses kms_key_arn. Set it also to encrypt passwords with encryption aws_key or off. Who makes a connection needs kms:Encrypt on it, and jobs and crawlers need kms:Decrypt. | `object({ arn = string })` | `null` | No |
| `lake_formation` | Settings of Lake Formation for this account and Region. Null (default) leaves them alone. **They overwrite what is there, also the list of admins.** admins may grant everything: add the role that runs Terraform. default_access decides who guards new databases and tables: iam (default) or lake_formation. cross_account_version is 3, 4 (default) or 5, and 5 cannot go back. full_table_access_engines lets jobs of analytics/glue with access.lake_formation, and other query engines, use whole tables. data_filtering = { account_ids, session_tag_values } lets EMR and other engines filter rows and columns themselves. log_query_roles writes the role of a query into the CloudTrail log of S3. trusted_account_ids may see the ARNs of your users in their logs. | `object({...})` | `null` | No |
| `identity_center` | Connects Lake Formation with IAM Identity Center, as { instance_arn }, so that you can grant tables to people and groups. Null (default) is off. Another instance replaces the connection. | `object({ instance_arn = string })` | `null` | No |
| `catalog_access` | Roles and accounts that may use databases of this catalog with IAM rights, by a label, mostly from other accounts. Empty (default) shares nothing and makes no policy. principal_arns are roles, users or `arn:aws:iam::<account>:root`, databases are names, or * at the end of a name, and write adds changing tables. It opens only the catalog: the files need their own policy. For rights by column or row use grants of analytics/lake-formation. | `map(object({...}))` | `{}` | No |
| `zero_etl` | Which sources zero-ETL integrations of AWS Glue may copy into this catalog, by a label: `{ source_arns, databases = [], table_buckets = [] }`. Needed by zero_etl of analytics/glue. | `map(object({...}))` | `{}` | No |
| `alerts` | Messages to an SNS topic when somebody changes these settings, by your own label, off by default. events chooses encryption, lake_formation and sharing (all by default). It needs a CloudTrail trail. enabled = false pauses it. The topic and its key must allow events.amazonaws.com. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the Data Catalog, which is the account ID. It is ready when the settings are, so a database that waits for it is encrypted. | No |
| `arn` | ARN of the Data Catalog of this Region, `arn:aws:glue:<region>:<account>:catalog`, for policies of roles. | No |
| `encryption_role_arn` | ARN of the role with which Glue uses the key of the catalog. A key policy that names single roles must allow it. Null when encryption_role is off or no customer key is used. | No |
| `user_policy_json` | IAM policy with the rights on keys that a user of the catalog still needs: reading passwords of connections, and the key of the catalog when encryption_role is off. For roles of analytics/glue and analytics/athena. Null when nothing is needed. | No |
| `identity_center_application_arn` | ARN of the application that Lake Formation has in IAM Identity Center. Null without identity_center. | No |
| `alert_rule_arns` | Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic. | No |

## Lifecycle and Recreation

| Change | Result |
| --- | --- |
| `encryption`, `kms_key_arn` | In place, only for new objects. After `off`, make a new crawler for each one that ran before: AWS says that the old ones fail |
| `lake_formation.default_access` | The settings are made again, and new tables follow the new rule |
| `application`, `environment`, `name` | A new role and new alerts. The settings change in place |
| `identity_center` | A new connection. Grants to people and groups can be lost |
| **Remove `lake_formation`, or destroy** | **The provider leaves no admins, version 1, and Lake Formation as the guard of new tables**, also when it was `iam` before. New tables then need grants |
| Destroy | New objects of the catalog are no longer encrypted with your key. Users of old objects may then need rights on the key, and crawlers that ran before fail |

To keep the settings but stop managing them, use `terraform state rm`.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| The first apply cannot assume the role | IAM needs some seconds | Apply again |
| Jobs or people get "access denied" for new tables | `create = false` without rights on the key, or `default_access = "lake_formation"` without grants | `user_policy_json`, or grants |
| Old tables cannot be opened | They use the key of AWS, and the role is on | `encryption_role = { create = false }` |
| `ConditionCheckFailureException` for `catalog_access` | The catalog has a policy already | [Import it](#share-the-catalog) |
| `Insufficient Lake Formation permission(s)` for Terraform | Its role is not an admin | Add it to `admins` |
| The plan says that somebody turned on the IAM default | A change in the console | Follow the message |

### Sandbox test

`tests/sandbox` changes the settings of the account and Region you are logged in to. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **Use an account and Region without a catalog and without Lake Formation.** At the end Lake Formation has no admins and is the guard of new tables: set "Use only IAM access control" by hand if you need it.
- Pass `-var sandbox_principal_arn=<ARN of an IAM role>`. The role that runs the test must be able to change Lake Formation.
- The key stays in "Pending deletion" for 7 days.
- It does not test version 5, IAM Identity Center or another account.

The unit test cannot show the check for a change in the console, because a mock has no old state. It was checked on 2026-12-25 with a plan of the real provider without AWS.

## AWS References

- Encryption of the catalog: <https://docs.aws.amazon.com/glue/latest/dg/encrypt-glue-data-catalog.html>
- Passwords of connections: <https://docs.aws.amazon.com/glue/latest/dg/encrypt-connection-passwords.html>
- Defaults of Lake Formation: <https://docs.aws.amazon.com/lake-formation/latest/dg/change-settings.html>
- Versions for sharing: <https://docs.aws.amazon.com/lake-formation/latest/dg/optimize-ram.html>
- Sharing with a policy and with grants: <https://docs.aws.amazon.com/lake-formation/latest/dg/hybrid-cross-account.html>
- Policy of the catalog: <https://docs.aws.amazon.com/glue/latest/dg/cross-account-access.html>
- IAM Identity Center: <https://docs.aws.amazon.com/lake-formation/latest/dg/connect-lf-identity-center.html>
