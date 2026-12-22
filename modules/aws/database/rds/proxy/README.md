# AWS RDS Proxy Module

Creates one Amazon RDS Proxy for PostgreSQL in front of one RDS for PostgreSQL DB instance or one
Aurora PostgreSQL or Multi-AZ DB cluster. The proxy always requires TLS, logs in to the database
with Secrets Manager secrets, and by default requires clients to authenticate with IAM. The module
creates the proxy's IAM role (through `security/iam/role`) with read access to exactly the given
secrets and their keys, configures the connection pool, registers the target, and optionally adds
reader or writer endpoints (Aurora PostgreSQL only) and CloudWatch alarms. It pools and shares
database connections for applications that open many short connections, such as Lambda functions.

### Architecture & Managed Resources

```text
clients (IAM token or password, TLS required, port 5432)
        |
        v
+--------------------------------------------------+   subnets (>= 2 AZs, network.subnets)
| aws_db_proxy.this  <application>-<env>-<name>   |   groups (network.security_group_ids)
|   default target group (pool), endpoints (opt.)  |
|   role: module.role (rds.amazonaws.com)          |
+--------------------------------------------------+
        |  reads secrets (GetSecretValue, Decrypt via ViaService)
        v                             +--> secret_arns (customer key)
aws_db_proxy_target.this  ----------> target (instance or cluster, port 5432)
module.alarms (optional, AWS/RDS)
```

The table below lists each resource and where it lives.

| Resource | File | Created when |
| --- | --- | --- |
| `aws_db_proxy.this` (engine family `POSTGRESQL`, `require_tls = true`, `default_auth_scheme = NONE`, one `auth` block per `secret_arns` entry) | `proxy.tf` | Always |
| `aws_db_proxy_default_target_group.this` (connection pool) | `target_group.tf` | Always (adopted, not created; destroy is a no-op) |
| `aws_db_proxy_target.this` (instance or cluster, from `target`) | `target.tf` | Always |
| `aws_db_proxy_endpoint.this["<key>"]` (`<rendered>-<key>`) | `endpoint.tf` | One per `endpoints` key |
| `module.role` (`security/iam/role`: role `<rendered>-proxy`, trust `rds.amazonaws.com`, inline policy `secrets`) | `iam.tf` | Always |
| `module.alarms` (`observability/cloudwatch/alarm`, empty map when off, so no alarm) | `alarms.tf` | `alarms.create = true` |
| `check.alarm_topic` (warning) | `alarms.tf` | Always evaluated |

Data sources (`data.tf`, metadata only): `aws_caller_identity`, `aws_partition`, `aws_region`,
`aws_subnet` per `network.subnets` label, `aws_vpc` (the subnets' VPC), `aws_security_group` per
`network.security_group_ids` index, `aws_secretsmanager_secret` and `aws_kms_key` per
`secret_arns` label, `aws_db_instance` or `aws_rds_cluster` (by target type) and
`aws_db_subnet_group` (the target's). The secret value is never read
(`aws_secretsmanager_secret_version` is not used).

`<rendered>` is `<application>-<environment>-<name>`, the proxy name (at most 63 characters, checked
at plan; no truncation).

**Owned:** the proxy, its target registration, its endpoints, its role and its alarms.
**Referenced (inputs):** subnets and security groups (`network`, from `network/vpc` and the caller),
secrets (`secret_arns`, from `security/secrets-manager` or a database module's master user secret),
the database (`target`, from `database/rds/postgres` or `database/rds/aurora`) and the SNS
topic. The module creates no security group, database, secret, KMS key or log group.

**Target:** `target.type` (`instance` or `cluster`) is a literal known at plan; it decides which
data source is read and which identifier is registered (`db_instance_identifier` or
`db_cluster_identifier`). `target.arn` may be unknown at plan: pass the database module's `arn`
output directly, also when the database is created in the same apply; the target is then read at
apply, after the database exists. The ARN's resource type must match `target.type`
(`instance` with `arn:<partition>:rds:<region>:<account>:db:<id>`, `cluster` with
`...:cluster:<id>`), checked before the read. Do not pass a hand-built ARN of a database that does
not exist yet: a known ARN is read at plan and fails because the database is not found.

**Switches:** `endpoints` (a key creates an endpoint) and `alarms.create`. There is no top-level
`create`. The proxy, its target group settings, its target and its role are always created.

**Defaults** (the same in every environment): `auth.iam_auth = REQUIRED`,
`auth.client_password_auth_type = POSTGRES_SCRAM_SHA_256`, `connection.idle_client_timeout = 1800`,
`connection.max_connections_percent = 100`, `connection.max_idle_connections_percent = null`
(sends half of `max_connections_percent`), `connection.connection_borrow_timeout = 120`,
`connection.init_query = null`, `endpoints = {}`, alarms off.

### Security & Compliance Guardrails

- **TLS is always required** (`require_tls = true`, not an input). Clients that do not use TLS are
  refused, and the proxy uses the same setting toward the database. RDS Proxy supports TLS 1.0 to
  1.3 and has no minimum-version setting, so the module cannot set a TLS minimum; cipher suites
  follow the database parameter group. Because `require_tls` is set on every apply, a console change
  is reverted by the next apply.
- **Client authentication:** `auth.iam_auth = REQUIRED` by default. Clients connect with an IAM
  authentication token and need `rds-db:connect` on
  `arn:<partition>:rds-db:<region>:<account>:dbuser:<id output>/<db_user>` (the proxy's `prx-` ID,
  not the instance and not the proxy name). Set `DISABLED` for clients that use the database
  password. End-to-end IAM authentication to the database (`default_auth_scheme = IAM_AUTH`) is not
  used.
- **Proxy role (least privilege, no `*`):** trust `rds.amazonaws.com` only, with no source
  conditions because RDS Proxy supports no global condition context keys; the exact resource lists
  below are the limit. One inline policy, `secrets`, with exactly two statements:
  - `secretsmanager:GetSecretValue` on exactly the ARNs in `secret_arns`;
  - `kms:Decrypt` on exactly the distinct keys that encrypt those secrets, with
    `StringEquals kms:ViaService = secretsmanager.<region>.<dns_suffix>` (`<dns_suffix>` is the
    partition's DNS suffix, `amazonaws.com` in the `aws` partition).

  `secretsmanager:DescribeSecret` is not granted (AWS's proxy policy example has only
  `GetSecretValue`). The role takes `permissions_boundary_arn`. The child owns its inline policies
  and managed policy attachments exclusively, so policies attached outside Terraform are removed.
- **No `kms_key_arn` input (standard 03 section 3.3 does not apply as written):** RDS Proxy has no
  encryption-at-rest setting and stores no data. The only keys in play encrypt the secrets. The
  module reads each secret's key and checks it inline with the five checks of standard 03 section
  3.3: enabled; customer managed; key spec in `["SYMMETRIC_DEFAULT"]` (Secrets Manager supports only
  symmetric encryption keys); key usage `ENCRYPT_DECRYPT`; in the caller's account. A secret
  encrypted with the AWS managed key `aws/secretsmanager` has no `kms_key_id` and is rejected (no AWS
  managed fallback). There is therefore no `kms_key_arn` output.
- **Same account, partition and Region only:** a secret or target in another account, partition or
  Region is rejected by a precondition on its data source, with the module's message, before the
  data source reads it.
- **Network:** no security group is created and none is opened to `0.0.0.0/0`. The caller's groups
  must be in the subnets' VPC and must not be the VPC `default` group. The proxy is private to the
  VPC (RDS Proxy has no public endpoint).
- **Secrets in state:** none. The `aws_secretsmanager_secret` data source stores the secret's
  metadata and resource policy, not its value. `connection.init_query` is plain text and is not
  protected: never put a secret in it.
- **Debug logging** (`debug_logging`) is not exposed: it records SQL statement text.
- No guardrails (SCP, RCP, deny policies), no `provider` block, no `region` input.
- AWS security guidance: [RDS Proxy security](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy.howitworks.html),
  [Setting up IAM for RDS Proxy](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy-iam-setup.html),
  [Amazon RDS security best practices](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_BestPractices.Security.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` |

Validated against `hashicorp/aws` **6.75.0** with Terraform 1.17.3 (mock-provider unit and
composition tests; the composition uses `override_during`, Terraform 1.11 or later). The module
declares no `provider` block and no `region` input; the calling stack's provider sets the Region.
Child modules: `security/iam/role`, `observability/cloudwatch/alarm` (same repository and release).

## Usage Examples

### Minimal Working Example

```hcl
module "proxy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/proxy?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "core"

  network = {
    subnets            = { for index, id in module.vpc.subnet_ids["private"] : "az${index}" => id }
    security_group_ids = [aws_security_group.proxy.id]
  }

  secret_arns = {
    app = module.app_db_secret.arn
  }

  target = {
    type = "instance"
    arn  = module.postgres.arn
  }
}
```

The six inputs are the identity and the three contracts the proxy cannot work without. Full example:
`examples/minimal`.

### Complete Production Example

```hcl
module "proxy" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/proxy?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "core"

  network = {
    subnets            = { for index, id in module.vpc.subnet_ids["private"] : "az${index}" => id }
    security_group_ids = [aws_security_group.proxy.id]
  }

  secret_arns = {
    app        = module.app_db_secret.arn
    migrations = module.migrations_db_secret.arn
  }

  # type is a literal; the cluster ARN may be unknown at plan (created in the same apply).
  target = {
    type = "cluster"
    arn  = module.aurora.arn
  }

  auth = {
    iam_auth                  = "REQUIRED"
    client_password_auth_type = "POSTGRES_SCRAM_SHA_256"
  }

  connection = {
    idle_client_timeout       = 900
    max_connections_percent   = 75
    connection_borrow_timeout = 60
  }

  endpoints = {
    reader = { target_role = "READ_ONLY" }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { connection_pool_saturation = 85 }
  }

  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/workload-boundary"

  tags = {
    DataClassification = "internal"
  }
}
```

Full example: `examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the proxy name and the `Application` tag. `^[a-z][a-z0-9]*(-[a-z0-9]+)*$`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; last part of the proxy name. `^[a-z0-9]+(-[a-z0-9]+)*$`. `<application>-<environment>-<name>` at most 63 characters. | `string` | **Required** | Yes |
| `network` | `subnets`: static label (`^[a-z][a-z0-9-]{0,31}$`) to subnet ID (`^subnet-[0-9a-f]{8,40}$`), at least 2, one VPC, at least two AZs. `security_group_ids`: at least 1, unique, `^sg-[0-9a-f]{8,40}$`, in the subnets' VPC, not `default`. Changing the subnets replaces the proxy. | `object({...})` | **Required** | Yes |
| `secret_arns` | Label (`^[a-z][a-z0-9_-]{0,31}$`) to Secrets Manager secret ARN; 1 to 200, unique, 20 to 2048 characters, caller's account, partition and Region; customer managed symmetric key. Each secret holds `username` and `password`. | `map(string)` | **Required** | Yes |
| `target` | `type`: `instance` (RDS for PostgreSQL DB instance) or `cluster` (Aurora PostgreSQL or Multi-AZ DB cluster), known at plan. `arn`: instance ARN (`...:db:<id>`) or cluster ARN (`...:cluster:<id>`) matching `type`, lowercase identifier, caller's account, partition and Region; may be unknown at plan. | `object({...})` | **Required** | Yes |
| `tags` | Additional tags for the proxy, endpoints, role and alarms. At most 46. Governance tags win. | `map(string)` | `{}` | No |
| `auth` | `iam_auth` (`REQUIRED` or `DISABLED`), `client_password_auth_type` (`POSTGRES_SCRAM_SHA_256` or `POSTGRES_MD5`); applies to every secret. | `object({...})` | `{}` (`REQUIRED`, `POSTGRES_SCRAM_SHA_256`) | No |
| `connection` | `idle_client_timeout` (whole seconds, at least 1, default 1800), `max_connections_percent` (1 to 100, default 100), `max_idle_connections_percent` (null or 0 to `max_connections_percent`; null sends half of the maximum), `connection_borrow_timeout` (0 to 300, default 120), `init_query` (null or non-empty). | `object({...})` | `{}` | No |
| `endpoints` | Key (`^[a-z0-9]+(-[a-z0-9]+)*$`, `<rendered>-<key>` at most 63 characters) to `{ target_role = READ_ONLY (default) or READ_WRITE }`. At most 20. Only with an `aurora-postgresql` cluster target. | `map(object({...}))` | `{}` | No |
| `alarms` | `create` (default `false`), `sns_topic_arn` (null or SNS ARN), `disabled` (alarm keys to skip), `thresholds` (alarm key to number, at least 0; `availability` at most 100). | `object({...})` | `{}` | No |
| `permissions_boundary_arn` | IAM policy ARN set as the proxy role's permissions boundary. | `string` | `null` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Proxy resource ID (`prx-...`), the last segment of the ARN. The value `rds-db:connect` resources need. | No |
| `arn` | Proxy ARN. | No |
| `name` | Proxy name `<application>-<environment>-<name>`. | No |
| `role_arn` | ARN of the proxy role created through `security/iam/role`. | No |
| `endpoint` | Default read/write endpoint hostname (port 5432, TLS required). | No |
| `endpoints` | Map of `endpoints` key to endpoint hostname; `{}` when none. | No |
| `alarm_arns` | Map of alarm key to alarm ARN; `{}` when alarms are off. | No |

There is no `kms_key_arn` output (the module takes no key) and no `backup_plan_arn` (no backup plan).

## Checks

Plan-time (variable validation, standard 08 section 8.9): V1 `environment`; V2 `application` and
`name` patterns; V3 proxy name length; V4 tag count; V5 subnets (count, labels, IDs); V6 security
groups (count, IDs, unique); V7 secrets (count, labels, ARNs, unique); V8 `target.type` and `target.arn` form; V9
`auth` values; V10 `connection` ranges and idle versus maximum; V11 `endpoints` (count, key, role,
name length, `target.type = cluster` required); V12 `alarms`; V13 `permissions_boundary_arn`.

Late checks, evaluated as soon as the referenced IDs are known (at plan for literal IDs, at apply
for IDs created in the same apply). The proxy's preconditions reference the data sources, so every
check runs before the proxy is created:

| ID | Rule | Where |
| --- | --- | --- |
| V14 to V16 | Each secret ARN is in the caller's account, partition and Region | precondition, `data.aws_secretsmanager_secret.this` |
| V17 | Each secret has a `kms_key_id` (not `aws/secretsmanager`) | postcondition, `data.aws_secretsmanager_secret.this` |
| V18 | Each secret's key: enabled, `CUSTOMER`, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, caller's account | postconditions, `data.aws_kms_key.secret` |
| V19 | All subnets in one VPC | precondition, `aws_db_proxy.this` |
| V20 | At least two AZ IDs; none of `use1-az3`, `usw1-az2` (RDS Proxy unavailable there) | precondition, `aws_db_proxy.this` |
| V21 | VPC tenancy `default` | precondition, `aws_db_proxy.this` |
| V22 | Every group in the subnets' VPC and not named `default` | precondition, `aws_db_proxy.this` |
| V8 | The ARN's resource type matches `target.type` (`db` for `instance`, `cluster` for `cluster`), before the read | precondition, `data.aws_db_instance.target` or `data.aws_rds_cluster.target` |
| V23 | Target ARN in the caller's account, partition and Region | precondition, `data.aws_db_instance.target` or `data.aws_rds_cluster.target` |
| V24 | Instance target: engine `postgres`, not a read replica, not a cluster member (pass the cluster ARN instead) | postcondition, `data.aws_db_instance.target` |
| V25 | Cluster target: engine `aurora-postgresql` or `postgres`, not Aurora Serverless v1 | postcondition, `data.aws_rds_cluster.target` |
| V26 | The target's DB subnet group is in the subnets' VPC | precondition, `aws_db_proxy.this` |
| V27 | `endpoints` need engine `aurora-postgresql` | precondition, `aws_db_proxy_endpoint.this` |
| V28 | The role policy is at most 10,240 characters | precondition, `aws_db_proxy.this` |

V28 uses the IAM quota "Role policy size can't exceed 10,240 characters" (aggregate of a role's
inline policies; IAM does not count white space), read from the
[IAM and AWS STS quotas](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_iam-quotas.html)
page on 2026-12-17. The policy is minified JSON, so its length is the counted size. 200 secrets do
not fit; at about 100 characters per ARN, roughly 90 secrets fit. When the secret ARNs are unknown at
plan, an oversized policy fails at apply in IAM (`LimitExceeded`) before the proxy is created.

## Alarms

Off by default (`alarms.create = false`). Namespace `AWS/RDS` (per-proxy metrics). Names are
`<rendered>-<key>`. All treat missing data as not breaching (some proxy metrics appear only after
the first connection). Thresholds and dimension values are module defaults, not AWS values.

| Key | Metric | Dimensions | Statistic, period, evaluation | Default threshold | What to do |
| --- | --- | --- | --- | --- | --- |
| `availability` | `AvailabilityPercentage` | `ProxyName`, `TargetGroup = default`, `TargetRole = READ_WRITE` | Average, 60 s, 5 of 5 | `< 99` | Check the database status, target health (`DescribeDBProxyTargets`), secrets and security group rules. |
| `database_connections_setup_failed` | `DatabaseConnectionsSetupFailed` | `ProxyName` | Sum, 300 s, 2 of 2 | `> 0` | Check that each secret matches a database user and password, the database is available, and subnets have free IPs. |
| `client_connections_setup_failed_auth` | `ClientConnectionsSetupFailedAuth` | `ProxyName` | Sum, 300 s, 2 of 2 | `> 0` | Check client TLS mode, IAM token and `rds-db:connect`, and the secret. |
| `connection_pool_saturation` | `100 * DatabaseConnections / MaxDatabaseConnectionsAllowed` (both Sum, 60 s, `ProxyName`) | `ProxyName` | 5 of 5 | `>= 90` | Raise `connection.max_connections_percent`, scale the database or reduce session pinning. |

Not alarmed: `ClientConnectionsNoTLS` (always 0 with TLS required), query and borrow latency and
session pinning metrics (workload-specific; add them through `observability/cloudwatch/alarm`).
`check.alarm_topic` warns when `alarms.create = true` and `alarms.sns_topic_arn = null`. Renaming a
key recreates its alarm (breaking change).

## Baseline items not provided

| Standard item | Status |
| --- | --- |
| 3.2 Backup and recovery | Exempt. RDS Proxy stores no data. Its configuration is Terraform state; recovery is re-applying this module. The [AWS Backup feature availability](https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html) page lists Amazon RDS DB instances and clusters but no RDS Proxy resource type (read 2026-12-17), so the module creates no vault or plan. Back up the database with its own module (`database/rds/postgres`, `database/rds/aurora`) and keep the secrets with `security/secrets-manager`. Restore test: destroy and re-apply in a scratch account, then connect through `endpoint`. No retention control exists. |
| 3.3 KMS | No `kms_key_arn` input: the proxy has no encryption-at-rest setting. The secrets' keys are checked instead (see Security). |
| 3.5 High availability | No `ha` object: AWS gives the proxy no HA flag. The proxy infrastructure spans AZs; the default endpoint uses two AZs chosen from the subnets. The module requires at least two subnets in two AZs (V5, V20). Use subnets in three AZs where available. |
| 3.7 Logging | No log group and no `debug_logging`. The service creates the proxy's log group itself (expected `/aws/rds/proxy/<name>`, never expires, not encrypted by this module); the name and key behaviour are recorded by sandbox step S12 before a `logging` object is added. |

## Caller key policy statements

The module changes no key policy. A key created with `security/kms` always gives the account root
`kms:*`, so the role's IAM policy written by this module is enough and no statement is needed.

| # | Principal | Actions | Conditions | `security/kms` field |
| --- | --- | --- | --- | --- |
| KP1 | The proxy role (`role_arn`), on each secret's key | `kms:Decrypt` | `kms:ViaService = secretsmanager.<region>.<dns_suffix>` is in the role's IAM policy; `security/kms` cannot render it | `decrypt_only_arns = { rds_proxy = <role_arn> }`. Optional, not recommended: only for a key whose policy lacks the root statement, as a second apply after the role exists (the role is created after the secret, which is created after the key, so a same-apply reference is a cycle; IAM propagation may need a retry, standard 05) |
| KP2 | The role that runs Terraform, on each secret's key | `kms:DescribeKey` (the inline key check) | none | `key_user_arns` or that role's IAM policy |

There is no service-principal statement: Secrets Manager calls KMS on behalf of the proxy role.

## Integration

| Contract | What the caller does |
| --- | --- |
| Proxy security group (`network.security_group_ids`) | Inbound TCP 5432 from the clients; outbound TCP 5432 to the database security group. The same group serves the endpoints. |
| Database security group | Inbound TCP 5432 from the proxy security group. The `postgres` database must exist. |
| Network ACLs | Egress on the database port and ingress on all ports between the proxy subnets (cross-AZ). |
| Subnets | Keep free IP addresses: about 10 per proxy for a `db.*.xlarge` or smaller database, up to 215 per proxy for larger classes; each endpoint uses more. RDS raises `RDS-EVENT-0243` when IPs run short (an `aws_db_event_subscription` concern). |
| Secrets (`secret_arns`) | JSON `{"username": ..., "password": ...}` of an existing database user, encrypted with a customer managed key. A database module's master user secret works when it uses a customer managed key (`master_user_secret_kms_key_id`); otherwise V17 rejects it. |
| Clients with `iam_auth = REQUIRED` | Attach `rds-db:connect` on `arn:<partition>:rds-db:<region>:<account>:dbuser:<id output>/<db_user>` to the client role; connect with `sslmode=require` or stricter to `endpoint` port 5432. |
| Alarm topic | The topic policy allows `cloudwatch.amazonaws.com` to publish (`integration/sns`). |

**Deployer IAM** (the role that runs Terraform): `iam:PassRole` on the proxy role and the IAM
actions `security/iam/role` documents; `rds:CreateDBProxy`, `ModifyDBProxy`, `DeleteDBProxy`,
`DescribeDBProxies`, `ModifyDBProxyTargetGroup`, `DescribeDBProxyTargetGroups`,
`RegisterDBProxyTargets`, `DeregisterDBProxyTargets`, `DescribeDBProxyTargets`,
`CreateDBProxyEndpoint`, `ModifyDBProxyEndpoint`, `DeleteDBProxyEndpoint`,
`DescribeDBProxyEndpoints`, `AddTagsToResource`, `RemoveTagsFromResource`, `ListTagsForResource`;
for the data sources `ec2:DescribeSubnets`, `ec2:DescribeVpcs`, `ec2:DescribeSecurityGroups`,
`secretsmanager:DescribeSecret`, `secretsmanager:GetResourcePolicy`, `kms:DescribeKey`,
`rds:DescribeDBInstances`, `rds:DescribeDBClusters`, `rds:DescribeDBSubnetGroups`. The data-source
action names are inferred from the API names, not checked against the Service Authorization
Reference; alarm actions are those of `observability/cloudwatch/alarm`.

## Known caveats and recreation risks

- **IAM eventual consistency:** the role and its policy are created in the same apply as the proxy
  (`depends_on = [module.role]`). If `CreateDBProxy` rejects the new role, run the apply again.
- **`target.type` must be known at plan; `target.arn` need not be** (see Architecture). A known
  ARN of a database that does not exist yet fails at plan (the data source is read at plan).
- **VPC Encryption Controls:** RDS Proxy cannot be used in a VPC that has encryption controls in
  Enforce mode ([RDS Proxy limitations](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy.html)). The
  module does not read the VPC's encryption control mode, so this is not checked at plan.
- **Subnet change replaces the proxy** (`vpc_subnet_ids` is ForceNew): a new endpoint hostname and
  new endpoints. Keep the `network.subnets` labels stable.
- **Rename:** changing `application`, `environment` or `name` renames the proxy in place, but the
  endpoint hostnames change and the target group, target and endpoints are replaced
  (`replace_triggered_by` the proxy `id`, as the provider docs recommend).
- **Default target group:** adopted on create; destroy is a no-op and its settings disappear with the
  proxy.
- **Connection share:** `max_connections_percent` is a share of the database's `max_connections`.
  Two proxies on one database can exhaust it; the default 100 assumes one proxy per database.
- **Pool default trap avoided:** the module always sends `max_idle_connections_percent`, as half of
  `max_connections_percent` when null, so a maximum below 50 is not rejected by AWS.
- **Unsupported AZs:** `use1-az3` and `usw1-az2` are kept in `locals.unsupported_az_ids` from the
  AWS quotas page; recheck the list each release.
- **Late checks at apply:** with IDs from the same apply, the data sources are read at apply and a
  failing check stops the apply before the proxy is created (the role may already exist).
- Not supported: MySQL, MariaDB, SQL Server, read replica targets, Aurora Serverless v1, Aurora
  global databases (not detected), cross-VPC endpoints, end-to-end IAM authentication, IPv6,
  cross-account or cross-Region secrets and targets.

## Tests

- `tests/unit.tftest.hcl`: mock provider only, plan and apply runs, every validation and late check
  with an `expect_failures` run.
- `tests/compositions/proxy`: plan-only wiring with `security/kms`, `network/vpc`,
  `security/secrets-manager` and an Aurora cluster created in the same plan; subnet, group, secret
  IDs and `target.arn` are unknown at plan.
- `tests/sandbox/integration.tftest.hcl`: real AWS, run only in a sandbox account (see the file).
- OQ19 (resolved): Terraform 1.16.0 cannot reference resources inside a child module from a root
  test. The unit test asserts the role policy on `local.role_policy_json`, the exact value passed as
  the role's only inline policy (`secrets`), and the role name on `module.role.name`. The trust policy
  (only `rds.amazonaws.com`, no conditions) is asserted in the sandbox run `s1_trust_policy` through
  the read-only helper `tests/sandbox/role-trust`.

## Quotas and limits

From [RDS Proxy quotas and limitations](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy.html)
and [Working with RDS Proxy endpoints](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy-endpoints.html).
Account quotas are not checked at plan.

| Limit | Value |
| --- | --- |
| Proxies per account and Region | 20 |
| Secrets per proxy | 200 (the role policy limit, V28, is lower in practice) |
| Additional endpoints per proxy | 20 (each is an interface endpoint in the VPC quota and adds cost) |
| Proxy and endpoint name length | 63 characters |
| Role inline policy size | 10,240 characters ([IAM quotas](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_iam-quotas.html)) |

## AWS references

[RDS Proxy](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy.html) (quotas, PostgreSQL limits),
[How RDS Proxy works](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy.howitworks.html),
[Network prerequisites](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy-network-prereqs.html),
[Setting up IAM](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy-iam-setup.html),
[Creating a proxy](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy-creating.html),
[Connecting through a proxy](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy-connecting.html),
[Monitoring RDS Proxy](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy.monitoring.html),
[CreateDBProxy](https://docs.aws.amazon.com/AmazonRDS/latest/APIReference/API_CreateDBProxy.html),
[ConnectionPoolConfiguration](https://docs.aws.amazon.com/AmazonRDS/latest/APIReference/API_ConnectionPoolConfiguration.html),
[UserAuthConfig](https://docs.aws.amazon.com/AmazonRDS/latest/APIReference/API_UserAuthConfig.html),
[CreateDBProxyEndpoint](https://docs.aws.amazon.com/AmazonRDS/latest/APIReference/API_CreateDBProxyEndpoint.html),
[Secrets Manager encryption](https://docs.aws.amazon.com/secretsmanager/latest/userguide/security-encryption.html),
[DescribeSecret](https://docs.aws.amazon.com/secretsmanager/latest/apireference/API_DescribeSecret.html).
Provider: `hashicorp/aws` 6.75.0 `aws_db_proxy`, `aws_db_proxy_default_target_group`,
`aws_db_proxy_target`, `aws_db_proxy_endpoint`.
