# Amazon DocumentDB Module

A database for documents (JSON) that apps use with the MongoDB drivers. AWS runs the servers and the storage.

With only the required inputs you get a private cluster with two instances in two zones: one writes, the other reads and takes over when the first one fails. The data is encrypted with your key, clients must use TLS 1.2 or newer, backups go back 7 days, and AWS refuses to delete the cluster.

> **You pay for every instance and every hour, also without traffic.** A serverless instance goes down to `min_capacity`, never to zero. For tests use `instances = { a = {} }`. See [prices](https://aws.amazon.com/documentdb/pricing/).

> **WARNING: never take `serverless` out of a cluster that has it. AWS replaces the whole cluster with a new, EMPTY one.** The same happens when you never set `serverless`, and change the last `db.serverless` instance to a fixed size. Write `serverless = {}` into the call **before** that change, apply, and keep it there for ever. It costs nothing without a serverless instance. If a plan says that `aws_docdb_cluster.this` must be replaced, **do not apply it**: `deletion_protection` saves the data, but the instances are already gone then.

### Architecture & Managed Resources

```mermaid
flowchart LR
  app[App] -->|"endpoint, reader_endpoint, TLS"| instances["aws_docdb_cluster_instance.this[label]"]
  secret[security/secrets-manager] -->|"master_user.secret_arn, write-only"| cluster
  subnets[network/vpc] -->|subnet_ids| group[aws_docdb_subnet_group.this] --> cluster
  sg[network/security-group] -->|security_group_ids| cluster
  key[security/kms] -->|kms_key_arn| cluster[aws_docdb_cluster.this]
  parameters["minimum_tls, logs, parameters"] --> pg[aws_docdb_cluster_parameter_group.this] --> cluster
  cluster --> instances
  cluster --> snapshots["aws_docdb_cluster_snapshot.this[label]"]
  cluster -->|global.create| global["aws_docdb_global_cluster.this[0]"]
  global -->|global_id| other[Module call in another Region]
  cluster --> logs["module.log_group[type]"]
  cluster --> alarms[module.alarms]
  cluster -->|alerts| topic[integration/sns]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_docdb_cluster.this` | Always | Most inputs |
| `aws_docdb_cluster_instance.this["<label>"]` | One per entry | `instances`, `instance_class` |
| `aws_docdb_subnet_group.this` | Always | `subnet_ids` |
| `aws_docdb_cluster_parameter_group.this` | Always | `minimum_tls`, `logs`, `parameters`, `engine_version` |
| `terraform_data.encryption` | Always. Not in AWS | It remembers `encryption`, so that a change is refused |
| `aws_docdb_cluster_snapshot.this["<label>"]` | One per entry | `snapshots` |
| `aws_docdb_global_cluster.this[0]` | Off | `global.create` |
| `module.log_group["<type>"]` ([`observability/cloudwatch/log-group`](../../observability/cloudwatch/log-group/README.md)) | Off | `logs` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | Off | `alarms.create` |
| `aws_docdb_event_subscription.alert["<label>-cluster"]` and `["<label>-instances"]` | Up to two per entry | `alerts` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| Steady traffic | `instance_class = "db.r8g.large"` or larger |
| Traffic that goes up and down | `instance_class = "db.serverless"` and `serverless` |
| A test | `instances = { a = {} }`, with `db.t4g.medium` or `db.serverless` |
| More reads | More entries in `instances`, up to 16. **AWS has no auto scaling of readers** |
| More writes | A larger `instance_class`. Only one instance writes |
| Data that does not fit into memory | `db.r6gd`, from `xlarge` up: a fast local disk keeps what was read before |
| Reports that must not slow down the app | An own instance with `promotion_tier = 15`, and its host name in `instance_endpoints` |
| A bill without a price for reads and writes | `io_optimized = true` |
| A copy of production for a test | `restore = { source_cluster = "<name>", clone = true }` |
| To undo a mistake | `restore` with a `time` before it, into a new cluster |
| The same data in another Region | `global`, see [Several Regions](#several-regions) |
| Writes for more than one instance (shards) | Not this module: elastic clusters are not built. See `database/dynamodb` |

- **AWS decides which instance writes.** Use the output `endpoint`: it always points to the writer.
- **Removing a label deletes that instance**, also with `deletion_protection`. If it was the writer, another one takes over with a short outage.
- `db.t3` and `db.t4g` cost extra when they need more CPU than their baseline. The alarm `surplus_credits` tells you.

#### Serverless

- One unit (DCU) is about 2 GiB of memory. All serverless instances of the cluster share one range. They can be mixed with fixed ones.
- `min_capacity` should be at least **2** with `performance_insights`, and at least **8** in the first Region of a global cluster.
- **A new range counts fully only after a restart of each instance.** Restart the readers first, then fail over, then restart the old writer.
- An instance that has too little memory gets the status `incompatible-parameters`. Raise `max_capacity` and restart it.

#### Connect an app

1. Put a password into your secret **before** the first apply: JSON with the key `password`, or only the password. It has 8 to 100 characters, without spaces, `/`, `"` and `@`.
2. The security group must allow the port from the app.
3. Give the app the certificates of AWS, [`global-bundle.pem`](https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem), and the output `connection_url`:

```bash
mongosh "<connection_url>" --tlsCAFile global-bundle.pem --username root1
```

- **A new password:** store it in the secret, raise `master_user.password_version` and apply. Terraform does not see the change of the secret itself.
- **Make a user with few rights for each app.** The main user can do everything.
- **Login without a password:** apps can use their IAM role. The main user makes the user, inside the database:

```javascript
use $external
db.createUser({ user: "arn:aws:iam::111122223333:role/shop-prod-app", mechanisms: ["MONGODB-AWS"], roles: [{ role: "readWrite", db: "shop" }] })
```

The app then connects with `authSource=$external&authMechanism=MONGODB-AWS`. The main user always has a password. This works with 5.0. For 8.0 the pages of AWS differ: one says 5.0 only, another also names 8.0. Test it first.

- `connection_url` has `retryWrites=false`, because only 8.0.2 and newer can repeat writes by themselves.

#### Versions and upgrades

| Version | State on 2026-12-25 | In this module |
| --- | --- | --- |
| 8.0 | The newest, 8.0.3 | Yes |
| 5.0 | 5.0.0 is supported the longest (LTS) | Yes |
| 4.0 | No end date | Refused: no serverless, vector search and I/O-Optimized storage |
| 3.6 | Ended on 2026-03-30. AWS now takes extra money for it | Refused |

- AWS installs patches in the maintenance window. **A new version comes only from you**, with a higher `engine_version` and a short outage. There is no way back.
- **From 5.0 to 8.0** also needs `updates.allow_major = true`. Take a snapshot with `snapshots` first, and try it on a clone. Change a `db.t3` or `db.t4g` to a larger size first.
- **A global cluster cannot take a new major version.** See [Several Regions](#several-regions).

#### Backup and restore

- Backups run all the time, for 7 days by default and 35 at most. They cannot be off.
- **`restore` always makes a new cluster.** Call the module again with another `name`, check the data, then point the app to it.
- A restored cluster has the users and passwords of the old one, so leave `master_user` out.
- **The final snapshot is called `<cluster name>-final`.** If one with that name is left from an earlier delete, AWS refuses the delete. Remove or copy the old one first.
- `storage/backup` can back up the cluster too, also into another account.

#### Several Regions

One Region writes, up to 10 others read. The copy is usually a few seconds behind at most.

```hcl
module "documents" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/documentdb?ref=<version>"

  global = { create = true }
}

module "documents_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/documentdb?ref=<version>"
  providers = { aws = aws.spare }

  global = { id = module.documents.global_id }
}
```

- Each Region needs its own key, network and `parameters`. Not with `db.t3` and `db.t4g`, and not in China.
- **A running cluster can become the first Region, but cannot join as another one.** `global.id` counts only for a new cluster. Later the plan shows only a warning.
- **`instances = {}`** keeps only the data in a joined Region. Add instances before you need it.
- **Planned change of the Region:** `aws docdb switchover-global-cluster --region <writing Region> --global-cluster-identifier <id> --target-db-cluster-identifier <ARN of the other cluster>`. No data is lost.
- **When the writing Region is down:** `aws docdb failover-global-cluster` with the same options, the Region of the other cluster and `--allow-data-loss`. The last seconds of writes may be lost.
- After both, point the writers of the app to `endpoint` of the other call. Both need the same version in all Regions.
- **Small upgrade, such as 8.0.2 to 8.0.3:** raise `engine_version` in the joined Regions first and apply, then in the writing one.
- **New major version:** AWS wants the global cluster gone first. Remove the joined Regions, then `global.create`, upgrade, and build them again.
- **Before you delete a call:** set `deletion_protection = false` in all calls and apply. Then delete the joined Regions first. A delete that AWS refuses still takes the cluster out of the global cluster for good.

#### Lifecycle and recreation

| Change | What happens |
| --- | --- |
| **`serverless` removed** | **AWS replaces the cluster with an empty one.** See the warning at the top |
| Name, `port`, `encryption`, `kms_key_arn`, `master_user.name` | **The plan stops with a message, and nothing is touched** |
| `application`, `environment` or `name`, with `cluster_name` set to the old name | The cluster stays. Alarms and alerts are made again |
| `subnet_ids` of another VPC | AWS refuses it |
| `restore`, `global.id` for a running cluster | Ignored |
| `instance_class` | In the maintenance window, or at once with `updates.immediately`. A short outage |
| `minimum_tls` | After you restart every instance: `aws docdb reboot-db-instance --db-instance-identifier <name>` |
| `logs`, `parameters` | At once |
| `io_optimized` | At once, without an outage. AWS allows the change to `true` once in 30 days, and back at any time |
| `ca_certificate` | The instances may restart |
| Label in `instances` | The old instance is deleted, a new one is made |

**To move to another name, key, port or VPC:** take a snapshot, restore it with a new call of the module, move the apps, then delete the old call. Stop the writes first.

**From version 3.1.0 of this module:** the inputs are new, and the security group is now yours. The name stays the same, so a running cluster can stay, but the addresses of its instances and groups in the state change. Restore a snapshot into a new call, or move the state by hand and read the plan with care. **Not tested.**

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | Connect the networks with `network/vpc-peering` or `network/transit-gateway/hub`, and allow the port. The app logs in with a user of the database |
| Create it in another Region | `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | `global`: one more call in each Region |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Users and rights in the database | `mongosh`, see [Connect an app](#connect-an-app) | One user for each app |
| Collections, indexes, change streams, vector indexes | `mongosh` or the app | - |
| Restart, failover, stop and start | `aws docdb reboot-db-instance`, `failover-db-cluster`, `stop-db-cluster`, `start-db-cluster` | - |
| Auto scaling of readers | Not offered by AWS | `db.serverless` |

Left out on purpose:

| Left out | Reason |
| --- | --- |
| Elastic clusters (`aws_docdbelastic_cluster`) | Another service with other limits. Use this module, or `database/dynamodb` for very many writes |
| `manage_master_user_password` | AWS would make the secret. Here it is always yours |
| `master_password` | It would be in the state |
| TLS off | Nobody should send data and passwords unencrypted |
| `auto_minor_version_upgrade`, `availability_zones` | The first does nothing in DocumentDB, the second would replace the cluster |

### Security & Compliance Guardrails

- The cluster has only private addresses, and TLS cannot be off.
- Encryption at rest cannot be off, and with `aws_key` a restore of an unencrypted snapshot stops with a message.
- The password goes from your secret to AWS and is never in the state or the plan.
- The module opens no port and makes no security group.
- **The audit log can have data of your documents** with `dml_read`, `dml_write` or `all`. Think about who may read it.
- The scanner `trivy` reports `AWS-0020` (no log export), and the code skips it: logs are off by default in every module. Turn them on with `logs`.

#### Key policy

A key of `security/kms` needs nothing more for the cluster. Whoever runs Terraform needs `kms:DescribeKey`, `kms:CreateGrant`, `kms:Decrypt` and `kms:GenerateDataKey` on it, and `secretsmanager:GetSecretValue` on the secret. **Never disable the key: the cluster stops.**

These need more, and the complete example has all of them:

| For | Principal |
| --- | --- |
| `logs` | `logs.<region>.amazonaws.com` |
| Encrypted topic of `alarms` | `cloudwatch.amazonaws.com` |
| Encrypted topic of `alerts` | `events.rds.amazonaws.com` |

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | On, also for the global cluster. **It does not protect single instances.** |
| Backup | Always on, 7 days, and a final snapshot at the delete. |
| Encryption | Your key by default. `encryption = "aws_key"` uses the key of AWS. Never off. |
| Encryption in transit | Always TLS, 1.2 or newer. |
| Logging | `logs` for audit and slow queries, off by default, 3 days. |
| Alarms | Off. See [Alarms](#alarms) and [Alerts](#alerts). |
| IAM | The module makes no role. Apps can log in with theirs, see [Connect an app](#connect-an-app). |
| Public access | None: AWS has no public address for DocumentDB. |
| High availability | Two instances in two zones. The storage is always in three zones. |
| Secrets | Yours, in `master_user.secret_arn`. The module and AWS make none. |
| Cost | Each instance and hour, storage, reads and writes, and backups: [prices](https://aws.amazon.com/documentdb/pricing/). |

#### Alarms

Off by default. Each one fires after 15 minutes.

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `cpu` | 80 percent | Look for queries without an index, read from `reader_endpoint`, or take a larger instance |
| `low_memory` | Any request slowed down by too little memory | A larger instance, or a higher `min_capacity` |
| `replica_lag` | A reader is 1 second behind | The same size for all instances |
| `stored_bytes` | 80 percent of the limit: 256 TiB in 8.0, 128 TiB in 5.0 | Delete data, or use more clusters |
| `capacity`, with `db.serverless` | 90 percent of `max_capacity` | Raise it |
| `surplus_credits`, with `db.t3` and `db.t4g` | Any extra credit that costs money | A larger instance |
| `connections` | Only with a threshold | Close or share connections in the app |
| `free_memory` | Below your threshold in bytes. Only with one | A larger instance |
| `cache_hit_ratio` | Below your threshold in percent. Only with one | A larger instance, or `db.r6gd` |
| `timed_out_cursors` | Only with a threshold | Close cursors in the app |

#### Alerts

Messages of AWS to a standard SNS topic, not FIFO. The topic must allow `events.rds.amazonaws.com`.

| About | `events` |
| --- | --- |
| The cluster | `creation`, `deletion`, `failover`, `maintenance`, `notification` |
| Its instances | `availability`, `configuration change`, `creation`, `deletion`, `failure`, `notification`, `recovery`, `security patching` |

The default is `availability`, `failover`, `failure`, `maintenance` and `notification`.

#### Quotas

| Quota | Value |
| --- | --- |
| Clusters in a Region, together with RDS and Neptune | 40 |
| Instances in a Region, together with RDS and Neptune | 40 |
| Snapshots by hand in a Region | 100 |
| Event subscriptions in a Region | 20. Each alert needs up to two |
| Parameter groups, subnet groups in a Region | 50 each |

See [DocumentDB quotas](https://docs.aws.amazon.com/documentdb/latest/developerguide/limits.html).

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

module "documents" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/documentdb?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "documents"
  engine_version     = "8.0.3"
  instance_class     = "db.serverless"
  subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  security_group_ids = ["sg-0123456789abcdef0"]
  kms_key_arn        = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  master_user        = { name = "root1", secret_arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-dev-documents-AbCdEf" }
}
```

### Complete Production Example

A network and a key in two Regions, a cluster with three instances, a copy in another Region, logs, alarms and alerts. The secret needs its value before the cluster is made: apply `module.secret` first, store the password, then apply the rest.

These cannot be combined: `master_user` and `restore` or `global.id`; `restore` and `global.id`; `global.create` and `global.id`; `snapshot_id` and `source_cluster`; `clone` and `time`; `global` and `db.t3` or `db.t4g`.

```hcl
provider "aws" {
  region = "eu-west-1"
}

provider "aws" {
  alias  = "spare"
  region = "eu-central-1"
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "documents"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    data = {
      type        = "isolated"
      cidr_blocks = { "eu-west-1a" = "10.0.0.0/24", "eu-west-1b" = "10.0.1.0/24", "eu-west-1c" = "10.0.2.0/24" }
    }
  }
}

module "vpc_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.spare }

  application = "shop"
  environment = "prod"
  name        = "documents-spare"
  cidr_block  = "10.1.0.0/16"
  encryption  = "aws_key"

  subnets = {
    data = {
      type        = "isolated"
      cidr_blocks = { "eu-central-1a" = "10.1.0.0/24", "eu-central-1b" = "10.1.1.0/24", "eu-central-1c" = "10.1.2.0/24" }
    }
  }
}

module "security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "documents"
  vpc_id      = module.vpc.id

  ingress = {
    apps = { cidr_ipv4 = "10.0.0.0/16", from_port = 27017, to_port = 27017, description = "MongoDB from the VPC" }
  }
}

module "security_group_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"
  providers = { aws = aws.spare }

  application = "shop"
  environment = "prod"
  name        = "documents"
  vpc_id      = module.vpc_spare.id

  ingress = {
    apps = { cidr_ipv4 = "10.1.0.0/16", from_port = 27017, to_port = 27017, description = "MongoDB from the VPC" }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "documents"
  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.rds.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-documents-alerts" }
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/docdb/shop-prod-documents/*"] }]
    }
  }
}

module "kms_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.spare }

  application = "shop"
  environment = "prod"
  name        = "documents-spare"

}

module "secret" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "documents"
  kms_key_arn = module.kms.arn
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "documents-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.rds.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "documents" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/documentdb?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "documents"
  engine_version     = "8.0.3"
  instance_class     = "db.r8g.large"
  subnet_ids         = module.vpc.subnet_ids["data"]
  security_group_ids = [module.security_group.id]
  kms_key_arn        = module.kms.arn
  master_user        = { name = "root1", secret_arn = module.secret.arn }

  instances = {
    a       = { promotion_tier = 0 }
    b       = { promotion_tier = 1 }
    reports = { instance_class = "db.r8g.xlarge", promotion_tier = 15 }
  }

  io_optimized          = true
  backup_retention_days = 14
  backup_window         = "01:00-02:00"
  maintenance_window    = "sun:03:00-sun:04:00"
  performance_insights  = true
  snapshots             = ["before-launch"]
  parameters            = { change_stream_log_retention_duration = "86400" }

  global = { create = true }
  logs   = { create = true, audit_events = ["ddl", "dml_write"], slow_ms = 200 }
  alarms = { create = true, sns_topic_arn = module.alerts.arn, thresholds = { connections = 2500 } }
  alerts = { team = { sns_topic_arn = module.alerts.arn } }
}

module "documents_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/documentdb?ref=<version>"
  providers = { aws = aws.spare }

  application        = "shop"
  environment        = "prod"
  name               = "documents"
  engine_version     = "8.0.3"
  instance_class     = "db.r8g.large"
  subnet_ids         = module.vpc_spare.subnet_ids["data"]
  security_group_ids = [module.security_group_spare.id]
  kms_key_arn        = module.kms_spare.arn
  instances          = { a = {} }

  global = { id = module.documents.global_id }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. | `string` | `**Required**` | Yes |
| `cluster_name` | Another name for the cluster, for example to keep an old one. | `string` | `null` | No |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `engine_version` | Three numbers, such as `8.0.3`. 5.0.0 or newer. | `string` | `**Required**` | Yes |
| `updates` | `{ immediately = false, allow_major = false }`. | `object({...})` | `{}` | No |
| `instance_class` | `db.serverless`, or a size such as `db.r8g.large`. | `string` | `**Required**` | Yes |
| `instances` | Label to `{ instance_class, promotion_tier = 1 }`, 1 to 16. | `map(object({...}))` | `{ a = {}, b = {} }` | No |
| `serverless` | `{ min_capacity = 0.5, max_capacity = 16 }`. **Never remove it: AWS replaces the cluster.** | `object({...})` | `null` | No |
| `master_user` | `{ name, secret_arn, secret_version_id, password_version = 1 }`. | `object({...})` | `null` | Without `restore` and `global.id` |
| `subnet_ids` | Private subnets in at least two zones. | `list(string)` | `**Required**` | Yes |
| `security_group_ids` | 1 to 5 groups that allow the port. | `list(string)` | `**Required**` | Yes |
| `port` | 1150 to 65535. | `number` | `27017` | No |
| `ip_type` | `ipv4` or `dualstack`. | `string` | `"ipv4"` | No |
| `minimum_tls` | `1.2`, `1.3` or `fips`. | `string` | `"1.2"` | No |
| `ca_certificate` | Certificate authority. Null: AWS chooses. | `string` | `null` | No |
| `encryption` | `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. | `string` | `null` | With `customer_key` |
| `io_optimized` | No price for reads and writes, a higher one for the rest. | `bool` | `false` | No |
| `parameters` | `change_stream_log_retention_duration`, `default_collection_compression`, `planner_version`, `profiler_sampling_rate`, `ttl_monitor`. | `map(string)` | `{}` | No |
| `backup_retention_days` | 1 to 35. | `number` | `7` | No |
| `backup_window` | Daily, in UTC, such as `01:00-02:00`. | `string` | `null` | No |
| `maintenance_window` | Weekly, in UTC, such as `sun:03:00-sun:04:00`. | `string` | `null` | No |
| `deletion_protection` | AWS refuses to delete the cluster. | `bool` | `true` | No |
| `final_snapshot` | A last snapshot when the cluster is deleted. | `bool` | `true` | No |
| `snapshots` | Labels of snapshots by hand. They stay until you remove the label. | `set(string)` | `[]` | No |
| `restore` | `{ snapshot_id }` or `{ source_cluster, time, clone = false }`. Only for a new cluster. | `object({...})` | `null` | No |
| `global` | `{ create = false, id }`. | `object({...})` | `{}` | No |
| `logs` | `{ create = false, types = ["audit", "profiler"], audit_events = ["ddl"], slow_ms = 100, retention_days = 3 }`. | `object({...})` | `{}` | No |
| `performance_insights` | Which queries make the load, for 7 days. | `bool` | `false` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the cluster. | No |
| `arn` | ARN of the cluster. | No |
| `endpoint` | Host name of the writer. | No |
| `reader_endpoint` | Host name of the readers. | No |
| `connection_url` | Address for the driver, without user and password. | No |
| `port` | Port of the cluster. | No |
| `hosted_zone_id` | Zone ID of the endpoints, for an alias record. | No |
| `resource_id` | ID that never changes. | No |
| `instance_endpoints` | Label to the host name of one instance. | No |
| `global_id` | ID of the global cluster, for `global.id`. Null without one. | No |
| `snapshot_arns` | Label to ARN. | No |
| `alarm_arns` | Alarm key to ARN. | No |
