# AWS Secrets Manager Secret Module

Creates one Secrets Manager secret named `<application>-<environment>-<name>`, encrypted with the
caller's customer managed KMS key. Optionally it writes the secret value through a write-only
argument (the value never reaches plan or state), attaches a resource policy that lets listed
same-account roles read the value, and turns on rotation with a caller-owned Lambda function. It
is the store other modules and applications read credentials from, by ARN.

### Architecture & Managed Resources

This table stands in for the architecture diagram from the standard 11 template.

| Resource | File | Created when |
| --- | --- | --- |
| `aws_secretsmanager_secret.this` | `secret.tf` | Always |
| `aws_secretsmanager_secret_version.this["this"]` (write-only value) | `version.tf` | `secret_string_wo_version` is set (and with it `secret_string_wo`) |
| `aws_secretsmanager_secret_policy.this["this"]` (`block_public_policy = true`) | `policy.tf` | `reader_role_arns` is non-empty |
| `aws_secretsmanager_secret_rotation.this["this"]` (Lambda rotation) | `rotation.tf` | `rotation.create = true` |
| `data.aws_caller_identity.current`, `data.aws_partition.current`, `data.aws_kms_key.this` | `data.tf` | Always (inline key check, same-account check on readers) |

There is no top-level `create`. The secret is always created. The version, the resource policy
and the rotation each have their own switch: the counter, a non-empty map and `rotation.create`.
Optional singletons use `for_each` over `toset(["this"])`, so their addresses end in `["this"]`.

**Owned and referenced resources.** Owned: everything in the table. Referenced (inputs, never
created): the KMS key (`kms_key_arn`), the reader roles (`reader_role_arns`), and the rotation
function (`rotation.lambda_arn`) with its resource policy and execution role. Out of scope:
creating a KMS key, a role, a rotation function or its `aws_lambda_permission`; reading a value
(`data "aws_secretsmanager_secret_version"` is not used, standard 06); binary values
(`secret_binary` would be stored in state); replication to other Regions; managed external
secrets (`type`); `aws_secretsmanager_tag` (meant for secrets created elsewhere, and it fights the
secret's own `tags`); account-wide or Region-wide Secrets Manager settings; alarms.

**Writing the value (write-only).** `secret_string_wo` is an ephemeral, sensitive input passed to
the provider's write-only `secret_string_wo` argument. Terraform sends it to `PutSecretValue` and
keeps it out of plan and state; only the integer counter `secret_string_wo_version` is stored.

- Set both or neither. While the counter is set, pass the value on every plan and apply (the
  provider requires both together).
- Terraform cannot see the value, so a new value without a new counter is ignored (no drift is
  shown). Bump the counter to write a new value: the version resource is replaced and the new
  version becomes `AWSCURRENT`. The counter must be a literal or another value known at plan.
- Use an ephemeral source: an `ephemeral` resource (for example
  `ephemeral "aws_secretsmanager_random_password"`) or an ephemeral variable. A value from a
  managed resource attribute, a tfvars file or a plain variable is stored in state or on disk by
  that source; the module cannot detect this.
- Do not bump the counter more than about once every 10 minutes: each write is a new version and
  Secrets Manager keeps up to 100 unlabeled versions (see Quotas).
- With rotation on, keep the counter fixed after the first apply. Bumping it overwrites the value
  the rotation function wrote, and the credential in the target system no longer matches.

**Rotation.** `aws_secretsmanager_secret_rotation` with `rotation_lambda_arn`, one of
`automatically_after_days` or `schedule_expression`, an optional `duration`, and
`rotate_immediately` (module default `false`; the provider default is `true`). `rotation_enabled`
is left unset (it is for secrets whose rotation AWS manages). The resource depends on the
version, so the first value is written before rotation is configured.

- There is no default schedule; the caller sets one. The examples use a weekly `cron()`; 30 days
  (`automatically_after_days = 30`) is a common starting point.
- Schedules are UTC. Rotation windows start on the hour; with `rate()` the window starts at
  midnight. A secret rotates at most every 4 hours. Changing an existing `rate()` schedule can
  leave an earlier rotation pending; prefer `cron()` when the time of day matters.
- With `rotate_immediately = false`, Secrets Manager runs the function's `testSecret` step at
  apply (it creates and removes an `AWSPENDING` version). The function and its resource policy must
  already work at apply. With `true`, the secret rotates at apply.
- The first real rotation can invalidate the old credential. Consumers must already read the
  secret from Secrets Manager (and cache it no longer than the rotation interval) before rotation
  is turned on.
- Removing the rotation (or destroying the module) calls `CancelRotateSecret`.
- The caller owns the function, its resource policy and its execution role (see Rotation function
  requirements below). Pass `rotation.lambda_arn = aws_lambda_permission.<name>.function_name`
  (with `function_name` set to the function ARN): the reference orders the rotation after the
  permission. Do not add a module-level `depends_on`; it defers the module's data sources (the
  inline key check and the reader account check) from plan to apply. The provider retries
  `AccessDeniedException` while the permission propagates.

**Backup and recovery (standard 3.2).** AWS Backup does not list Secrets Manager on its feature
availability page
(<https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html>), so the
module creates no vault or plan. Native recovery is used instead: `secret.recovery_window_in_days`
(default 30, allowed 0 or 7 to 30) keeps a deleted secret restorable with `RestoreSecret`, and
Secrets Manager keeps the previous value as `AWSPREVIOUS` after each write or rotation. `0` deletes
the secret at once with no recovery.

**High availability (standard 3.5).** A secret is a regional resource with no AZ setting; AWS runs
it across AZs in the Region. There is no `ha` input. Cross-Region copies (replication) are not
supported by this module; a stack that needs one in another Region creates a second secret there.

**Alarms (standard 3.1): exempt.** There is no `alarms` input and no `alarm_arns` output. The
`AWS/SecretsManager` namespace publishes only an account-wide `SecretCount`; no per-secret metric
exists to alarm on. Per-secret health comes from rotation events that Secrets Manager sends through
CloudTrail to EventBridge (`RotationFailed`, `RotationAbandoned`, `TestRotationFailed`,
`RotationSucceeded`). Recommended: in the calling stack, create an EventBridge rule with
`integration/eventbridge` that matches `source = ["aws.secretsmanager"]`,
`detail-type = ["AWS Service Event via CloudTrail"]`, `detail.eventName = ["RotationFailed",
"RotationAbandoned", "TestRotationFailed"]` and this secret's ARN, and target an SNS topic from
`integration/sns`. The module does not create it.

### Security & Compliance Guardrails

- **Encryption at rest.** Every version is encrypted with `kms_key_arn`, which is required. There
  is no fallback to the AWS managed key `aws/secretsmanager`. The input accepts a key ARN or key ID
  (no alias); the secret's `kms_key_id` is always set to the key ARN read back from KMS. The module
  never creates a key, key policy, alias or grant.
- **Inline key check** (`data.tf`, standard 3.3). Postconditions on `data.aws_kms_key.this`:
  (1) enabled; (2) `key_manager = CUSTOMER`; (3) `key_spec` in `["SYMMETRIC_DEFAULT"]` (Secrets
  Manager supports only symmetric encryption keys); (4) `key_usage = ENCRYPT_DECRYPT`; (5) the key
  is in the caller's account. Multi-Region keys and keys in an external key store are allowed (an
  external key store can be slower and less available). The key's Region is not checked; a key in
  another Region fails at apply. No data source returns a key policy, so the module cannot verify
  the statements below.
- **The value never reaches state.** Only the write-only argument is used; `secret_string` and
  `secret_binary` are never set; no data source reads the value; the input is ephemeral and
  sensitive; validation messages never print it; no output holds or derives from it. The unit test
  asserts that state holds no value.
- **Resource policy.** Written only from `reader_role_arns`, with `jsonencode` in `locals.tf`: one
  statement `ReaderRoles`, `Allow`, principal the listed role ARNs, action
  `secretsmanager:GetSecretValue`. **`*` case:** `Resource` is `"*"`, which in a secret's resource
  policy means only the secret the policy is attached to (the AWS documented form). Each ARN must
  be an IAM role ARN (validation names the bad map key), and each must be in the caller's account
  and partition (precondition at plan; cross-account readers are not supported). The policy is sent
  with `block_public_policy = true`. `PutResourcePolicy` replaces the whole policy, so statements
  added outside Terraform are removed on the next apply. A same-account reader can skip this
  policy if its own IAM policy allows `GetSecretValue` on `arn`.
- **IAM.** The module creates no role, so there is no `permissions_boundary_arn` input and no
  `role_arn` output. No guardrails (SCP, RCP or deny statements) are added.
- **Tag-based access.** IAM policies that use `aws:ResourceTag` or `secretsmanager:ResourceTag`
  conditions see the four governance tags and the caller's `tags`. Anyone who can tag the secret
  can change such access; restrict `secretsmanager:TagResource` and `UntagResource` in the stack.
- **Plan-time validation** (standard 8.9). Each rule fails at plan with a message naming the values
  given (never the secret value) and has an `expect_failures` test:
  `application` and `name` use the secret name characters `0-9 A-Z a-z / _ + = . @ -`; rendered
  name at most 256 characters; `environment` is `dev`, `staging` or `prod`; `tags` at most 46
  distinct keys counting the 4 governance tags, key and value length and characters, no `aws:`
  prefix; `kms_key_arn` is a key ARN or key ID;
  `secret.description` at most 2048 characters; `secret.recovery_window_in_days` 0 or a whole
  number from 7 to 30; `secret_string_wo` at least 1 character and at most 65,536 bytes (UTF-8; 32,768 two-byte characters pass, 32,769 fail); value and counter set together;
  counter a whole number; `reader_role_arns` values are IAM role ARNs; `rotation.lambda_arn` is a
  Lambda function ARN (optionally with a version or alias); `rotation.create = true` needs
  `lambda_arn` and exactly one of `automatically_after_days` or `schedule_expression`;
  `automatically_after_days` a whole number from 1 to 1000; `schedule_expression` is
  `rate(<N> hour|hours|day|days)` or `cron(0 <hours> <day-of-month> <month> <day-of-week> *)`;
  `rate()` in hours at least 4; `rate()` in days at most 999; `cron()` with exactly one of
  day-of-month or day-of-week as `?`; `cron()` fire hours (number, list, range or step, 0 to 23)
  at least 4 hours apart, counting across midnight (a single 3-hour gap fails, and so does
  `cron(0 2,23 * * ? *)`, whose only short gap is 23 to 2 across midnight); `duration` is `<N>h`
  with N from 1 to 24; with an hourly `rate()`, `duration` at most N hours. Preconditions on the
  policy (at plan): readers in the caller's account and partition; policy at most 20,480
  characters. Data postconditions: the five key checks.
  Not checked: the overlap of `duration` with a `cron()` or day schedule (AWS rejects a window that
  runs into the next one or the next UTC day; sandbox), a `rate()` in hours above one day, and
  whether a rotation function is in the same Region and account. The `cron()` hour check is
  conservative: it counts the gap from the last hour to the first hour of the next day even when
  the day fields skip that day (for example `cron(0 1,22 ? * SUN *)` is rejected).
- **AWS references.** Security best practices
  <https://docs.aws.amazon.com/secretsmanager/latest/userguide/best-practices.html>; encryption
  <https://docs.aws.amazon.com/secretsmanager/latest/userguide/security-encryption.html>; resource
  policies
  <https://docs.aws.amazon.com/secretsmanager/latest/userguide/auth-and-access_resource-policies.html>;
  rotation schedules
  <https://docs.aws.amazon.com/secretsmanager/latest/userguide/rotate-secrets_schedule.html>;
  rotation function permissions
  <https://docs.aws.amazon.com/secretsmanager/latest/userguide/rotating-secrets-required-permissions-function.html>;
  Lambda rotation <https://docs.aws.amazon.com/secretsmanager/latest/userguide/rotate-secrets_lambda.html>;
  `RotationRulesType`
  <https://docs.aws.amazon.com/secretsmanager/latest/apireference/API_RotationRulesType.html>;
  `PutResourcePolicy`
  <https://docs.aws.amazon.com/secretsmanager/latest/apireference/API_PutResourcePolicy.html>;
  `PutSecretValue`
  <https://docs.aws.amazon.com/secretsmanager/latest/apireference/API_PutSecretValue.html>;
  `CreateSecret` <https://docs.aws.amazon.com/secretsmanager/latest/apireference/API_CreateSecret.html>;
  `RotateSecret` <https://docs.aws.amazon.com/secretsmanager/latest/apireference/API_RotateSecret.html>;
  CloudWatch metrics
  <https://docs.aws.amazon.com/secretsmanager/latest/userguide/monitoring-cloudwatch.html>; quotas
  <https://docs.aws.amazon.com/secretsmanager/latest/userguide/reference_limits.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.17.0` (ephemeral input and write-only argument) |
| `hashicorp/aws` | `>= 6.75.0` |

Validated against `hashicorp/aws` **6.75.0** with Terraform 1.17.3 (mock provider; no live AWS
run). The module declares no `provider` block and no `region` input; the calling stack's provider
sets the Region. It calls no child module.

## Usage Examples

### Minimal Working Example

An empty secret with a 30-day recovery window. Write the value later with `secret_string_wo`.

```hcl
module "secret" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "db"
  kms_key_arn = module.kms.arn
}
```

### Complete Production Example

A generated password written once, one reader role, and weekly rotation by a caller-owned
function. The full file, with the key and the Lambda permission, is `examples/complete/main.tf`.

```hcl
ephemeral "aws_secretsmanager_random_password" "db" {
  password_length     = 32
  exclude_punctuation = true
}

resource "aws_lambda_permission" "rotation" {
  statement_id   = "AllowSecretsManagerRotation"
  action         = "lambda:InvokeFunction"
  function_name  = var.rotation_lambda_arn
  principal      = "secretsmanager.amazonaws.com"
  source_account = data.aws_caller_identity.current.account_id
}

module "secret" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "db"
  kms_key_arn = module.kms.arn

  tags = {
    DataClassification = "confidential"
  }

  secret = {
    description             = "Orders database password."
    recovery_window_in_days = 30
  }

  secret_string_wo         = ephemeral.aws_secretsmanager_random_password.db.random_password
  secret_string_wo_version = 1

  reader_role_arns = {
    api = var.reader_role_arn
  }

  # The permission's function_name is the function ARN; the reference orders the rotation after it.
  rotation = {
    create              = true
    lambda_arn          = aws_lambda_permission.rotation.function_name
    schedule_expression = "cron(0 2 ? * SUN *)"
    duration            = "3h"
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the secret name and the `Application` tag. Characters `0-9 A-Z a-z / _ + = . @ -`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; last part of the secret name. Characters `0-9 A-Z a-z / _ + = . @ -`. Rendered name at most 256 characters. A change replaces the secret. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric KMS key ARN or key ID in the caller's account (no alias). Encrypts every version. | `string` | **Required** | Yes |
| `tags` | Additional tags. At most 46 distinct keys counting the 4 governance tags; keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and `_ . : / = + @ -`; no `aws:` prefix. Governance tags win. | `map(string)` | `{}` | No |
| `secret` | `description` (null; at most 2048 characters), `recovery_window_in_days` (30; 0 or 7 to 30). | `object({...})` | `{}` | No |
| `secret_string_wo` | Secret value. Ephemeral, sensitive, write-only (never in plan or state). At least 1 character, at most 65,536 bytes (UTF-8). Set with `secret_string_wo_version`; pass it on every run while the counter is set. | `string` (ephemeral) | `null` | No |
| `secret_string_wo_version` | Whole-number counter for `secret_string_wo`; set if and only if the value is set. Bump to write a new value. Keep fixed once rotation is on. | `number` | `null` | No |
| `reader_role_arns` | Label to IAM role ARN in the caller's account and partition. Non-empty: resource policy granting `secretsmanager:GetSecretValue`. | `map(string)` | `{}` | No |
| `rotation` | `create` (false), `lambda_arn` (null), `automatically_after_days` (null; 1 to 1000), `schedule_expression` (null; `rate()` or `cron()`, at most every 4 hours), `duration` (null; `1h` to `24h`), `rotate_immediately` (false). With `create = true`: `lambda_arn` and exactly one of days or schedule. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Secret ID (the secret ARN). | No |
| `arn` | Secret ARN, with the six-character suffix AWS adds. Use it, not the name, in IAM policies. | No |
| `name` | Secret name `<application>-<environment>-<name>`. | No |
| `kms_key_arn` | Key ARN read back from KMS; never null. | No |
| `version_id` | Version ID written from `secret_string_wo`; null when no counter is set. Holds no part of the value. | No |

There is no `endpoint` (a secret has none), no `role_arn` (no role is created), no `alarm_arns`
(alarms exempt) and no `backup_plan_arn` (exempt). No output holds the value.

## Caller key policy statements

The module never changes the key policy. Secrets Manager calls KMS with the identity of the caller
of each Secrets Manager API, so no service principal statement is needed. Add these when you create
the key with `security/kms`, or grant them in the principals' IAM policies (the key policy's account
root statement makes IAM grants effective). `<region>` is the secret's Region, `<account>` the
account ID and `<secret ARN>` the `arn` output.

| # | Principal | Actions | Recommended conditions | `security/kms` input |
| --- | --- | --- | --- | --- |
| KP1 | The role that runs Terraform | `kms:GenerateDataKey`, `kms:Decrypt` (create, write value, validate the key); `kms:Encrypt` when changing `kms_key_arn` | `kms:ViaService = secretsmanager.<region>.amazonaws.com`, `kms:CallerAccount = <account>` | `key_user_arns`, or the role's IAM policy |
| KP2 | Each reader role (`reader_role_arns`) | `kms:Decrypt` | `kms:ViaService = secretsmanager.<region>.amazonaws.com`; `kms:EncryptionContext:SecretARN = <secret ARN>` | `decrypt_only_arns` |
| KP3 | The rotation function's execution role | `kms:Decrypt`, `kms:DescribeKey`, `kms:GenerateDataKey` | `kms:EncryptionContext:SecretARN = <secret ARN>` | `key_user_arns`, or the role's IAM policy |

`security/kms` writes `key_user_arns` and `decrypt_only_arns` statements without conditions; it
cannot express `kms:ViaService`, `kms:CallerAccount` or the encryption-context condition for role
principals. The table lists the conditioned form for callers who write those statements in IAM
policies instead (spec OQ13).

Do not put a role in the key policy in the same apply that creates the role: the first apply can
fail with an invalid-principal error (standard 5, IAM eventual consistency). Create the role first,
or re-run `terraform apply`.

## Rotation function requirements (caller owned)

- **Resource policy** on the function: principal `secretsmanager.amazonaws.com`, action
  `lambda:InvokeFunction`, condition `aws:SourceAccount = <account>` (`aws_lambda_permission` with
  `source_account`). Set `function_name` to the function ARN and pass
  `aws_lambda_permission.<name>.function_name` as `rotation.lambda_arn`, so the rotation is
  created after the permission without a module-level `depends_on`.
- **Execution role**: `secretsmanager:DescribeSecret`, `GetSecretValue`, `PutSecretValue` and
  `UpdateSecretVersionStage` on `<secret ARN>`; `secretsmanager:GetRandomPassword` on `*` (**`*`
  case**: the API has no resource; AWS documents it this way); KP3 on the key; and the
  network permissions the function needs if it runs in a VPC.
- The function must be in the secret's Region. Whether a qualified (version or alias) or
  cross-account function ARN works is not confirmed (spec OQ22; sandbox).

## Integration

- Consumers read the secret by `arn` (with `GetSecretValue` from `reader_role_arns` or their own
  IAM policy, plus KP2). Do not build ARNs from the name: AWS appends a random suffix, and a name
  that itself ends in a hyphen and six characters can be mistaken for a partial ARN.
- Pass the `arn` output to other modules (for example a database or container module that takes a
  secret ARN). Never pass the value.
- Do not manage this secret's resource policy, rotation or value elsewhere (for example a second
  `aws_secretsmanager_secret_policy` or `aws_secretsmanager_secret_version`); they overwrite each
  other.

## Known caveats and recreation risks

- **Name (R3).** `name`, `application` and `environment` form the secret name, which is ForceNew.
  A change creates a new secret with a new ARN and schedules the old one for deletion; consumers
  that use the old ARN lose access, and the new secret has no value until the counter writes it.
  A secret whose name is still scheduled for deletion blocks a new secret with the same name (for
  example destroy and re-apply, or a rename back). To free a name at once: set
  `secret.recovery_window_in_days = 0`, apply, then destroy or rename.
- **Counter (R4, R5).** A value change without a counter bump is invisible. A bump overwrites a
  rotated value.
- **Rotation (R6, R7).** See Rotation above. A missing or late Lambda permission fails the apply
  after the provider's retry window; re-run `terraform apply`.
- **Key (R9).** A disabled or deleted key makes the secret unreadable, and the next plan fails the
  key check. Changing `kms_key_arn` re-encrypts only `AWSCURRENT`, `AWSPENDING` and `AWSPREVIOUS`,
  and only if the deploying role can decrypt with the old key; older versions stay on the old key.
  Keep the old key enabled until no version uses it, and write a new version to move the current
  value to the new key.
- **Deletion (R10).** Destroy schedules deletion after `secret.recovery_window_in_days` (30 by
  default). `0` deletes the value permanently at once.
- **Resource policy (R8).** Out-of-band statements are removed on apply. A reader role created in
  the same apply can fail `PutResourcePolicy` until IAM has propagated it; re-run
  `terraform apply`.
- **Tags (R12).** Tag changes can change tag-based access; see Security.

## Quotas and limits

Not checked at plan except where noted; see
<https://docs.aws.amazon.com/secretsmanager/latest/userguide/reference_limits.html>.

| Quota | Value |
| --- | --- |
| Secret value size | 65,536 bytes (checked at plan, UTF-8 byte length) |
| Resource policy size | 20,480 characters (checked at plan) |
| Versions per secret | About 100 unlabeled versions are kept; versions under 24 hours old are not removed |
| `PutSecretValue` sustained rate | Recommended at most once every 10 minutes per secret |
| `PutSecretValue`, `UpdateSecret`, `UpdateSecretVersionStage` combined | 50 per second per Region |
| `RotateSecret` and `CancelRotateSecret` combined | 50 per second per Region |
| Resource policy APIs combined | 50 per second per Region |
| Tags per secret | 50 (the module uses 4 and caps caller plus governance tags at 46, leaving room for the stack's `default_tags`; checked at plan) |
| Rotation interval | At least every 4 hours, at most 999 days (`rate()`); `automatically_after_days` 1 to 1000 |

## Cost

Each secret is billed per month, and API calls are billed per 10,000 calls. Rotation invokes the
caller's Lambda function (billed separately). KMS requests made on behalf of Secrets Manager are
billed to the key's account.
