# AWS KMS Multi-Region Replica Key Module

Creates one multi-Region replica of an existing multi-Region primary KMS key, in the Region of the
caller's `aws.replica` provider, with its own alias. It never creates a primary key. The primary stays
in `security/kms` in its own Region, and this module does not change it.

Built against Terraform 1.17.3 and `hashicorp/aws` v6.75.0. Not validated in this change (see the
CHANGELOG).

### Architecture & Managed Resources

```text
primary Region (default provider)                 replica Region (aws.replica provider)
  security/kms  -> aws_kms_key (multi_region)        aws_kms_replica_key.this  (own key policy, tags)
  primary_key_arn  ---- ReplicateKey ----------->    aws_kms_alias.replica     alias/<app>-<env>-<name>
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_kms_replica_key.this` | Owned | In the `aws.replica` Region. Its own key policy, deletion window and tags. |
| `aws_kms_alias.replica` | Owned | In the replica Region, `alias/<application>-<environment>-<name>`. |
| `data.aws_kms_key.primary` | Read | Inline key check (standard 03 section 3.3, plus `multi_region = true`). |
| `data.aws_region.primary`, `data.aws_region.replica`, `data.aws_caller_identity.current` | Read | Region and account checks. |
| Primary key and its key policy | Referenced | Created and owned by `security/kms`. Its policy must allow the replication (see below). |

### Security & Compliance Guardrails

- **Replica only.** The module has no `aws_kms_key` resource and no input that creates a primary.
- **Same key checks as a service module.** The primary must be enabled, customer managed, symmetric
  (`SYMMETRIC_DEFAULT`), `ENCRYPT_DECRYPT`, in the caller's account, and multi-Region. Any failure stops
  the plan.
- **Two Regions.** The primary ARN's Region must equal the default provider's Region, and the
  `aws.replica` Region must differ from it. Both are checked at plan.
- **Bypass protection stays on.** `bypass_policy_lockout_safety_check` is always false.
- **Key policy.** The replica has its own policy. With `policy` null the provider default applies. The
  module does not write statements for other principals. Pass a JSON policy to restrict it.
- **No secrets.** The module has no secret inputs.

### Primary key policy requirement

A replica is created by `ReplicateKey` on the primary. The primary's key policy must allow the caller
to replicate it. `security/kms` grants this to its administrators through `multi_region = true`
(`kms:ReplicateKey` in the administrator statement). The role that runs this module must hold `kms:ReplicateKey` on
the primary, or the replica call fails at apply.

### Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

Providers: the default provider is the primary Region. The caller passes `aws.replica` for the replica
Region (`configuration_aliases = [aws.replica]`).

### Usage Examples

Both examples reference the public Git source with `?ref=<version>`. Replace `<version>` with the
release tag your stack pins (for example `aws/security/kms-multi-region/v1.0.0`).

#### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf).

#### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf).

### Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name, part of the alias. | `string` | **Required** | Yes |
| `environment` | Environment label: dev, staging or prod. | `string` | **Required** | Yes |
| `name` | Key name part, so the alias is `alias/<application>-<environment>-<name>`. | `string` | **Required** | Yes |
| `primary_key_arn` | ARN of the existing multi-Region primary key (`mrk-` ID). | `string` | **Required** | Yes |
| `deletion_window_in_days` | Waiting period before replica deletion, 7 to 30. | `number` | `30` | No |
| `description` | Replica description. Null renders `Replica of <primary_key_arn>`. | `string` | `null` | No |
| `policy` | Replica key policy JSON. Null uses the provider default. | `string` | `null` | No |
| `tags` | Caller tags, at most 46, no `aws:` keys. | `map(string)` | `{}` | No |

### Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `replica_key_arn` | ARN of the replica key. | No |
| `replica_key_id` | ID of the replica key (`mrk-...`). | No |
| `replica_alias_arn` | ARN of the replica alias. | No |

### Ownership and lifecycle boundaries

- The module owns the replica key and its alias. Removing the module sets the replica to pending
  deletion after the deletion window.
- The primary is never changed. Deleting the primary is `security/kms`'s responsibility, and it
  deletes replicas too.
- Changing `primary_key_arn` replaces the replica.

### Known caveats

- The first apply can fail if the caller's role was created in the same apply and is named in the
  primary key policy. Retry after the role exists (standard 05, IAM eventual consistency).
- Replica quotas and the set of Regions a key can be replicated to are not checked at plan.
