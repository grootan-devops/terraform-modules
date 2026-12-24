# AWS RDS Instance Module

Creates one database on Amazon RDS, with any of its engines: PostgreSQL, MySQL, MariaDB, Oracle, SQL Server or Db2. AWS runs, patches and backs up the server.
Read replicas, a copy of the backups in another Region, a proxy, roles, logs, alarms and data feeds to Redshift are optional parts of the same call.

With only the required inputs you get a private database in two zones, encrypted with your KMS key. It accepts only encrypted connections. Backups stay for 7 days, the disk has
20 GB and grows by itself to 40 GB, and nobody can delete the database by accident. With PostgreSQL, MySQL and MariaDB, apps can log in with their IAM role.

> **You pay for every hour, also when nobody uses the database**, and twice for `multi_az`. For tests use `db.t4g.micro` with
> `multi_az = false`. See [prices](https://aws.amazon.com/rds/pricing/). For a database that can stop when idle, look at `database/rds/aurora`.
> Oracle, SQL Server and Db2 also cost a license, see [Licenses](#licenses).

### Architecture & Managed Resources

```mermaid
flowchart LR
  app[Your app] -->|"endpoint and tls_port"| db[aws_db_instance.this]
  approle[security/iam/role of the app] -->|connect_policy_json| db
  secret["Your secret in Secrets Manager"] -->|"password_wo, never in the state"| db
  subnets[network/vpc] -->|subnet_ids| group[aws_db_subnet_group.this] --> db
  sg[network/security-group] -->|security_group_ids| db
  key[security/kms] -->|kms_key_arn| db
  parameters["aws_db_parameter_group.this, forces TLS"] --> db
  features["aws_db_option_group.this, not for postgres"] --> db
  db -->|"oracle.tenant_databases"| tenant[aws_rds_tenant_database.this]
  directory[Active Directory] -->|domain| db
  app -->|"proxy.endpoint, TLS"| proxy["module.proxy[0]"] --> db
  db -->|replicas| replica[aws_db_instance.replica] -->|replica_endpoints| readers[Apps that only read]
  db -->|backup_copy| copy["aws_db_instance_automated_backups_replication.this, other Region"]
  db -->|integrations| redshift[Redshift or SageMaker]
  files[S3, EFS or Lambda] <-->|associated_roles| db
  db --> logs[observability/cloudwatch/log-group]
  db --> alarms[observability/cloudwatch/alarm]
  db -->|alerts| rule[aws_cloudwatch_event_rule.alert] --> topic[integration/sns]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_db_instance.this` | Always | Most inputs |
| `aws_db_subnet_group.this` | Always | `subnet_ids` |
| `aws_db_parameter_group.this` | Always | `engine`, `engine_version`, `parameters`, `logs`, `integrations`, `sql_server`, `db2` |
| `aws_db_option_group.this[0]` | For every engine except postgres, not for an Oracle or SQL Server database with `replica_of` | `options`, `logs`, `final_snapshot` |
| `aws_rds_tenant_database.this["<label>"]` | For each entry, only Oracle | `oracle.tenant_databases` |
| `terraform_data.created` | Always, nothing in AWS | Remembers the first `encryption` |
| `aws_db_instance.replica["<label>"]` | For each entry | `replicas` |
| `aws_db_instance_automated_backups_replication.this[0]` | With `backup_copy` | `backup_copy` |
| `aws_db_instance_role_association.this["<feature>"]` | For each entry | `associated_roles` |
| `aws_rds_integration.this["<label>"]` | For each entry | `integrations` |
| `module.proxy[0]` ([`database/rds/proxy`](../proxy/README.md)) | With `proxy` | `proxy` |
| `module.role[0]` ([`security/iam/role`](../../../security/iam/role/README.md)) | With `enhanced_monitoring`, unless you set `role` | `managed_policy_arns`, `permissions_boundary_arn` |
| `module.log_group["<instance>/<type>"]` ([`observability/cloudwatch/log-group`](../../../observability/cloudwatch/log-group/README.md)) | With `logs.create` | `logs` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` | `alarms` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | For each entry | `alerts` |

- **No changed input ever replaces the database.** The module compares it with your inputs, and the plan stops with a clear message, see
  [What never changes](#what-never-changes).
- `depends_on` on the call works, also with `proxy`: nothing is made again. Passing a value, such as `kms_key_arn = module.kms.arn`, is still better: with `depends_on` each change there makes Terraform
  show some values of the log groups, the roles and the alerts of the proxy as "known after apply", although nothing changes.
- **A second database needs another `name`, not only another `instance_name`**, because roles, alarms and alerts are named after `name`.
- The database waits for its log groups and the monitoring role (`depends_on`), because RDS would otherwise make log groups without key and end date.
- After the database come the Oracle tenant databases, then the replicas, then `associated_roles` and `backup_copy`, then `integrations` (`depends_on`), because AWS refuses some of these steps while another one runs. The proxy comes after the replicas, and goes before the database.
- `create_before_destroy` is on for the database, although its name is fixed, so that log groups go away only after the database stops writing. A forced replacement (`terraform apply -replace`) fails with
  "already exists" and deletes nothing. Terraform passes this setting on to everything the database uses, such as your security group.

#### Choosing inputs

| You need | Use |
| --- | --- |
| Production | `db.m8g`, `db.r8g` or another current class, for Oracle, SQL Server and Db2 `db.m7i` or `db.r7i`. `multi_az = true` |
| A test or a small app | `instance_class = "db.t4g.micro"`, `multi_az = false`. The free editions are `sqlserver-ex` and `db2-ce` |
| A test that leaves nothing behind | Also `deletion_protection = false` and `final_snapshot = false` |
| More reads | `replicas`. Apps must use the other address, and what they read can be some seconds old |
| Safety against the loss of a Region | `backup_copy` (cheaper, hours to restore), or a second call with `replica_of` (dearer, minutes) |
| Much and steady disk load | `storage.type = "io2"` with `iops` |
| Many short connections, such as from Lambda | `proxy = {}` and `iam_users`, see [Proxy](#proxy) |
| Files from S3 in PostgreSQL | `associated_roles` with `s3Import` |
| Backup files (`.bak`) of SQL Server | `options` with `SQLSERVER_BACKUP_RESTORE` |
| Login with Active Directory | `domain` |
| Load that changes a lot, or more than 15 replicas | [`database/rds/aurora`](../aurora) |

#### One for many, or one each?

You pay for the server, not for each database on it. Small apps can share one.

| Situation | Better |
| --- | --- |
| Several small apps, tests, internal tools | One server. Make a database and a user for each app with SQL. For Oracle use schemas, or `oracle.tenant_databases` with a `-cdb` engine |
| An app with much load | Its own server, or it slows down the others |
| Apps with different versions, restore times or maintenance windows | One each. An upgrade, a restart and a restore are always for the whole server |
| Data that other teams must never reach | One each, with its own key and security group |

`iam_users` are users of the whole server. What each may do in which database, you set with SQL. A proxy also works for the whole server: one is enough.

#### Engine and version

| `engine` | What it is | Versions | Standard support ends |
| --- | --- | --- | --- |
| `postgres` | PostgreSQL | 15, 16, 17, 18 | February 2028, 2029, 2030 and 2031 |
| `mysql` | MySQL | 8.4, 9.7 | July 2029 and July 2031 |
| `mariadb` | MariaDB | 10.11, 11.4, 11.8, 12.3 | February 2028, May 2029, June 2028 and June 2029 |
| `oracle-ee` | Oracle Enterprise Edition, classic | 19 | December 2029, then extra support of Oracle |
| `oracle-ee-cdb` | The same as a container database (CDB) | 19, 26 | December 2029 and December 2031 |
| `oracle-se2`, `oracle-se2-cdb` | Oracle Standard Edition 2 | 19 | December 2029 |
| `sqlserver-ee`, `sqlserver-se` | SQL Server Enterprise and Standard | 15.00 (2019), 16.00 (2022), 17.00 (2025) | January 2030, 2033 and 2036 |
| `sqlserver-web` | Web, for public web sites only | 15.00, 16.00 | January 2030 and 2033 |
| `sqlserver-ex` | Express, free and small | 15.00, 16.00, 17.00 | As above |
| `sqlserver-dev-ee`, `sqlserver-dev-se` | Developer, free, never for production | Your own engine version of 15.00 to 17.00, `dev-se` only 17.00 | As above |
| `db2-ae`, `db2-se`, `db2-ce` | Db2 Advanced, Standard and the free Community Edition | 12.1 | The AWS pages name no date |

- **Write only the major version**, such as `18`, `8.4`, `19` or `16.00`. AWS takes its default minor version and installs newer ones in the maintenance window.
  A plan stays empty after that.
- `engine_version` has no default, because the default of AWS differs between Regions and changes over time.
- **These versions are refused, because they end within a year or are over:** PostgreSQL 14 (28 February 2027), MySQL 8.0 (over), MariaDB 10.6 (31 December 2026), Oracle 21 (31 July 2027),
  SQL Server 2017 (12 October 2027) and Db2 11.5 (30 April 2027).
- **Paid extended support is off.** AWS has it for postgres and mysql. At the end of standard support AWS plans the upgrade to the next version by itself, with an outage. If that
  upgrade fails, AWS turns the paid support on. So upgrade in time.

#### Licenses

`license_model` has no default where you have a choice, because it decides what you pay. Where there is only one, the module sends it, and you still need that license.

| Engine | `license_model` | What it means |
| --- | --- | --- |
| `postgres`, `mysql`, `mariadb` | Not used | Free |
| `oracle-ee`, `oracle-ee-cdb` | `bring-your-own-license`, set by the module | You own an Oracle license with support |
| `oracle-se2`, `oracle-se2-cdb` | **Required:** `license-included` or `bring-your-own-license` | In the price of AWS, or your own |
| `sqlserver-ee`, `sqlserver-se` | **Required:** `license-included` or `bring-your-own-media` | In the price of AWS, or your own with your installation files. You cannot go back from your own to the one of AWS |
| `sqlserver-web`, `sqlserver-ex` | `license-included`, set by the module | In the price of AWS. Express is free |
| `sqlserver-dev-ee`, `sqlserver-dev-se` | `bring-your-own-license`, set by the module | Free, for development and tests. Needs your installation files |
| `db2-ae`, `db2-se` | **Required:** `bring-your-own-license` or `marketplace-license` | Your IBM license with `db2.customer_id` and `db2.site_id`, or a subscription in AWS Marketplace, which you accept in the console first |
| `db2-ce` | `bring-your-own-license`, set by the module | Free, but it also needs the two IBM numbers |

- **Replicas need licenses too.** Oracle: `open-read-only` needs Active Data Guard, `mounted` does not. Both need Enterprise Edition. Db2: a `mounted` one counts as two vCPU.
- Some Oracle `options` need a license of their own: `TDE`, `OLS`, and what `SQLT` reads from the Diagnostics and Tuning Pack.

**SQL Server with your own installation files** (`bring-your-own-media` and both Developer Editions) runs only an engine version that you make once for each account and Region. The provider cannot make it:
`aws_rds_custom_db_engine_version` takes only engines that start with `custom-`, and has no field for the list of files. Put the ISO file of Microsoft into your bucket and use the AWS CLI:

```bash
# bring-your-own-media, ee and se: the normal version name. AWS gets the update from Microsoft itself.
aws rds create-custom-db-engine-version --engine sqlserver-ee --engine-version 17.00.4075.5.v1 \
  --database-installation-files-s3-bucket-name <bucket> --database-installation-files-s3-prefix <prefix> \
  --database-installation-files "enu_sql_server_2025_enterprise_core_edition_x64_dvd_1a2b3c4d.iso"

# Developer Edition: a name of your own at the end, and also the file of the update.
aws rds create-custom-db-engine-version --engine sqlserver-dev-ee --engine-version 17.00.4075.5.my-dev-cev \
  --database-installation-files-s3-bucket-name <bucket> --database-installation-files-s3-prefix <prefix> \
  --database-installation-files "SQLServer2025-x64-ENU-EntDev.iso" "SQLServer2025-KB5104822-x64.exe"
```

Wait until it is `available`, then write the full name in `engine_version` and set `updates.auto_minor = false`.

#### What differs by engine

| | `postgres` | `mysql`, `mariadb` | Oracle | SQL Server | Db2 |
| --- | --- | --- | --- | --- | --- |
| Port | 5432 | 3306 | 1521 | 1433 | 50000, and `db2.tls_port` 50443 |
| `database_name` | More than `postgres` | None by default | The SID, default `ORCL`. For `-cdb` the first tenant database | Not possible, use SQL | None by default |
| Password, longest | 128 | 41 | 30, for 26 300, also without `&` and `'` | 128 | 255 |
| Processor | Graviton, Intel, AMD | Graviton, Intel, AMD | Intel, AMD | Intel, AMD | Intel, AMD |
| `multi_az` | Yes | Yes | Yes | Not Express and `dev-se`, Web only 16.00 | Yes |
| `replicas` | 15 | 15 | 5, only Enterprise | 15, only `sqlserver-ee`, one zone, from 4 vCPU | No |
| `replica_of` | Yes | Yes | Only Enterprise | Only `sqlserver-ee` | Yes, from another Region |
| `iam_login` | Yes | Yes | No | No | No |
| `domain` | AWS directory | mysql: AWS directory. mariadb: no | AWS or your own | AWS or your own | AWS or your own |
| `associated_roles` | `s3Import`, `s3Export`, `Lambda` | None | `S3_INTEGRATION`, `EFS_INTEGRATION` | `S3_INTEGRATION` | `S3_INTEGRATION` |
| `integrations` | 15 to 17 | mysql | 19 | No | No |
| `backup_copy` | Yes | Yes | Yes | Yes | Yes |

Inputs of another engine stop the plan. `aws rds describe-orderable-db-instance-options --engine <engine>` shows which classes your Region has.

#### Encrypted connections

| Engine | What the module does | What is left to you |
| --- | --- | --- |
| `postgres`, `mysql`, `mariadb`, SQL Server | Refuses every connection without TLS | Nothing. A **running** SQL Server needs a restart after the move to this module |
| Oracle, default | The option `NATIVE_NETWORK_ENCRYPTION`, set to `REQUIRED` with AES and SHA-2: the server refuses clients without encryption. Clients need no certificate | Old clients without AES or SHA-2 cannot connect |
| Oracle, with the option `SSL` | A **second** port for TLS 1.2, output `tls_port`, 2484 by default. Oracle allows only one of the two kinds | **The module cannot close the port without encryption.** Allow only `tls_port` in your security groups |
| Db2 | Opens only the port for TLS (`db2comm = SSL`) | Use the output `tls_port`, not `port` |

**An Oracle database with `replica_of` is the exception.** AWS makes an option group of its own for a replica in another Region, the provider cannot change it, and AWS does not say if it has this option. Without it, clients that cannot encrypt connect without encryption. Set it once by hand:

```bash
aws rds describe-db-instances --db-instance-identifier <replica> --query 'DBInstances[0].OptionGroupMemberships'
aws rds add-option-to-option-group --option-group-name <group> --apply-immediately --options \
  '[{"OptionName":"NATIVE_NETWORK_ENCRYPTION","OptionSettings":[{"Name":"SQLNET.ENCRYPTION_SERVER","Value":"REQUIRED"},{"Name":"SQLNET.ENCRYPTION_TYPES_SERVER","Value":"AES256,AES192"}]}]'
```

#### Oracle

- **Classic or CDB:** a new database should be a `-cdb` engine: 26 has only this kind. To convert a classic one, use
  `aws rds modify-db-instance --engine oracle-ee-cdb`, without replicas, and then change `engine` here. It never goes back.
- **More than one tenant database:** `oracle.multi_tenant = true`, up to 30 with the first one. It never goes back. For a running CDB also set `updates.immediately = true` and leave everything else as it is.
- `oracle.tenant_databases` makes the other ones. A new `name` renames it, the label and `master_user.name` do not change it: a new label or user means **a new, empty tenant database**, and the old one goes, with a last snapshot
  `<instance name>-<label>-final` while `final_snapshot` is on.
- **`deletion_protection` does not protect tenant databases.** A label that you remove, and `terraform destroy`, delete them, also while the database itself is protected. With `final_snapshot = true`, the default, AWS makes a last snapshot of the whole database first; with `false` the data is gone. Read the plan.
- The first tenant database comes from `database_name` and `master_user`. With `multi_tenant`, AWS refuses a new password there through this module. A raised `master_user.password_version` fails once. After that plans are empty, although the old password still counts. Use `aws rds modify-tenant-database --db-instance-identifier <name> --tenant-db-name <database> --master-user-password ...`.
- With replicas, AWS refuses a new tenant database with an own character set. Add the replicas later: remove them, apply, and add both.
- `S3_INTEGRATION` and `EFS_INTEGRATION` need the option and the role together. The plan stops if one is missing.

#### SQL Server

- `sql_server.collation` is the one of the server. Each database can have its own, with SQL.
- **Parameters:** AWS refuses a parameter with the wrong kind ("dynamic" at once, "static" after a restart). The module sends names with `rds.` as static and all others as dynamic. If AWS answers with
  "cannot use immediate apply method for static parameter", add the name to `sql_server.restart_parameters`.
- `multi_az` needs backups, and port 3343 (TCP and UDP) open inside the security group and in the network ACLs of the VPC.
- `SSRS`, `SSIS` and `SSAS` need `domain`, and SSIS also `parameters = { "clr enabled" = "1" }` and the role `S3_INTEGRATION`.
- **Another edition:** with a snapshot and `restore`, only from Standard to Enterprise, from Web to Standard or Enterprise, and from Express to all three. For the other ways use backup files (`SQLSERVER_BACKUP_RESTORE`).

#### Db2

- The two IBM numbers are parameters. AWS checks them, and may delete databases whose license it cannot verify.
- With your own license, count it in AWS License Manager. AWS asks for that.
- **A larger `size_gb` below 400 GB** can fail: the provider then also sends IOPS, which AWS does not take there. Use `aws rds modify-db-instance --allocated-storage <GB>` and write the same number here. Growing by itself is not affected.
- A replica in the same Region needs its own parameter group when it is made. The provider does not send it, so `replicas` is refused. `replica_of` from another Region works.

#### Options

`options` of Oracle, SQL Server and Db2. The module checks the names, the edition and the settings that must be there. AWS checks the rest in the apply.

| Engine | Options | Needs |
| --- | --- | --- |
| Oracle | `NATIVE_NETWORK_ENCRYPTION` (always on, unless `SSL`), `SSL` | See [Encrypted connections](#encrypted-connections) |
| Oracle | `S3_INTEGRATION`, `EFS_INTEGRATION` | The role in `associated_roles`. EFS: settings `EFS_ID` and `USE_IAM_ROLE` |
| Oracle | `Timezone` | Setting `TIME_ZONE`. **Can never be removed, and its value can never change.** It changes the time of all data |
| Oracle | `TDE` | Enterprise Edition and a license. **Can never be removed.** The disk is encrypted without it |
| Oracle | `OEM` | Only 19. Port 5500 |
| Oracle | `OLS` | Enterprise Edition and a license. **Can never be removed** |
| Oracle | `APEX`, `APEX-DEV`, `JVM`, `SPATIAL`, `SQLT`, `TIMEZONE_FILE_AUTOUPGRADE`, `UTL_MAIL` | `SPATIAL` adds `JVM` by itself |
| SQL Server | `SQLSERVER_BACKUP_RESTORE` | Setting `IAM_ROLE_ARN`: a role that `rds.amazonaws.com` may use and that can reach the bucket |
| SQL Server | `SQLSERVER_AUDIT` | `PUBLISH_TO_CLOUDWATCH = "true"`, or `IAM_ROLE_ARN` and `S3_BUCKET_ARN`. AWS makes the log group `/aws/rds/instance/<name>/sqlaudit` itself |
| SQL Server | `TDE` | `ee` and `se`. AWS does not remove it while a database uses it |
| SQL Server | `MSDTC` | Setting `AUTHENTICATION` (`MUTUAL` needs `domain`, or `NONE`), and `parameters = { "in-doubt xact resolution" = "1" }` (commit) or `"2"` (abort). Port 5000 |
| SQL Server | `SSRS` | `ee` and `se` of 15.00 and 16.00, setting `MAX_MEMORY` (10 to 80 percent), `domain`, no replicas. Port 8443 |
| SQL Server | `SSIS` | `ee` and `se` of 15.00 and 16.00, `domain`, no replicas |
| SQL Server | `SSAS` | `ee` and `se` of 15.00, `domain`, one zone, no replicas. Port 2383 |
| SQL Server | `RESOURCE_GOVERNOR` | `ee`, `se` from 17.00, `dev-ee` from 16.00, `dev-se` |
| SQL Server | `OLEDB_ORACLE`, `ODBC_TERADATA` | `ee` and `se`. `ODBC_TERADATA` needs `version` |
| Db2 | `DB2_AUDIT` | Settings `IAM_ROLE_ARN` and `S3_BUCKET_ARN` |

- An option with a port uses your `security_group_ids`. Allow its port there.
- **Changes of options act at once**, not in the maintenance window.
- Which options a Developer Edition has is not on the AWS pages. The module allows only the ones that every edition has, and the resource governor.
- Left out: `OEM_AGENT`, because its password would be in the state; `STATSPACK`, `OLAP` and `LOCATOR`, because Oracle has ended or replaced them; `PBIRS`, because AWS refuses it while TLS is forced; `XMLDB`, because it is always there.

#### Active Directory

- **AWS Directory Service:** `domain = { directory_id, role_arn }`. The role needs the AWS policy `AmazonRDSDirectoryServiceAccess` and must trust `rds.amazonaws.com` and `directoryservice.rds.amazonaws.com`. In some
  Regions the second name is another one, see [the list](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Concepts.RDS_Fea_Regions_DB-eng.Feature.KerberosAuthentication.html).
- **Your own directory:** `domain = { fqdn, ou, secret_arn, dns_ips }`. With one domain controller write its address twice. The name has at most 64 characters, for SQL Server 47. The secret needs `SELF_MANAGED_ACTIVE_DIRECTORY_USERNAME` and `SELF_MANAGED_ACTIVE_DIRECTORY_PASSWORD`, a KMS key of yours (not `aws/secretsmanager`), and both must
  allow `rds.amazonaws.com`.
- Which versions of mysql have it is not confirmed. AWS lists the Regions for the others.
- **To leave a directory**, remove `domain` and run `aws rds modify-db-instance --db-instance-identifier <name> --domain none`, or `--disable-domain` for your own one. The provider sends an empty value, which is not confirmed to work.

#### Stop it at night

RDS can stop a database for up to 7 days. You then pay only for the disk and the backups. Use [`integration/eventbridge/scheduler`](../../../integration/eventbridge/scheduler/README.md):

```hcl
module "database_hours" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/scheduler?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "database-hours"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  schedules = {
    stop = {
      expression = "cron(0 20 ? * * *)"
      timezone   = "Europe/Berlin"

      target = {
        type      = "universal"
        input     = jsonencode({ DbInstanceIdentifier = module.orders_database.id })
        universal = { service = "rds", action = "stopDBInstance", iam_actions = ["rds:StopDBInstance"], iam_resources = [module.orders_database.arn] }
      }
    }

    start = {
      expression = "cron(0 7 ? * MON-FRI *)"
      timezone   = "Europe/Berlin"

      target = {
        type      = "universal"
        input     = jsonencode({ DbInstanceIdentifier = module.orders_database.id })
        universal = { service = "rds", action = "startDBInstance", iam_actions = ["rds:StartDBInstance"], iam_resources = [module.orders_database.arn] }
      }
    }
  }
}
```

- Stopping every evening also covers the 7 days: AWS starts a database that was stopped for longer, and the next evening stops it again.
- AWS cannot stop a database with replicas or a replica, and not SQL Server with `multi_az`.
- Put backup and maintenance windows into the hours when it runs. **Apply only while it runs**: a change of a stopped database fails.
- The module has no input for this. `aws_rds_instance_state` of the provider reads every state, also `backing-up` and `modifying`, so its plan shows a change during each backup. It also waits for the state `available` before it does something, so it can never
  start a stopped database.

#### Password and login

1. Make the secret with `security/secrets-manager` and **write its value yourself**: the password alone, or JSON such as `{"password": "..."}`.
   It must have a value before the first apply. At least 8 characters, without space, `/`, `"` and `@`. The longest is in [What differs by engine](#what-differs-by-engine).
2. Give its ARN in `master_user.secret_arn`. The role that runs Terraform needs `secretsmanager:GetSecretValue` for every plan, and `kms:Decrypt` on
   the key of the secret.
3. **New password:** write the new value into the secret, raise `master_user.password_version`, apply. AWS changes it at once, without a restart. A new value
   in the secret alone does nothing.

The password is a write-only argument and is not in the plan or state. If somebody changes it in the database, Terraform does not notice.

**Apps should use IAM login**, not the main user. For postgres, mysql and mariadb:

1. Log in once as the main user and make a user for the app:

   ```sql
   -- postgres
   CREATE USER orders_app;
   GRANT rds_iam TO orders_app;

   -- mysql and mariadb
   CREATE USER 'orders_app' IDENTIFIED WITH AWSAuthenticationPlugin AS 'RDS';
   ALTER USER 'orders_app'@'%' REQUIRE SSL;
   ```

2. Set `iam_users = ["orders_app"]` and attach `connect_policy_json` to the role of the app.
3. The app asks AWS for a token with `rds generate-db-auth-token`, valid for 15 minutes, and uses it as the password.

- The policy names each user and the resource ID (`db-...`) of the database and its replicas, never `*`.
- For postgres: a user with `rds_iam` can no longer use a password. Do not give it to the main user.
- IAM login needs 300 to 1000 MiB of memory. On a small `db.t` instance leave room for it.
- The login works only with the address of AWS, not with an own DNS name.

#### Storage

| Type | Size | IOPS | Throughput |
| --- | --- | --- | --- |
| `gp3` below 400 GB, Oracle below 200 GB | 20 GB and more | Always 3000 | Always 125 MiB/s |
| `gp3` above that | To 65,536 GB | 12,000 free, up to 64,000, at most 500 for each GB | 500 MiB/s free, up to 4000, at most a quarter of the IOPS |
| `gp3` for SQL Server | 20 to 16,384 GB | 3000 free, up to 80,000, 0.5 to 500 for each GB | 125 MiB/s free, up to 2000, at most a quarter of the IOPS |
| `io2` | 100 to 65,536 GB | 1000 to 256,000 (Oracle below 200 GB to 199,000), 0.5 to 1000 for each GB | Comes with the IOPS |
| `io1` | 100 to 65,536 GB, SQL Server to 16,384 | 1000 to 256,000 (below 400 GB to 19,950, Oracle below 200 GB to 9950, SQL Server to 64,000), 0.5 to 50 for each GB, SQL Server from 1 | Comes with the IOPS |

- **The disk grows by itself** when less than 10 percent is free for 5 minutes, up to `max_size_gb`. By default this is twice `size_gb`.
- **After it has grown, a plan stays empty**, and `size_gb` may stay as it is. Only a `size_gb` above the real size does something.
- **A disk never gets smaller.** AWS refuses a `max_size_gb` below the real size, and with `max_size_gb = 0` a smaller `size_gb`. Nothing is lost: raise the number.
- AWS allows four changes of the disk in 24 hours, each by at least 10 percent.
- For mysql and mariadb above 32,000 IOPS, AWS raises the throughput too. The module sends `iops / 64`, which fits the example of AWS. The exact rule is not documented.
- `io2` is not in the China Regions.
- **SQL Server:** the AWS pages do not agree. One says 65,536 GB for `gp3` and 20 GB for `io1` and `io2`, others say 16,384 and 100. The module takes the safe numbers. Above 6000 GB (also as `max_size_gb`) you must set `iops`.
- More disks for Oracle and SQL Server (`additional_storage_volumes`) are not covered.
- A dedicated log volume is for postgres, mysql and mariadb. It has 1,024 GiB and is worth it from about 5 TB, says AWS. Turning it on needs a restart. The AWS page names MySQL 8.0 and 8.4.3 or higher and PostgreSQL 13 to 15,
  but not MySQL 9.7 and PostgreSQL 16 to 18. Whether these work is not confirmed.
- Replicas get the same disk.

#### Parameters

- `parameters` takes the names and units of AWS, for example `work_mem` in KB.
- **These change at once** (SQL Server: see [above](#sql-server)), all others wait for a restart, also if AWS could change them at once:
  - All: the TLS parameters, except those of Db2. Db2: the IBM numbers
  - PostgreSQL: `checkpoint_timeout`, `default_statistics_target`, `effective_cache_size`, `idle_in_transaction_session_timeout`, `lock_timeout`, `log_autovacuum_min_duration`,
    `log_connections`, `log_disconnections`, `log_lock_waits`, `log_min_duration_statement`, `log_statement`, `log_temp_files`, `maintenance_work_mem`, `max_wal_size`, `random_page_cost`,
    `statement_timeout`, `work_mem`
  - MySQL and MariaDB: `general_log`, `innodb_lock_wait_timeout`, `innodb_print_all_deadlocks`, `interactive_timeout`, `log_output`, `long_query_time`, `max_allowed_packet`, `slow_query_log`, `wait_timeout`
- **Nothing restarts the database for you**: `aws rds reboot-db-instance --db-instance-identifier <name>`. In a new database everything counts from the start.
- `rds.force_ssl` (postgres, SQL Server) and `require_secure_transport` (mysql, mariadb) are always 1, and Db2 always has `db2comm = SSL`. They cannot be changed.
- `lower_case_table_names` of mysql works only for a new database. A later change stops the database.
- A wrong value for memory or connections can keep the database from starting. Try it on a copy first, see [Restore](#restore).

#### Replicas

| | `replicas` | `replica_of` |
| --- | --- | --- |
| Where | Same Region | Mostly another Region |
| Made by | The same call as the source | A call of its own, with the provider of the other Region |
| Gets | The settings, key and disk of the source | Its own settings, key, network and parameters. Oracle and SQL Server: an option group that AWS makes, so no `options` |
| Needs | Backups on the source | Backups on the source, and `storage.size_gb` of at least its size |

- **Oracle and Db2** need `replica_mode`: `open-read-only`, or `mounted`, which is only a standby that nobody can log in to.
- AWS has no common address for all replicas: use `replica_endpoints`.
- A replica has the users and passwords of its source. For Db2 this is not true for the main user: set its password with `aws rds modify-db-instance --master-user-password`. A replica takes no `master_user`, `database_name`, `license_model` or `restore`. `engine` and `engine_version` must be the same as
  in the source; the module uses them for the parameter group.
- **Before you remove a replica**, set its `deletion_protection = false` and apply.
- The provider prints the warning that `allocated_storage` was ignored when it makes a replica. That is fine: AWS takes the size of the source first.
- AWS allows no change of the disk of a replica in its first 6 hours, says the code of the provider.

**Make an own database out of a `replica_of`**, for example when the first Region is down:

1. Remove `replica_of`. Set `master_user` with the **same name** as in the source, and a secret in this Region. Set `license_model` where the engine needs it.
2. Apply. AWS restarts the database, and it takes writes. This cannot be undone.
3. Point the apps to the new `endpoint`. Later make a new replica in the first Region, in a new call.

If somebody promoted it by hand in the console, the next apply fails with "cannot elect new source database for replication". Remove `replica_of` then too. A replica in `replicas` that was promoted by hand must be taken
out of the state: `terraform state rm`.

#### Backups

- Automatic backups are on. You can go back to any second in `backup_retention_days`, up to about 5 minutes ago.
- `backup_copy` keeps the same in another Region, with a KMS key there. Not every pair of Regions works, see
  [the list](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_ReplicateBackups.html). A change of the key, Region or days starts a new copy. AWS keeps the old one until its days are over.
- **When you delete the database** with `final_snapshot = true`, AWS makes the snapshot `<instance name>-final` and keeps the automatic backups for their days.
- **If you make a database with the same name again and delete it too**, the snapshot exists already and AWS refuses. Nothing is lost. Delete or copy the old
  snapshot first.
- AWS keeps copies in the other Region also when the database is deleted.
- **All engines except postgres:** the option group stays in AWS after a delete with `final_snapshot = true` and after a major upgrade, because the backups still use it and AWS refuses to delete it. It costs nothing. Delete
  it by hand when the snapshots are gone: `aws rds delete-option-group`.

#### Restore

A restore always makes a **new** database. Use a new `name`, check the data, then point the apps to it.

| From | Field |
| --- | --- |
| A running database in this Region | `source_instance`, with `time` or the newest state |
| A deleted database, or one with a new name | `source_resource_id` |
| The copy in another Region | `automated_backup_arn`: the output `backup_copy_arn`, in a call with the provider of that Region |
| A snapshot | `snapshot_id`, its name or ARN |

- **`storage.size_gb` must be at least the size of the source**, and equal or at least 10 percent more.
- **`license_model`** can be another one, but not from `bring-your-own-media` to `license-included`.
- **Options that can never be removed, `TDE`, `OLS` and `Timezone`,** must be in `options` again, or AWS refuses the restore.
- **Oracle with more tenant databases:** set `oracle.multi_tenant = true` and leave out `master_user`: AWS refuses a password for the whole database there. For a new password restore a single-tenant backup first, and convert it later. The databases come with the backup, but Terraform does not know them: import them, or manage them by hand.
- **`engine_version` must be the major version of the source.** Upgrade in a second step.
- **`encryption` and `kms_key_arn` must be the ones of the source.** The provider cannot send another key. To change it, copy the snapshot with the new key and restore the copy. A snapshot of
  another account must be copied first for the same reason.
- **The module checks key, user and version after AWS made the database.** If the apply stops there, correct the input: the database is fine. One case is not noticed: a source with your key, and
  `encryption = "aws_key"`.
- **Apply twice.** The provider sends some settings only with the second apply: for `snapshot_id` the certificate and the mode of `insights`, for the others also `engine_version`, backups, windows,
  `insights` and the size of the disk.
- With `master_user` the password of your secret is set, except for `multi_tenant`. Its `name` must be the one of the source. Without it the old password stays.
- `restore` may stay in the code or go away later. For a running database it does nothing, also when you change it.

#### What never changes

These inputs belong to the data. A change could only mean a new, empty database, so **the plan stops** and nothing happens, also when you change several at once:

| Input | To change it |
| --- | --- |
| `application`, `environment`, `name`, `instance_name` | [Rename it](#rename) with the AWS CLI first. Or keep the old name with `instance_name` |
| `engine` | New database, and move the data, for example with AWS DMS. SQL Server: another edition with `restore`. Oracle: [to a CDB](#oracle) with the AWS CLI first |
| `encryption`, `kms_key_arn` | Make a snapshot, `aws rds copy-db-snapshot --kms-key-id <new key>`, and `restore` it with a new `name` |
| `master_user.name`, `database_name` | Make more users and databases with SQL |
| `oracle.character_set`, `sql_server.collation`, `time_zone` | New database, and move the data. For a `-cdb` engine the plan may not notice a changed character set, because AWS can answer with the one of the container. The change then does nothing |
| `oracle.multi_tenant = false` | Not possible |
| Taking `TDE`, `OLS` or `Timezone` out of `options`, or another `TIME_ZONE` | Not possible. The plan does not stop it, but AWS refuses it, and every apply fails until the option is back |
| `availability_zone` | Leave it out, or restore into another zone |
| A higher `engine_version` without `updates.allow_major` | See [Upgrades](#upgrades) |

AWS or the provider refuse these in the apply, and the database stays as it is: a smaller disk, a lower major version, another source in `replica_of`.

#### Rename

Terraform cannot do this well: the new name waits for the maintenance window, and log groups, alarms and alerts would change at once.

1. With `integrations`, remove them first: AWS refuses a new name.
2. `aws rds modify-db-instance --db-instance-identifier <old> --new-db-instance-identifier <new> --apply-immediately`. The database restarts and has a new address. Do the same for each
   entry in `replicas`: `<old>-<label>` to `<new>-<label>`.
3. Set the same new name in the inputs and apply. The database stays. The parameter group, log groups, alarms and alerts are new. The subnet group keeps its first name.
4. Restart the database once, for the new parameter group.

This way is not tested against AWS.

#### Lifecycle and recreation

| Change | What happens |
| --- | --- |
| `application`, `environment`, `name`, `instance_name` | The plan stops, see [Rename](#rename) |
| `instance_class` | Some minutes of outage, shorter with `multi_az` |
| `engine_version` | Outage, see [Upgrades](#upgrades) |
| `multi_az`, `iam_login`, `storage`, `logs`, `insights`, `enhanced_monitoring`, `tags` | In place, without an outage |
| mysql, mariadb: the log type `audit` | **At once, not in the maintenance window.** Turning it on might stop the database for a moment. Turning it off **restarts it** |
| `options` | **At once.** Some restart the database |
| `license_model` | In place |
| `oracle.tenant_databases`: label, `master_user.name`, character sets | **New, empty tenant database** |
| `db2.tls_port` | After a restart by you |
| `port` | Restart **at once**, also without `updates.immediately` |
| `ca_certificate` | In place. AWS may restart the database |
| `public_access`, `security_group_ids` | In place |
| `subnet_ids` of the same VPC | In place. AWS refuses to remove a subnet in use. **With `proxy` and no `proxy.subnet_ids`: also a new proxy**, and apps cannot connect through it for some minutes |
| `subnet_ids` of another VPC | Not with this module. Restore into the new VPC |
| `parameters` | In place, static ones after a restart by you |
| `replicas`: `availability_zone` | **New replica**, with the same address, after its protection is off |
| `backup_copy` | New copy, the database stays |
| `integrations`: `target_arn` | New integration, which loads all data again |
| `backup_retention_days = 0` | **AWS deletes all automatic backups** |

- **Changes wait for the maintenance window** by default. Until then each plan shows them again. `updates.immediately = true` makes them at once.
- **After a failed first apply** the database can be marked as tainted, and the next one says "already exists". Run
  `terraform untaint 'module.<call>.aws_db_instance.this'` and apply again.

#### Upgrades

| Upgrade | What to do |
| --- | --- |
| Minor version | Nothing: AWS does it in the maintenance window (`updates.auto_minor`) |
| Major version | `updates = { allow_major = true, immediately = true }` and the new `engine_version`. It stops the database: about 10 minutes for mysql, says AWS, and longer for large ones |

1. Try it first on a copy with `restore`. Read the notes of AWS for [PostgreSQL](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_UpgradeDBInstance.PostgreSQL.html)
   [MySQL](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_UpgradeDBInstance.MySQL.html), [Oracle](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_UpgradeDBInstance.Oracle.html)
   or [SQL Server](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_UpgradeDBInstance.SQLServer.html).
2. Apply. The module makes the parameter group of the new version. `parameters` that no longer exist make the apply fail before the upgrade.
3. Take `allow_major` out again. There is no way back, except a restore.

- **Replicas:** AWS upgrades replicas in the same Region together with the source for Oracle, SQL Server and major versions of postgres. For mysql and mariadb, and for a chosen minor version of postgres, they must go first, which Terraform cannot do:
  remove `replicas`, upgrade, add them again. The plan stops otherwise. A `replica_of` must have at least the version of its source: upgrade it first.
- **Integrations** must be removed first for postgres.
- **With `auto_minor = false`, AWS still upgrades** when the minor version reaches its end. The next plan then wants to go back, and AWS refuses. Raise `engine_version` to the version that runs.
- mysql, mariadb, Oracle, SQL Server and Db2 with `final_snapshot = false`: old automatic backups can keep the old option group in use. The apply then ends with "in use" after 15 minutes, although the upgrade is done. Apply again when these backups are gone.

**With less downtime (blue/green), by hand, only for postgres, mysql and mariadb.** AWS makes a copy, you change it, and then the names are swapped, usually in less than a minute. The module does not offer it, because the provider deletes the old
database and its backups right after the swap, whatever `deletion_protection` and `final_snapshot` say. **This way is not tested:**

1. Read [the limits](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/blue-green-deployments-considerations.html). postgres needs `"rds.logical_replication" = "1"` and a restart for a major version. Remove `integrations` first.
2. Make a parameter group for the new version, and the copy:

   ```bash
   aws rds create-blue-green-deployment --blue-green-deployment-name <name> --source <arn of the database> \
     --target-engine-version <version> --target-db-parameter-group-name <group>
   ```

   For mysql leave out the version, because the database has an own option group, and upgrade the copy after it is made.
3. Test the copy, then `aws rds switchover-blue-green-deployment --blue-green-deployment-identifier <id>`. The old database is now `<name>-old1`, and the plan stops, because Terraform still follows it.
4. Let Terraform follow the new one, set the new `engine_version`, and apply. `connect_policy_json` gets the new `resource_id`: until then IAM login fails.

   ```bash
   terraform state rm 'module.<call>.aws_db_instance.this'
   terraform import 'module.<call>.aws_db_instance.this' <name>
   ```

5. The new database has no backups from before the copy. Keep the old one as long as you may need to go back, then delete it by hand.

#### Proxy

`proxy = {}` puts an RDS Proxy in front of the database: a pool of open connections that many clients share. It logs in to the database with IAM as the
users in `iam_users`, so there is no password. Give the app the output `proxy.endpoint`, and its role `proxy.user_connect_policy_json["<user>"]`.

| It helps with | It does not help with |
| --- | --- |
| Many short connections, such as from Lambda | A few apps that keep their own connections open |
| More clients than the database can take | Sessions with `SET`, temporary tables or locks: they hold a connection for themselves |
| Shorter errors when `multi_az` changes to the other zone | Reads on `replicas`: the proxy goes only to the database that takes writes |

- **It costs money every hour, also without traffic**, for each vCPU of the instance.
- **Security groups:** the proxy uses those of the database, if you set none. Then this group needs a rule in and a rule out for itself, on the port of
  the database, and a rule in from the app on `proxy.port`. An own group for the proxy is clearer, see the complete example.
- **New subnets mean a new proxy**, with an outage of some minutes. To change only those of the database, first set `proxy.subnet_ids` to the old ones.
- `proxy.port` is always 5432, 3306 or 1433, also when the database has another `port`.
- **Passwords:** `proxy.secrets` for users that have one. The secret needs the keys `username` and `password`. `proxy.role`, `managed_policy_arns` and
  `permissions_boundary_arn` are only for the role of the proxy, not for the one of Enhanced Monitoring.
- **SQL Server works only with `proxy.secrets`**, because AWS has no IAM login to the database there. Apps still log in to the proxy with IAM. Users of Active Directory cannot use the proxy.
- **Restore:** a restored database needs its own proxy, and its address is new. The users come with the data.
- **Order:** the proxy is made after the database and its replicas, and deleted before them. Turning it off or on does not touch the database.
- The proxy has the name of the database, or `proxy.name`. A new name also gives a new address.
- The log group `/aws/rds/proxy/<name>` uses the key of this module, so the key policy must allow it.

| Case | Proxy |
| --- | --- |
| postgres 15 to 18, mysql 8.4 and 9.7, mariadb 10.11 to 12.3 | Yes, every minor version. Not with `read_only = 1` in the `parameters` of mysql and mariadb |
| SQL Server 15.00 and 16.00, editions `ee`, `se`, `web`, `ex` | Yes, with `secrets` |
| SQL Server 17.00 | No. **Remove `proxy` before you upgrade to it** |
| Developer Editions of SQL Server | Not confirmed by AWS, so refused |
| Oracle, Db2 | No |
| A database with `replica_of` | No. Add it after you have made an own database out of the replica |

The plan stops where the table says no. Some Regions have no proxy, or not in every zone. All fields are explained in [`database/rds/proxy`](../proxy/README.md).
Its `endpoints` and `network_type` do not exist here, and Terraform ignores them without a message.
**Use that module by itself** for a second proxy, for a database made elsewhere, for IPv6, or when another team owns the proxy.

#### Zero-ETL integrations

- **postgres** 15, 16 and 17, at least 15.11, 16.7 or 17.3: only to Redshift, and `data_filter` is required.
- **Oracle** 19: only to Redshift, `data_filter` is required (`include: <database>.<schema>.<table>`, in the capitals of Oracle), and no parameter is needed.
- **mysql**: to Redshift or a SageMaker lakehouse (Glue catalog), `data_filter` is optional. Not every Region has the lakehouse.
- The module sets the parameters that AWS asks for, and refuses other values in `parameters`. Only `max_replication_slots` and `max_wal_senders` may be higher. **A new database can have the integration in the first apply.** For a running one:
  1. Set the parameters yourself in `parameters` and apply: `binlog_format = "ROW"` and `binlog_row_image = "full"` for mysql. For postgres `"rds.logical_replication" = "1"`,
     `"rds.replica_identity_full" = "1"`, `max_replication_slots = "20"`, `max_wal_senders = "20"`, `session_replication_role = "origin"`, `wal_sender_timeout = "60000"`.
  2. Restart the database.
  3. Add the integration.
- AWS cannot make two integrations of one database at the same time. Add the second one in an apply of its own.
- The Redshift side must allow the database as a source, and have case-sensitive names on. Same Region only.
- With postgres, a target that does not read lets the disk grow. Watch `free_storage`.
- Remove integrations before you delete the database.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Connect the networks, with `network/vpc-peering` or `network/transit-gateway/hub`, and allow the port. For IAM login make a role in this account with `connect_policy_json` that the other account may assume |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. An engine version with your own media must be made there too |
| Copy it to other Regions | `backup_copy` for the backups, or a second call with `replica_of` for a running copy. Both need a KMS key in the other Region. The complete example has both |

- A database in another account comes from a snapshot: share it, copy it there with a key of that account, and use `restore`.
- The provider can make no replica in another account.

#### Move from 3.1.0

This module replaces `database/rds/postgres`. Your data stays when you follow these steps. They are not tested against AWS: make a snapshot first.

1. **Write the inputs like the running database.** The plan or the apply stops if one of the first four is wrong, and the database stays:

   | 3.1.0 | Now |
   | --- | --- |
   | `kms_key_id` | `kms_key_arn` |
   | `credential.username` | `master_user.name`. Put the same password into a secret of yours |
   | Always postgres, `engine_version` | `engine = "postgres"`, and `engine_version` with **only the major version** |
   | `storage` (20 GB, up to 1000) | `storage = { size_gb = ..., max_size_gb = 1000 }`. `allocated_storage`, `storage_throughput` are now `size_gb`, `throughput` |
   | No `name` | `instance_name = "<application>-<environment>"` |
   | `vpc_id`, `allowed_cidr_blocks`, `egress_cidr_blocks` | `security_group_ids`, step 2 |
   | `enable_automated_backup_replication` (on by default), provider `aws.replica` | `backup_copy`, with the same Region, key and days. Remove `aws.replica` from the call |
   | `backup_retention_period`, `multi_az`, `monitoring_interval`, `performance_insights_retention_period` | `backup_retention_days`, `multi_az`, `enhanced_monitoring`, `insights` (`standard` has 7 days, `advanced` 465) |
   | `parameters` as a list | A map of name and value |

2. **Keep the security group**: 3.1.0 made one, and this module makes none. Move it out of the module and use its ID:

   ```bash
   terraform state mv 'module.db.aws_security_group.this' 'aws_security_group.database'
   ```

3. **Keep the log groups**, if you use `logs`:

   ```bash
   terraform state mv 'module.db.aws_cloudwatch_log_group.this["postgresql"]' \
     'module.db.module.log_group["<instance name>/postgresql"].aws_cloudwatch_log_group.this'
   ```

4. Plan. `aws_db_instance.this`, `aws_db_subnet_group.this` and the backup copy keep their address and must **not** be replaced. The parameter group gets a new name: restart the database once
   after the apply. The monitoring role is new. Metric filters and saved queries go away.
5. Turn off paid extended support by hand, see [What this module cannot set](#what-this-module-cannot-set).

If the database runs PostgreSQL 14 or older, upgrade it with the old module first.

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_db_instance` | `identifier` | `application`, `environment`, `name`, or `instance_name` |
| | `engine`, `engine_version`, `license_model`, `instance_class`, `port`, `multi_az`, `availability_zone`, `deletion_protection`, `backup_window`, `maintenance_window` | Same name |
| | `db_name`, `username`, `password_wo`, `password_wo_version` | `database_name`, `master_user` |
| | `allocated_storage`, `max_allocated_storage`, `storage_type`, `iops`, `storage_throughput`, `dedicated_log_volume` | `storage` |
| | `storage_encrypted`, `kms_key_id` | Always on, `encryption` and `kms_key_arn` |
| | `db_subnet_group_name`, `vpc_security_group_ids`, `publicly_accessible`, `network_type` | `subnet_ids`, `security_group_ids`, `public_access`, always `IPV4` |
| | `parameter_group_name`, `option_group_name` | The groups of the module |
| | `ca_cert_identifier`, `iam_database_authentication_enabled` | `ca_certificate`, `iam_login` |
| | `backup_retention_period`, `copy_tags_to_snapshot` | `backup_retention_days`, always on |
| | `skip_final_snapshot`, `final_snapshot_identifier`, `delete_automated_backups` | `final_snapshot` |
| | `apply_immediately`, `auto_minor_version_upgrade`, `allow_major_version_upgrade` | `updates` |
| | `engine_lifecycle_support` | Always off, only for a new postgres or mysql database |
| | `replicate_source_db`, `replica_mode` | `replica_of`, `replicas` |
| | `character_set_name`, `nchar_character_set_name`, `timezone`, `multi_tenant` | `oracle`, `sql_server`, `db2` |
| | `domain`, `domain_iam_role_name`, `domain_fqdn`, `domain_ou`, `domain_auth_secret_arn`, `domain_dns_ips` | `domain` |
| | `snapshot_identifier`, `restore_to_point_in_time` | `restore` |
| | `database_insights_mode`, `performance_insights_enabled`, `performance_insights_kms_key_id`, `performance_insights_retention_period` | `insights`, `kms_key_arn` |
| | `monitoring_interval`, `monitoring_role_arn` | `enhanced_monitoring`, `role` |
| | `enabled_cloudwatch_logs_exports` | `logs` |
| | `password`, `manage_master_user_password`, `master_user_secret_kms_key_id` | Not used: the password would be in the state, or AWS would make a secret |
| | `custom_iam_instance_profile`, `customer_owned_ip_enabled`, `backup_target`, `blue_green_update`, `replicate_source_db_cluster`, `s3_import`, `identifier_prefix`, `upgrade_storage_config`, `warning_event_categories`, `timeouts` | Not used, see [Not covered](#not-covered) |
| `aws_db_subnet_group` | `name`, `description`, `subnet_ids` | `<instance name>-sng`, a fixed text, `subnet_ids` |
| `aws_db_parameter_group` | `name`, `family`, `description`, `parameter` | From `engine` and `engine_version`, a fixed text, `parameters`, `db2` |
| `aws_db_option_group` | `name_prefix`, `skip_destroy`, `engine_name`, `major_engine_version`, `option_group_description`, `option` | From `engine`, `engine_version`, `final_snapshot`, `logs` and `options` |
| | `option.db_security_group_memberships` | Not used: from the time before VPC |
| `aws_rds_tenant_database` | `tenant_db_name`, `master_username`, `master_user_password_wo`, `master_user_password_wo_version`, `character_set_name`, `nchar_character_set_name`, `skip_final_snapshot`, `final_snapshot_identifier`, `db_instance_identifier` | `oracle.tenant_databases`, `final_snapshot`, the database |
| | `master_user_password`, `manage_master_user_password`, `master_user_secret_kms_key_id`, `timeouts` | Not used: the password would be in the state, or AWS would make a secret |
| `aws_db_instance_automated_backups_replication` | `region`, `kms_key_id`, `retention_period`, `source_db_instance_arn` | `backup_copy`, the database |
| | `pre_signed_url` | Not needed: the provider makes it |
| `aws_db_instance_role_association` | `feature_name`, `role_arn`, `db_instance_identifier` | `associated_roles`, the database |
| `aws_rds_integration` | `integration_name`, `target_arn`, `data_filter`, `source_arn`, `kms_key_id` | `integrations`, the database, `kms_key_arn` |
| | `additional_encryption_context` | Not used: AWS adds its own, and it cannot change later |
| All | `tags` | `tags` plus the governance tags |
| All others | `name_prefix`, `skip_destroy`, `region` | Not used: names are fixed, nothing stays behind, the Region is the one of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| RDS Custom (`custom-oracle-*`, `custom-sqlserver-*`), with access to the server | AWS ends RDS Custom for Oracle on 31 March 2027. RDS Custom for SQL Server is another service: you run a part of it, and it needs an own instance profile and engine versions |
| Outposts | Other hardware, rules and networks |
| Power BI Report Server of SQL Server 2025 (`PBIRS`) | AWS refuses it while TLS is forced, and this module always forces TLS |
| Making an engine version (`aws_rds_custom_db_engine_version`) | It works only for RDS Custom, see [Licenses](#licenses) |
| Stopping with `aws_rds_instance_state` | See [Stop it at night](#stop-it-at-night) |
| Oracle, SQL Server: more disks (`additional_storage_volumes`) | Not in the provider |
| Db2 `replicas` in the same Region | See [Db2](#db2) |
| Multi-AZ DB cluster with three nodes (`aws_rds_cluster`) | Another resource. For readers and fast failover use `database/rds/aurora` |
| Older versions, and paid extended support | They cost extra money and get fewer fixes. Upgrade in time |
| The mysql option `MEMCACHED` | Ended with MySQL 8.4. It also has no login. `MARIADB_AUDIT_PLUGIN` is the only option left, see `logs` |
| Disk types `gp2` and `standard` | `gp3` is newer. AWS has ended `standard` |
| Bedrock integration of Oracle, `processor_features`, and AWS License Manager | Set up in SQL, not in the provider, or a service of its own |
| Import from Percona files (`s3_import`) | The provider documents only MySQL 5.6. Use a restore or AWS DMS |
| Manual snapshots and their copies, export to S3, stop and start | Single actions: `aws rds create-db-snapshot`, `copy-db-snapshot`, `start-export-task`, `stop-db-instance` |
| Database Activity Streams for Oracle and SQL Server | The provider has it only for Aurora: `aws rds start-activity-stream` |
| Event subscriptions of RDS (`aws_db_event_subscription`) | `alerts` does the same with EventBridge, with your encrypted topic |
| IPv6 (`network_type = "DUAL"`) | Niche. Apps in the VPC reach IPv4 |
| Blue/green updates (`blue_green_update`) | The provider deletes the old database and its backups right after the swap. By hand: see [Upgrades](#upgrades) |
| `upgrade_storage_config` | Only for old disks: a single action on a replica |
| A default CA for the whole account (`aws_rds_certificate`) | Choose it for each database with `ca_certificate` |

#### What this module cannot set

The Terraform provider has no working argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Extended support of a **running** database (the provider sends it only for a new one). Every plan warns you | `aws rds modify-db-instance --db-instance-identifier <name> --engine-lifecycle-support open-source-rds-extended-support-disabled` | Do it once for a database that you moved here or promoted |
| KMS key in a restore (`KmsKeyId`) | Copy the snapshot with the new key first | See [Restore](#restore) |
| An engine version from your own SQL Server files | `aws rds create-custom-db-engine-version`, see [Licenses](#licenses) | Only for `bring-your-own-media` and Developer Edition |
| Oracle with `replica_of`: forced encryption | `aws rds add-option-to-option-group`, see [Encrypted connections](#encrypted-connections) | **Do it once, right after the replica is made** |
| Oracle: no port without encryption next to the option `SSL` | Not possible at AWS | Keep the default `NATIVE_NETWORK_ENCRYPTION`, or allow only `tls_port` |
| Oracle: a new password of the first tenant database with `multi_tenant` | `aws rds modify-tenant-database` | |
| Leaving a directory | `aws rds modify-db-instance --domain none` | |
| Processor cores and threads (`ProcessorFeatures`) of Oracle and SQL Server, which can lower license costs | `aws rds modify-db-instance --processor-features` | |
| Main user with IAM login (`MasterUserAuthenticationType`, postgres) | `aws rds create-db-instance --master-user-authentication-type iam-db-auth` | Keep the password in your secret for emergencies |
| Capacity reservation (`DBCapacityReservationIdentifier`) | AWS CLI, when you make the database | Only if you must be sure to get a certain size |
| Restart after a static parameter | `aws rds reboot-db-instance` | In a quiet hour |
| Hours to keep the binary log of mysql and mariadb | SQL: `CALL mysql.rds_set_configuration('binlog retention hours', 24)` | Only for tools that read it. An integration sets 1 hour itself |

#### What Terraform does not show

- Users, rights, tables and extensions in the database. They are made with SQL.
- Changes that wait for the maintenance window or a restart: `aws rds describe-db-instances`, field `PendingModifiedValues`, and `ParameterApplyStatus`.
- A new password that somebody set by hand.
- A stopped backup copy that AWS still keeps.

#### What can fail

| What | How you notice it | What to do |
| --- | --- | --- |
| The app cannot connect | Timeout | Allow the port in both security groups |
| `no pg_hba.conf entry ... SSL off`, or MySQL error 3159 | Error in the app | Turn on TLS in the client. The certificates are [here](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/UsingWithRDS.SSL.html) |
| `PAM authentication failed` or access denied with a token | Error in the app, log type `iam-db-auth-error` | Look at `iam_users`, the SQL user, and if `resource_id` changed |
| The secret has no value | The plan or apply fails with `ResourceNotFoundException` | Write the value first |
| The secret is in another account | `AccessDeniedException` | The policy of the secret and the policy of its own KMS key must allow the role that runs Terraform. `aws/secretsmanager` as the key does not work there. The Region must be the one of the database |
| The plan stops with "The database is ... in AWS, but the inputs give ..." | After a new name, or after a blue/green swap | See [Rename](#rename) and [Upgrades](#upgrades) |
| `The replica ... is no replica any more` | Plan or apply | Somebody promoted it. Take it out of the state and out of `replicas` |
| The disk is full | Alarm `free_storage`, alert `low_storage` | Raise `storage`. A full disk stops the database |
| The KMS key is off or deleted | Alert `availability` and `failure` | Turn the key on **within 7 days** and start the database. A database with replicas is lost at once, except its backups |
| A zone fails | Alert `failover` | With `multi_az` nothing: the address stays, apps connect again. Without it: wait, or restore |
| The version is not in the Region, or the class does not fit | The apply fails | `aws rds describe-orderable-db-instance-options` |
| The first database in the account | Error about `AWSServiceRoleForRDS` | `iam:CreateServiceLinkedRole` for the role that runs Terraform |

#### Quotas

| Quota for each Region | Value | Can be raised |
| --- | --- | --- |
| Databases, with replicas | 40, in Mumbai 20. With the license in the price: 10 for Oracle and 10 for each SQL Server edition | Yes |
| Parameter groups. Each call needs one, two during an upgrade | 50, in Mumbai 20 | Yes |
| Subnet groups. Each call needs one | 50, in Mumbai 20 | Yes |
| Option groups. Each database needs one, except postgres, two during an upgrade, and old ones stay | 20 | Yes |
| Replicas of a database | 15, Oracle 5, Db2 3 | Partly, the module allows 15 and 5 |
| Tenant databases of an Oracle database | 30 | No |
| Roles of a database | 5 | Yes |
| Integrations of a database | 5 | Not known |
| Copies of backups from an account | 20 | Not known |

See [RDS quotas](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_Limits.html). The number of connections depends on the memory of the instance.

### Security & Compliance Guardrails

- **Always encrypted, always encrypted connections.** There is no switch for either. The only exceptions are the Oracle option `SSL` and an Oracle replica in another Region, see [Encrypted connections](#encrypted-connections).
- **No password in the state, plan or outputs.** The module never makes a secret.
- **Never public by default**, and the module opens no port. `public_access = true` gives a public address. Then allow only the addresses that you know.
- **Logs can have your data in them**, in the text of SQL commands. `general` and `slowquery` of mysql and `log_statement` of postgres are the ones to think about.
- `trivy`: the code skips `AWS-0177` (deletion protection) on the database, because the test database of the complete example turns it off.

#### Encryption

| `encryption` | Key |
| --- | --- |
| `customer_key` (default) | Your key in `kms_key_arn` for the disk, backups, replicas, performance data, logs and integrations |
| `aws_key` | The key of AWS for RDS (`aws/rds`). You cannot share its snapshots with another account |

The key policy needs these statements, as the complete example shows. The first one comes with `security/kms`:

| Who | Actions | When |
| --- | --- | --- |
| The role that runs Terraform, through IAM | `kms:CreateGrant`, `kms:DescribeKey`, and `kms:Decrypt` for the secret | Always. RDS works with a grant that it gets when the database is made |
| `logs.<region>.amazonaws.com`, for `/aws/rds/instance/<name>*`, and with `proxy` also `/aws/rds/proxy/<name>` | `kms:Encrypt`, `Decrypt`, `ReEncrypt*`, `GenerateDataKey*`, `DescribeKey` | With `logs` or `proxy` |
| `redshift.amazonaws.com` | `kms:CreateGrant` | With `integrations`. The condition `aws:servicename:id = Redshift` in the example comes from the AWS page, but is not tested |
| `cloudwatch.amazonaws.com`, `events.amazonaws.com` | `kms:Decrypt`, `kms:GenerateDataKey` | On the key of the topic, with `alarms` and `alerts` |
| People who look at Database Insights | `kms:Decrypt`, `kms:GenerateDataKey` | With `insights` |

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | On by default, also for each replica. **Not for Oracle tenant databases**, see [Oracle](#oracle). A changed input can never replace the database |
| Backup and recovery | 7 days by default, to any second. Last snapshot on delete. Copy in another Region with `backup_copy` |
| KMS encryption | Always on, with your key by default |
| Encryption in transit | Forced for every engine, except an Oracle replica in another Region, see [Encrypted connections](#encrypted-connections). TLS 1.2 and 1.3 for postgres and mysql, for postgres 15 only 1.2. Oracle: its own encryption by default |
| Logs | `logs`, off by default, 3 days, with the key. Made before the database, so AWS makes none of them without end |
| Alarms and alerts | `alarms` and `alerts`, off by default |
| IAM | The proxy has a role of its own, see [Proxy](#proxy). One role for enhanced monitoring, only for this database and one log group. `managed_policy_arns`, `permissions_boundary_arn` or an own `role` |
| Public access | Off. `public_access` turns it on |
| High availability | A second copy in another zone by default. `multi_az = false` saves half of the price, and then a failed zone means an outage until AWS has it back or you restore |
| Secrets | Only the ARNs of your secrets. Read at plan and apply, never saved. The secret of `domain` is read only by AWS |
| Cost | Price for each hour and GB. Performance data is free for 7 days. Off by default: replicas, copies, proxy, advanced insights, enhanced monitoring, logs |

There is no `*` in any policy, except for the log streams in the one group.

#### Performance data

- `insights = "standard"` (default) is free: 7 days of load data with single queries. `advanced` costs money and keeps 465 days. `off` turns the single queries off.
- AWS does not offer it for mysql and mariadb on `micro` and `small` instances. `standard` then leaves it out, and `advanced` stops the plan.
- `enhanced_monitoring` shows the processes of the server. All databases of the account write to one group, `RDSOSMetrics`, which AWS makes without your key. Set its retention once by hand.

#### Logs

| Engine | Types | The module also sets |
| --- | --- | --- |
| `postgres` | `postgresql` (default), `upgrade`, `iam-db-auth-error` | Nothing. `log_min_duration_statement` in `parameters` adds slow queries |
| `mysql`, `mariadb` | `error` (default), `slowquery`, `general`, `audit`, `iam-db-auth-error` | `slow_query_log`, `general_log` and `log_output`, and for `audit` the plugin in the option group |
| Oracle | `alert` (default), `audit`, `listener`, `trace` | Nothing. `audit` needs `audit_trail` in `parameters` and rules in SQL |
| SQL Server | `error` (default), `agent` | Nothing. Audits: the option `SQLSERVER_AUDIT` |
| Db2 | `diag.log` (default), `notify.log`, `slowquery` (needs `insights = "advanced"` and a stored procedure, see the AWS page) | Nothing. Audits: the option `DB2_AUDIT` |

- The groups are `/aws/rds/instance/<name>/<type>`. SQL Server writes to `<name>.node1/<type>`, and with `multi_az` also to `<name>.node2/<type>`. The module makes both for every edition that can have `multi_az`, so that the second one is there before and after a change; an empty group costs nothing. Db2 writes to `diagnostic` and `notify`. The module makes the groups with these names.
- SQL Server with `multi_az` also makes the group `<name>/rds-events` by itself, without your key and without an end.
- The audit log has logins, changes of tables and changes of rights by default. For postgres use the extension `pgaudit` with `parameters`.
- Turning `audit` on or off acts at once. Off restarts the database.

#### Alarms

Off by default. `create = true` turns on every alarm with a default, for the database and each replica (`<label>_<key>`). Each one looks at 15 minutes.

| Key | Metric | Fires when | Default |
| --- | --- | --- | --- |
| `cpu` | `CPUUtilization` | Above, in percent | 90 |
| `free_storage` | `FreeStorageSpace` | **Below**, in bytes | 10 percent of `size_gb` |
| `read_latency`, `write_latency` | `ReadLatency`, `WriteLatency` | One of ten disk accesses is slower, in seconds | 0.02 |
| `replica_lag` | `ReplicaLag` | A replica is further behind, in seconds. An idle postgres source shows up to 300. AWS does not measure it for Db2 | 600 |
| `transaction_ids` | `MaximumUsedTransactionIDs` | More used IDs. Only postgres | 1,000,000,000 |
| `surplus_credits` | `CPUSurplusCreditsCharged` | Extra CPU credits cost money. Only `db.t` | 0 |
| `log_storage` | `FreeStorageSpaceLogVolume` | **Below**, in bytes. Only with `dedicated_log_volume` | 10 percent |
| `connections` | `DatabaseConnections` | More connections | Only with a threshold |
| `memory` | `FreeableMemory` | **Below**, in bytes | Only with a threshold |

The thresholds are our choice, AWS gives no numbers.

#### Alerts

- The rule listens to `RDS DB Instance Event` for this database and its replicas only.
- `events` are the categories of the [AWS list](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_Events.Messages.html). `configuration_change`, `low_storage` and `read_replica` have a space in AWS.
- A blue/green swap by hand sends events of its own type, which the rule does not have.

#### Sandbox test

- Needs `us-east-1` and `us-west-2`. It makes up to four small databases and a proxy and runs for about two hours, which costs money.
- It makes a VPC, a security group, two keys and a secret with a random password. The helper [`tests/sandbox/secret`](tests/sandbox/secret) keeps the password out of the state.
- It checks a database with the defaults, an empty second plan, every option on and off, a replica, the copy of the backups, a restore, a proxy on and off, and mysql with the audit log on and off. **Oracle, SQL Server, Db2 and MariaDB are not in it**: they take long and need licenses. Try them yourself first.
- **It does not log in**, and does not test `replica_of`, renames, upgrades, integrations and `associated_roles`. The restore can fail if the first backup is not ready: run it again.
- The two keys are deleted after 7 days. The role `AWSServiceRoleForRDS`, the group `RDSOSMetrics` and the backups in `us-west-2` can stay.

#### AWS references

- [Storage](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_Storage.html), [growing by itself](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_PIOPS.Autoscaling.html), [what each change does](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_ModifyInstance.Settings.html)
- [Oracle](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_Oracle.html), [SQL Server](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_SQLServer.html), [Db2](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_Db2.html), [MariaDB](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_MariaDB.html), licenses of [Oracle](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Oracle.Concepts.Licensing.html), [SQL Server](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/SQLServer.Concepts.General.Licensing.html) and [Db2](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/db2-licensing.html)
- Versions of [MySQL](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/MySQL.Concepts.VersionMgmt.html) and [PostgreSQL](https://docs.aws.amazon.com/AmazonRDS/latest/PostgreSQLReleaseNotes/postgresql-release-calendar.html), [extended support](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/extended-support-overview.html)
- [Replicas](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_ReadRepl.html), [in another Region](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_ReadRepl.XRgn.html), [backups in another Region](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_ReplicateBackups.html), [restore](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_PIT.html)
- [Renaming](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_RenameInstance.html), [option groups](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_WorkingWithOptionGroups.html), [zero-ETL](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/zero-etl.setting-up.html)
- [IAM login](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/UsingWithRDS.IAMDBAuth.html), [KMS](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Overview.Encryption.Keys.html), TLS for [MySQL](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/mysql-ssl-connections.require-ssl.html) and [PostgreSQL](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/PostgreSQL.Concepts.General.SSL.html)
- [Database Insights](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_DatabaseInsights.html), [metrics](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-metrics.html), [mysql audit log](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Appendix.MySQL.Options.AuditPlugin.html)

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments in use was
deprecated in the provider, and all versions in the table above were in standard support.

## Usage Examples

### Minimal Working Example

The secret must exist and have a value.

```hcl
module "orders_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "orders"
  engine             = "postgres"
  engine_version     = "17"
  instance_class     = "db.t4g.medium"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  master_user = {
    name       = "dbadmin"
    secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-orders-db-AbCdEf"
  }
}
```

### Complete Production Example

1. `orders_database` is PostgreSQL with a replica, a copy of the backups, a proxy with its own security group, an import from S3, a feed to Redshift, logs, alarms and alerts.
2. `orders_app_role` is the app. It logs in to the database and to the proxy as the database user `orders_app`, which you make with SQL.
3. `orders_database_oregon` is a running copy in another Region, ready to take over.
4. `orders_test_database` is a copy of the first one at a point in time. Add it later: its source must have a backup of that time.

The secrets, the bucket, the Redshift namespace, the two policies `company-...` and the network of database 3 must exist before. All IDs are placeholders.

These cannot be combined: `replica_of` with `master_user`, `database_name`, `restore`, `backup_copy`, `integrations` or `proxy`; `restore` with `database_name`; `availability_zone` with `multi_az`;
`role` with `managed_policy_arns` or `permissions_boundary_arn`; `oracle`, `sql_server` and `db2` with another engine.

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
  alias  = "oregon"
  region = "us-west-2"
}

locals {
  account_id  = "111122223333"
  region      = "us-east-1"
  copy_region = "us-west-2"
  topic_arn   = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-database-alerts"
  secrets     = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret"
  database    = "arn:aws:rds:${local.region}:${local.account_id}:db:shop-prod-orders"

  log_actions = [
    "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
    "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
  ]
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app      = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" } }
    database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
  }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-app"
  description = "Functions of the orders app"
  vpc_id      = module.vpc.id

  egress = {
    database = { security_group_id = module.database_security_group.id, from_port = 5432 }
    proxy    = { security_group_id = module.proxy_security_group.id, from_port = 5432 }
  }
}

module "proxy_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-proxy"
  description = "RDS Proxy of the orders database"
  vpc_id      = module.vpc.id

  ingress = {
    app = { security_group_id = module.app_security_group.id, from_port = 5432 }
  }

  egress = {
    database = { security_group_id = module.database_security_group.id, from_port = 5432 }
  }
}

module "database_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-database"
  description = "Database of the orders app"
  vpc_id      = module.vpc.id

  ingress = {
    app   = { security_group_id = module.app_security_group.id, from_port = 5432 }
    proxy = { security_group_id = module.proxy_security_group.id, from_port = 5432 }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-database"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions    = local.log_actions
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/rds/*/shop-prod-orders*"]
      }]
    }
  }

  service_principals = {
    alarms = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    redshift = {
      service            = "redshift.amazonaws.com"
      actions            = ["kms:CreateGrant"]
      encryption_context = { "aws:servicename:id" = "Redshift" }
    }
  }
}

module "kms_oregon" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.oregon }

  application = "shop"
  environment = "prod"
  name        = "orders-database"
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "database-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "import_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders-database-import"
  trusted_services = ["rds.amazonaws.com"]

  trust_conditions = {
    "rds.amazonaws.com" = { source_accounts = [local.account_id], source_arns = [local.database] }
  }

  inline_policies = {
    read-files = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Sid      = "ReadFiles"
          Effect   = "Allow"
          Action   = ["s3:GetObject", "s3:ListBucket"]
          Resource = ["arn:aws:s3:::shop-prod-imports", "arn:aws:s3:::shop-prod-imports/*"]
        }]
      })
    }
  }
}

module "orders_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders"
  tags                = { Team = "orders" }
  engine              = "postgres"
  engine_version      = "17"
  instance_class      = "db.r8g.large"
  database_name       = "orders"
  subnet_ids          = module.vpc.subnet_ids["database"]
  security_group_ids  = [module.database_security_group.id]
  multi_az            = true
  public_access       = false
  encryption          = "customer_key"
  kms_key_arn         = module.kms.arn
  deletion_protection = true
  final_snapshot      = true

  master_user = {
    name             = "dbadmin"
    secret_arn       = "${local.secrets}:shop-prod-orders-db-AbCdEf"
    password_version = 1
  }

  storage = {
    size_gb     = 500
    max_size_gb = 2000
    type        = "gp3"
    iops        = 16000
    throughput  = 1000
  }

  iam_login = true
  iam_users = ["orders_app"]

  parameters = {
    log_min_duration_statement = "1000"
    max_connections            = "1000"
    "pg_stat_statements.max"   = "10000"
  }

  replicas = {
    reports = {
      instance_class      = "db.r8g.xlarge"
      multi_az            = false
      availability_zone   = "us-east-1b"
      deletion_protection = true
    }
  }

  backup_retention_days = 14
  backup_window         = "01:00-02:00"
  maintenance_window    = "sun:03:00-sun:04:00"
  backup_copy           = { region = local.copy_region, kms_key_arn = module.kms_oregon.arn, retention_days = 7 }
  updates               = { immediately = false, auto_minor = true, allow_major = false }
  associated_roles      = { s3Import = module.import_role.arn }

  integrations = {
    analytics = {
      target_arn  = "arn:aws:redshift-serverless:${local.region}:${local.account_id}:namespace/11111111-1111-4111-8111-111111111111"
      data_filter = "include: orders.public.*"
    }
  }

  proxy = {
    name                        = "shop-prod-orders"
    iam_users                   = ["orders_app"]
    secrets                     = { reports = { arn = "${local.secrets}:shop-prod-reports-AbCdEf", iam_login = false } }
    subnet_ids                  = module.vpc.subnet_ids["database"]
    security_group_ids          = [module.proxy_security_group.id]
    managed_policy_arns         = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
    permissions_boundary_arn    = "arn:aws:iam::${local.account_id}:policy/company-boundary"
    pool                        = { max_connections_percent = 80, max_idle_connections_percent = 40, borrow_timeout_seconds = 30 }
    idle_client_timeout_seconds = 900
    logs                        = { retention_days = 14 }
    alarms                      = { create = true, sns_topic_arn = module.alerts.arn, thresholds = { pinned = 20 } }
    alerts                      = { problems = { sns_topic_arn = module.alerts.arn } }
  }

  insights                 = "standard"
  enhanced_monitoring      = { interval_seconds = 60 }
  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/company-boundary"
  logs                     = { create = true, types = ["postgresql", "upgrade", "iam-db-auth-error"], retention_days = 7 }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["reports_cpu"]
    thresholds    = { connections = 800, cpu = 80 }
  }

  alerts = {
    team = {
      sns_topic_arn = module.alerts.arn
      events        = ["availability", "deletion", "failover", "failure", "low_storage", "maintenance"]
      enabled       = true
    }
  }
}

module "orders_app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders-app"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"]

  inline_policies = {
    log-in-to-database = { json = module.orders_database.connect_policy_json }
    log-in-to-proxy    = { json = module.orders_database.proxy.user_connect_policy_json["orders_app"] }
  }
}

module "orders_database_oregon" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"
  providers = { aws = aws.oregon }

  application        = "shop"
  environment        = "prod"
  name               = "orders"
  engine             = "postgres"
  engine_version     = "17"
  instance_class     = "db.r8g.large"
  replica_of         = { arn = module.orders_database.arn }
  storage            = { size_gb = 500, max_size_gb = 2000 }
  subnet_ids         = ["subnet-0a1b2c3d4e5f60011", "subnet-0a1b2c3d4e5f60012"]
  security_group_ids = ["sg-0a1b2c3d4e5f60011"]
  kms_key_arn        = module.kms_oregon.arn
}

module "orders_test_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application           = "shop"
  environment           = "staging"
  name                  = "orders-copy"
  engine                = "postgres"
  engine_version        = "17"
  instance_class        = "db.t4g.medium"
  restore               = { source_instance = "shop-prod-orders", time = "2026-12-24T10:00:00Z" }
  storage               = { size_gb = 500 }
  multi_az              = false
  subnet_ids            = module.vpc.subnet_ids["database"]
  security_group_ids    = [module.database_security_group.id]
  kms_key_arn           = module.kms.arn
  backup_retention_days = 2
  deletion_protection   = false
  final_snapshot        = false
}

output "orders_database_endpoints" {
  description = "Give them to the orders app, together with port 5432 and the user orders_app: the database for apps that keep connections open, the proxy for functions."
  value = {
    database = module.orders_database.endpoint
    proxy    = module.orders_database.proxy.endpoint
  }
}
```

#### MySQL

In one zone, with a fast disk, the audit log, an own port and an own role for the monitoring. It is also in `examples/mysql`.

```hcl
module "blog_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application           = "shop"
  environment           = "dev"
  name                  = "blog-and-all-pages-of-the-marketing-team-and-its-partners"
  instance_name         = "shop-dev-blog"
  engine                = "mysql"
  engine_version        = "8.4"
  instance_class        = "db.t4g.medium"
  port                  = 3307
  multi_az              = false
  availability_zone     = "us-east-1a"
  subnet_ids            = ["subnet-0a1b2c3d4e5f60021", "subnet-0a1b2c3d4e5f60022"]
  security_group_ids    = ["sg-0a1b2c3d4e5f60021"]
  encryption            = "aws_key"
  ca_certificate        = "rds-ca-ecc384-g1"
  enhanced_monitoring   = { interval_seconds = 60 }
  role                  = { arn = "arn:aws:iam::111122223333:role/rds-monitoring" }
  backup_retention_days = 3

  master_user = {
    name              = "dbadmin"
    secret_arn        = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-blog-db-AbCdEf"
    secret_version_id = "11111111-1111-4111-8111-111111111111"
  }

  storage = {
    size_gb              = 1000
    max_size_gb          = 0
    type                 = "io2"
    iops                 = 3000
    dedicated_log_volume = true
  }

  logs = {
    create               = true
    types                = ["error", "slowquery", "audit"]
    audit_events         = ["CONNECT", "QUERY_DDL"]
    audit_excluded_users = ["rdsadmin", "monitoring"]
  }
}
```

#### Oracle

Standard Edition 2 with the license of AWS, a second tenant database, files from S3 and the time zone of Berlin. It is also in `examples/oracle`.

```hcl
module "files_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "erp-files"
  description      = "Lets the ERP database read and write files in its bucket."
  trusted_services = ["rds.amazonaws.com"]

  trust_conditions = {
    "rds.amazonaws.com" = {
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:rds:us-east-1:111122223333:db:shop-prod-erp"]
    }
  }

  inline_policies = {
    files = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          { Sid = "ListBucket", Effect = "Allow", Action = "s3:ListBucket", Resource = "arn:aws:s3:::shop-prod-erp-files" },
          { Sid = "UseFiles", Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"], Resource = "arn:aws:s3:::shop-prod-erp-files/*" },
        ]
      })
    }
  }
}

module "erp_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "erp"
  engine             = "oracle-se2-cdb"
  engine_version     = "19"
  license_model      = "license-included"
  instance_class     = "db.r7i.xlarge"
  database_name      = "ERP"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  storage            = { size_gb = 200 }
  logs               = { create = true, types = ["alert", "listener"] }
  associated_roles   = { S3_INTEGRATION = module.files_role.arn }

  master_user = {
    name       = "erpadmin"
    secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-erp-db-AbCdEf"
  }

  options = {
    S3_INTEGRATION = {}
    Timezone       = { settings = { TIME_ZONE = "Europe/Berlin" } }
  }

  oracle = {
    character_set = "AL32UTF8"
    multi_tenant  = true

    tenant_databases = {
      reports = {
        name = "REPORTS"

        master_user = {
          name       = "reportsadmin"
          secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-reports-db-AbCdEf"
        }
      }
    }
  }
}
```

#### SQL Server

Standard Edition with the license of AWS, a faster disk, Windows login, backup files in S3 and audits in CloudWatch. It is also in `examples/sqlserver`.

```hcl
module "backup_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "billing-backups"
  description      = "Lets the billing database read and write .bak files in its bucket."
  trusted_services = ["rds.amazonaws.com"]

  trust_conditions = {
    "rds.amazonaws.com" = {
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:rds:us-east-1:111122223333:db:shop-prod-billing", "arn:aws:rds:us-east-1:111122223333:og:shop-prod-billing-*"]
    }
  }

  inline_policies = {
    backups = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          { Sid = "FindBucket", Effect = "Allow", Action = ["s3:ListBucket", "s3:GetBucketLocation"], Resource = "arn:aws:s3:::shop-prod-billing-backups" },
          { Sid = "UseFiles", Effect = "Allow", Action = ["s3:GetObjectAttributes", "s3:GetObject", "s3:PutObject", "s3:ListMultipartUploadParts", "s3:AbortMultipartUpload"], Resource = "arn:aws:s3:::shop-prod-billing-backups/*" },
        ]
      })
    }
  }
}

module "billing_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "billing"
  engine             = "sqlserver-se"
  engine_version     = "16.00"
  license_model      = "license-included"
  instance_class     = "db.r7i.xlarge"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  storage            = { size_gb = 200, iops = 6000, throughput = 250 }
  logs               = { create = true, types = ["error", "agent"] }
  parameters         = { "max degree of parallelism" = "4" }

  master_user = {
    name       = "billingadmin"
    secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-billing-db-AbCdEf"
  }

  domain = {
    directory_id = "d-1234567890"
    role_arn     = "arn:aws:iam::111122223333:role/shop-prod-rds-directory"
  }

  options = {
    SQLSERVER_BACKUP_RESTORE = { settings = { IAM_ROLE_ARN = module.backup_role.arn } }
    SQLSERVER_AUDIT          = { settings = { PUBLISH_TO_CLOUDWATCH = "true" } }
  }

  sql_server = {
    collation = "Latin1_General_CI_AS"
    time_zone = "W. Europe Standard Time"
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | First part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. Cannot change for a running database, see the README. | `string` | **Required** | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. Cannot change for a running database. | `string` | **Required** | Yes |
| `name` | Last part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. Cannot change for a running database. | `string` | **Required** | Yes |
| `instance_name` | Own name of the database instance, for when `<application>-<environment>-<name>` is longer than the 63 characters that AWS allows, or to keep the name of an older database. It is part of the address. Cannot change for a running database: rename it with the AWS CLI first, see the README. A second database needs another name, not only another instance_name, because roles, alarms and alerts are named after name. | `string` | `null` | No |
| `tags` | Additional tags of all resources, also copied to the backups. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `engine` | Database engine: postgres, mysql, mariadb, oracle-ee, oracle-ee-cdb, oracle-se2, oracle-se2-cdb, sqlserver-ee, sqlserver-se, sqlserver-web, sqlserver-ex, sqlserver-dev-ee, sqlserver-dev-se, db2-ae, db2-se or db2-ce. The README has a table. Can never change here. For a replica or a restore, write the engine of the source. | `string` | **Required** | Yes |
| `engine_version` | Major version, such as 18 for postgres, 8.4 for mysql, 11.8 for mariadb, 19 for Oracle, 16.00 for SQL Server and 12.1 for Db2. AWS then picks the minor version and keeps it up to date. A full version such as 17.7 needs updates.auto_minor = false. SQL Server with your own media needs the full name of your engine version. Versions at the end of their support are refused. A higher major version is an upgrade, see updates. | `string` | **Required** | Yes |
| `license_model` | Who brings the license, for Oracle, SQL Server and Db2. Required where you have a choice: oracle-se2 and oracle-se2-cdb (license-included or bring-your-own-license), sqlserver-ee and sqlserver-se (license-included or bring-your-own-media), db2-ae and db2-se (bring-your-own-license or marketplace-license). The other engines have only one, see the README. Not with replica_of, which has the one of its source. | `string` | `null` | No |
| `instance_class` | Size of the database, such as db.r8g.large or db.m8g.large. db.t4g.* is for tests and small apps. Oracle, SQL Server and Db2 run only on Intel and AMD, such as db.r7i.large or db.t3.medium. A change stops the database for some minutes, in the maintenance window by default. | `string` | **Required** | Yes |
| `database_name` | Name of a first database that AWS makes. Letters, digits and _, starting with a letter. By default MySQL, MariaDB and Db2 have none, PostgreSQL has only postgres, and Oracle has ORCL. For Oracle it is the SID, at most 8 letters and digits, or the name of the first tenant database of a -cdb engine. Not for SQL Server: make databases with SQL. Only for a new database: it can never change. Not with restore and replica_of. | `string` | `null` | No |
| `master_user` | Main user of the database: name (1 to 16 letters, digits and _, can never change), secret_arn (a secret of yours in Secrets Manager that already has a value: the password alone, or JSON with the key password), secret_version_id (default: the current value), password_version (raise it to send a new password). The password never gets into the state. Required for a new database, optional with restore, not allowed with replica_of, and with restore not for oracle.multi_tenant. | `object({...})` | `null` | No |
| `restore` | Fills a new database from a backup. Exactly one of snapshot_id (name or ARN of a snapshot), source_instance (name of a database in this account and Region), source_resource_id (its ID db-..., also when it is deleted) and automated_backup_arn (also a copy from another Region, output backup_copy_arn). time (UTC, such as 2026-12-24T10:00:00Z) is for the last three, default the newest. Users, databases and the KMS key come from the backup. Only for a new database: later changes are ignored. | `object({...})` | `null` | No |
| `replica_of` | Makes this database a read replica of another one, mostly of a database in another Region. arn: the source. replica_mode: only and required for Oracle and Db2, open-read-only (you can read from it) or mounted (only a standby, needs a smaller license). For replicas in the same Region use replicas. It takes no master_user, database_name, license_model or restore. Give storage at least the size of the source. Removing it makes an own database out of the replica: then set master_user with the name of the main user of the source, and license_model. | `object({ arn })` | `null` | No |
| `subnet_ids` | Private subnets for the database, in at least two zones of one VPC. With public_access, all must be public. The VPC of a running database cannot change here. | `list(string)` | **Required** | Yes |
| `security_group_ids` | Your security groups for the database and its replicas. They must allow the port from the apps. The module opens nothing itself. | `list(string)` | **Required** | Yes |
| `port` | Port of the database, 1150 to 65535. By default 5432 for postgres, 3306 for mysql and mariadb, 1521 for Oracle, 1433 for SQL Server and 50000 for Db2. A change restarts the database at once. | `number` | `null` | No |
| `public_access` | Gives the database and its replicas a public IP address. Off by default. Then it can be reached from the internet, as far as your security groups allow it. All subnets must be public. Never allow 0.0.0.0/0 there. | `bool` | `false` | No |
| `multi_az` | Keeps a second copy in another zone, which takes over when the first one fails. It costs as much as the first one and serves no reads. On by default. Not for sqlserver-ex and sqlserver-dev-se, and for sqlserver-web only with 16.00: set it to false there. | `bool` | `true` | No |
| `availability_zone` | Zone of the database, such as us-east-1a, only with multi_az = false. By default AWS picks one. Can never change. | `string` | `null` | No |
| `storage` | Disk of the database and its replicas. size_gb: 20 to 65536, can only grow. max_size_gb: AWS grows the disk by itself up to here, default twice the size, 0 never. type: gp3 (default), io2 or io1 for much and steady load, from 100 GB. iops: required for io2 and io1; for gp3 only from 400 GB (Oracle 200 GB, SQL Server any size), 12000 to 64000. throughput (MiB/s): only gp3 from the same size, 500 to 4000. SQL Server has other limits, see the README. dedicated_log_volume: own disk of 1000 GB for the transaction log, only io2 and io1 of postgres, mysql and mariadb, costs extra. | `object({...})` | `{}` | No |
| `encryption` | Encryption of the disk, backups, replicas, performance data and logs: customer_key uses kms_key_arn, aws_key uses the key of AWS for RDS. Always on. Can never change for a running database. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key. Required while encryption is customer_key. It must be symmetric and in the same account and Region. For a restore it must be the key of the source. Can never change for a running database. | `string` | `null` | No |
| `iam_login` | Lets apps log in with their IAM role in place of a password, with postgres, mysql and mariadb. On by default, free. It does nothing for the other engines, which do not have it. Each database user needs one SQL command, see the README. Passwords keep working. | `bool` | `true` | No |
| `iam_users` | Names of the database users that the output connect_policy_json allows, such as orders_app. The module does not make the users: do that with SQL. A policy for * is not possible on purpose. | `set(string)` | `[]` | No |
| `parameters` | Settings of the engine, as name => value in the units of AWS. Some change at once, all others wait for a restart, which you do yourself, see the README. The parameters that force TLS and that db2 fills are refused. With integrations, the parameters that they need are fixed. SQL Server: see sql_server.restart_parameters. | `map(string)` | `{}` | No |
| `options` | More features of the engine, as option name => { version, port, settings }, for Oracle, SQL Server and Db2. The names and settings are those of AWS, the README has a table. port is for options with an own port, which your security groups must allow; it has the default of AWS. Oracle always gets NATIVE_NETWORK_ENCRYPTION with forced encryption, unless you give SSL; your settings win over the ones of the module. No passwords here. mysql and mariadb have only the audit log, see logs. | `map(object({...}))` | `{}` | No |
| `domain` | Login with Microsoft Active Directory, not for mariadb. Either a directory of AWS Directory Service: directory_id (d-...) and role_arn (your role with the policy AmazonRDSDirectoryServiceAccess, which trusts directoryservice.rds.amazonaws.com and rds.amazonaws.com). Or your own directory, for Oracle, SQL Server and Db2: fqdn (corp.example.com), ou (the unit for the database), secret_arn (your secret with SELF_MANAGED_ACTIVE_DIRECTORY_USERNAME and _PASSWORD) and dns_ips (the two addresses of its DNS servers, twice the same one if you have only one). | `object({...})` | `null` | No |
| `oracle` | Only for Oracle. character_set (default AL32UTF8) and national_character_set (AL16UTF16 or UTF8): only for a new database, can never change. multi_tenant: only -cdb engines, allows more than one tenant database, default false, can never go back. tenant_databases: more tenant databases by your own label, at most 29, each with name (at most 8 letters and digits), master_user (like the input master_user) and character sets of its own. deletion_protection does not protect them: a label that you remove deletes the tenant database, with a last snapshot while final_snapshot is on. The first tenant database comes from database_name and master_user. | `object({...})` | `null` | No |
| `sql_server` | Only for SQL Server. collation (such as Latin1_General_CI_AS, default SQL_Latin1_General_CP1_CI_AS) and time_zone (such as W. Europe Standard Time, default UTC): names of AWS, only for a new database, can never change. restart_parameters: names in parameters that work only after a restart (static at AWS). SQL Server is strict here: AWS refuses a parameter with the wrong kind. Names that start with rds. are known already. | `object({...})` | `null` | No |
| `db2` | Only for Db2. customer_id and site_id: your IBM numbers, required with bring-your-own-license, also for a replica of such a database. tls_port: the port that apps use, default 50443. Db2 needs a second port for TLS, and the module closes the one without TLS. time_zone (such as Europe/Berlin, default UTC): only for a new database, can never change. | `object({...})` | `null` | No |
| `replicas` | Read replicas in the same Region, by your own label. Each one is a database of its own with an own address and full price. instance_class: default like the main one. multi_az: default false. availability_zone: default AWS picks. deletion_protection: default true, set it to false and apply before you remove a replica. replica_mode: only and required for Oracle and Db2 engines that have replicas, open-read-only or mounted, see replica_of. Everything else is like the main one. At most 15, for Oracle 5. Needs backups. For Oracle and SQL Server only oracle-ee, oracle-ee-cdb and sqlserver-ee. Not for Db2: use replica_of from another Region. | `map(object({...}))` | `{}` | No |
| `proxy` | RDS Proxy in front of the database, off by default: it costs money also without traffic. For postgres, mysql, mariadb and SQL Server to 16.00, not with replica_of. proxy = {} takes iam_users, subnets, security groups, key and tags of the database. name: own name, else that of the database. iam_users and secrets: who may log in; SQL Server works only with secrets. role, managed_policy_arns and permissions_boundary_arn are for the role of the proxy only. The README of database/rds/proxy explains each field; its endpoints and network_type do not exist here, and Terraform ignores them without a message. | `object({...})` | `null` | No |
| `backup_retention_days` | Days to keep the automatic backups, 1 to 35. Within this time you can go back to any second, up to about 5 minutes ago. 0 turns backups off and deletes the existing ones: only for data that you can lose. | `number` | `7` | No |
| `backup_window` | Daily time for the backup in UTC, at least 30 minutes, such as 02:00-03:00. Not at the same time as maintenance_window. By default AWS picks one. Removing it later keeps the last window. | `string` | `null` | No |
| `backup_copy` | Copies every automatic backup to one more Region, off by default, costs extra. region: the other Region. kms_key_arn: a KMS key in that Region. retention_days: 1 to 35, default 7. A change of any field stops the copy and starts a new one. | `object({...})` | `null` | No |
| `maintenance_window` | Weekly time for updates in UTC, at least 30 minutes, such as sun:03:00-sun:04:00. Also changes of this module that stop the database wait for it, see updates. By default AWS picks one. Removing it later keeps the last window. | `string` | `null` | No |
| `updates` | How changes reach the database. immediately: at once and not in the maintenance window, default false. auto_minor: AWS installs new minor versions in the window, default true. allow_major: allows a higher major version, default false; needs immediately. | `object({...})` | `{}` | No |
| `deletion_protection` | AWS refuses to delete the database. On by default. Set it to false and apply before you destroy it. It does not protect the databases in oracle.tenant_databases. | `bool` | `true` | No |
| `final_snapshot` | When the database is deleted, AWS makes a last snapshot `<instance name>-final` and keeps the automatic backups until they end. On by default. The snapshot costs money until you delete it. Does nothing for a database with replica_of, because AWS makes none there. | `bool` | `true` | No |
| `ca_certificate` | Certificate authority for TLS: rds-ca-rsa2048-g1, rds-ca-rsa4096-g1 or rds-ca-ecc384-g1. By default the one of your account, which is rds-ca-rsa2048-g1 if nobody changed it. | `string` | `null` | No |
| `associated_roles` | Roles that the database uses itself, as feature => role ARN. postgres: s3Import, s3Export and Lambda. SQL Server and Db2: S3_INTEGRATION. Oracle: S3_INTEGRATION and EFS_INTEGRATION, together with the option of the same name in options. The roles are yours, must trust rds.amazonaws.com and allow only the bucket, function or file system. mysql and mariadb have no such feature. | `map(string)` | `{}` | No |
| `integrations` | Sends all changes to Amazon Redshift or a SageMaker lakehouse (zero-ETL), by your own label, off by default. target_arn: the Redshift namespace or catalog, which must allow it. data_filter: which tables, such as include: orders.public.*. Works with postgres, mysql and Oracle 19. postgres and Oracle need a data_filter and have only Redshift as a target. The module sets the parameters that AWS needs. A running database must be restarted before the integration is made, see the README. At most 5. | `map(object({...}))` | `{}` | No |
| `insights` | Database Insights: standard (default) keeps 7 days of load data and single queries without a charge, advanced keeps 15 months and costs money, off turns it off. AWS does not have it for mysql and mariadb on micro and small instances: standard then does nothing. | `string` | `"standard"` | No |
| `enhanced_monitoring` | Values of the operating system in CloudWatch Logs. interval_seconds: 0 (default, off), 1, 5, 10, 15, 30 or 60. It costs the price of the logs. They go to the group RDSOSMetrics, which all databases of the account share. | `object({...})` | `{}` | No |
| `role` | Your own role for enhanced_monitoring, as { arn }. It must trust monitoring.rds.amazonaws.com. By default the module makes one that can only write to the group RDSOSMetrics. | `object({ arn })` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module, as ARNs. | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | ARN of a policy that limits what the role of the module can do. | `string` | `null` | No |
| `logs` | Logs of the database and its replicas in CloudWatch, off by default. types for postgres: postgresql, upgrade, iam-db-auth-error; mysql and mariadb: error, slowquery, general, audit, iam-db-auth-error; Oracle: alert, audit, listener, trace; SQL Server: error, agent; Db2: diag.log, notify.log, slowquery (needs insights = "advanced"). The default is always the first one of its list. The module sets the parameters that they need. Logs can have parts of your data in SQL texts. audit_events and audit_excluded_users belong to the type audit of mysql and mariadb. retention_days: default 3, 0 never ends. | `object({...})` | `{}` | No |
| `alarms` | CloudWatch alarms of the database and its replicas, off by default. disabled skips a key for all, or for one replica as `<label>_<key>`. thresholds changes them for all. connections and memory exist only with an entry in thresholds, because only you know what is normal. The README lists all keys. | `object({...})` | `{}` | No |
| `alerts` | Messages about the database and its replicas to an SNS topic, by your own label, off by default. events: availability, backup, configuration_change, deletion, failover, failure, low_storage, maintenance, notification, read_replica, recovery; default availability, deletion, failover, failure and low_storage. enabled = false pauses it. The topic and its key must allow events.amazonaws.com. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | Name of the database instance, which is its ID in AWS. For database/rds/proxy. | No |
| `arn` | ARN of the database instance, for replica_of in another Region, backups, and the policy of a Redshift target. | No |
| `resource_id` | ID that never changes, db-..., for restore.source_resource_id and IAM policies. | No |
| `endpoint` | Host name for reads and writes, without the port. Pass it to the environment variables of the app, for example in compute/lambda or compute/ecs. | No |
| `port` | Port of the database and its replicas. Pass it to the rules in network/security-group. For Db2, and for Oracle with the option SSL, use tls_port. | No |
| `tls_port` | Port for connections with TLS. The same as port for most engines, db2.tls_port for Db2, and the port of the option SSL for Oracle, null without it. Allow this port in network/security-group. | No |
| `replica_endpoints` | Label of a replica to its host name, only for reads. AWS has no common address for all replicas. A mounted replica takes no connections. | No |
| `tenant_database_ids` | Label of an Oracle tenant database to its ID, tdb-..., which never changes. Empty for other engines. | No |
| `proxy` | The proxy, null when it is off. endpoint goes to the app, port to network/security-group, user_connect_policy_json[user] to inline_policies of security/iam/role. These policies are for the proxy; connect_policy_json of this module is for the database itself. | No |
| `connect_policy_json` | IAM policy to log in as one of iam_users, on the database and its replicas. For inline_policies of security/iam/role. null without iam_users or iam_login. | No |
| `backup_copy_arn` | ARN of the backups in the other Region, for restore.automated_backup_arn of this module there. null without backup_copy. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |
