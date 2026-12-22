# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- The limit of 10,240 characters for the role policy is now checked by `security/iam/role`.

Breaking rewrite of `database/rds/proxy` to the AWS module standard. No `moved` or `removed`
blocks are provided: plan for the recreation listed below before upgrading an existing proxy.

### Breaking changes

- Requires `hashicorp/aws >= 6.75.0` with no upper bound (was `>= 6.0.0, < 7.0.0`) and Terraform
  `>= 1.9.0`.
- PostgreSQL only: `engine_family` is removed and fixed to `POSTGRESQL`. MySQL, MariaDB and SQL
  Server proxies are no longer supported.
- `kms_key_arn` is removed. The key of each secret is read from the secret and checked (enabled,
  customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account). A secret encrypted with
  the AWS managed key `aws/secretsmanager` is now rejected.
- `vpc_id`, `vpc_subnet_ids` and `allowed_cidr_blocks` are replaced by `network`
  (`subnets`: label to subnet ID, at least two in two AZs; `security_group_ids`: caller-owned
  groups). The module no longer creates security groups.
- `db_instance_identifier` is replaced by `target = { type, arn }`: `type` is `instance` or
  `cluster` and must be known at plan; `arn` is the instance (`...:db:<id>`) or cluster
  (`...:cluster:<id>`) ARN, may be unknown at plan (a database created in the same apply), and must
  match `type`.
- `auth_blocks` is replaced by `secret_arns` (label to secret ARN, 1 to 200) and `auth`
  (`iam_auth`, default `REQUIRED`, was `DISABLED`; `client_password_auth_type`, default
  `POSTGRES_SCRAM_SHA_256`). `auth_scheme` (always `SECRETS`), `description` (now the label) and
  `username` (the secret holds it) are no longer inputs.
- `idle_client_timeout` and `connection_pool_config` are replaced by `connection`. When
  `max_idle_connections_percent` is null the module sends half of `max_connections_percent`.
  `session_pinning_filters` is removed (PostgreSQL does not support it).
- `debug_logging`, `default_auth_scheme` (fixed `NONE`), `endpoint_network_type` and
  `target_connection_network_type` (IPv4 only) are removed.
- `endpoints` entries shrink to `{ target_role }` (default `READ_ONLY`, was `READ_WRITE`);
  `vpc_subnet_ids`, `allowed_cidr_blocks` and `tags` per endpoint are removed. Endpoints use the
  proxy's subnets and `network.security_group_ids`, and need an Aurora PostgreSQL cluster target.
- `name` is required (was optional). `application` and `name` must be lowercase letters, digits and
  single hyphens; the proxy name `<application>-<environment>-<name>` is at most 63 characters.
  `environment` accepts only `dev`, `staging` or `prod`.
- Tags: governance tags (`Application`, `Environment`, `Name`, `ManagedBy = "Terraform"`) now win
  over `tags`; `ManagedBy` is new; at most 46 caller tags.
- Proxy role policy: `secretsmanager:DescribeSecret` is dropped; `kms:Decrypt` now targets each
  secret's key with `kms:ViaService = secretsmanager.<region>.<dns_suffix>` (it was unconditioned
  on the single input key).

### Destroyed and recreated

- `aws_security_group.this` and `aws_security_group.endpoint[*]` are destroyed (no replacement; pass
  your own groups in `network.security_group_ids`). Their `0.0.0.0/0` egress rules go with them.
- `aws_iam_role.rds_proxy` (`<rendered>-proxy-role`) and `aws_iam_role_policy.rds_proxy_secrets` are
  destroyed; the role is now `module.role` from `security/iam/role`, named `<rendered>-proxy` (above
  64 characters: 58 characters, `-`, and a 5-character hash), with exclusive ownership of its
  inline policies and attachments.
- The proxy's `role_arn` and `vpc_security_group_ids` change in place.
- `aws_db_proxy_target.this` and `aws_db_proxy_default_target_group.this` are replaced
  (`replace_triggered_by` the proxy `id`); `aws_db_proxy_endpoint.this[*]` is replaced because its
  subnets (now the proxy's, ForceNew) and groups change.
- The proxy name stays `<application>-<environment>-<name>` for a caller who passed `name` (rename
  is in place). A caller who passed no `name` (old name `<application>-<environment>`) gets a
  renamed proxy and a new endpoint hostname.

### Added

- `secret_arns` with plan-time and apply-time checks (account, partition, Region, key), and target
  checks (engine `postgres` or `aurora-postgresql`, no replica, no cluster member, no Aurora
  Serverless v1, same VPC). Aurora PostgreSQL and Multi-AZ DB cluster targets.
- Network checks: one VPC, at least two AZs, no unsupported AZ, default tenancy, groups in the VPC
  and not `default`.
- Alarms (`availability`, `database_connections_setup_failed`,
  `client_connections_setup_failed_auth`, `connection_pool_saturation`) through
  `observability/cloudwatch/alarm`, off by default.
- `permissions_boundary_arn` for the proxy role.
- Outputs `id` (`prx-...`), `name`, `role_arn`, `endpoints`, `alarm_arns`; `arn` and `endpoint`
  stay.
- `examples/minimal`, `examples/complete`, a plan-only composition test and a sandbox test (with a
  read-only helper, `tests/sandbox/role-trust`, that checks the role's trust policy).

### Migration notes

1. Create the proxy security group (inbound 5432 from clients, outbound 5432 to the database group)
   and pass it in `network.security_group_ids`; map the subnet list to labels, for example
   `{ for i, id in var.subnet_ids : "az${i}" => id }`.
2. Move each `auth_blocks[*].secret_arn` into `secret_arns` under a stable label. Make sure every
   secret uses a customer managed symmetric key in the same account and Region.
3. Replace `db_instance_identifier` with `target = { type = "instance", arn = <instance ARN> }`,
   or `target = { type = "cluster", arn = <cluster ARN> }` for Aurora.
4. Clients that use passwords: set `auth = { iam_auth = "DISABLED" }`, or grant them
   `rds-db:connect` on the proxy (`id` output) and switch them to IAM tokens.
5. Expect the security groups and role to be destroyed and recreated; if `CreateDBProxy` or
   `ModifyDBProxy` rejects the new role because of IAM propagation, apply again.
