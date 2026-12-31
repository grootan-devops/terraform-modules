# AWS Secrets Manager Module

Creates one empty secret in Secrets Manager, and decides who may read it, with which key it is encrypted, where copies are and
how it rotates. **It never takes, reads or changes the value.** You store the value yourself, and other modules get the ARN.

With only the required inputs you get a secret without a value, encrypted with your KMS key, that you can restore for 7 days
after a delete. Nobody outside the account can read it.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `data` |
| Create it | One for each login or set of values that the same readers may see |
| Price while idle | Each secret by the month |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the value |
| `reader_arns` | `security/iam/role` `arn` | Roles of other accounts that may read it. Roles of this account use `reader_policy_json`, and `compute/ecs` adds the right by itself |
| `writer_arns` | `security/iam/role` `arn` | Who may change it |
| `rotation.lambda_arn` | `compute/lambda` `alias_arn` | Changes the value regularly |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a deletion or failed rotation |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | 27 inputs of other modules, such as `ai/agentcore/agent` `api_keys[*].secret_arn`, `ai/agentcore/gateway` `api_keys[*].secret_arn`, `ai/agentcore/gateway` `oauth_clients[*].secret_arn`, `ai/knowledge-base` `data_sources[*].connector.secret_arn`, `ai/knowledge-base` `store.aurora.secret_arn`, `analytics/firehose` `destination.redshift.secret.arn`, `analytics/glue` `connections[*].secret.arn`, `analytics/redshift` `data_access.secret_arns`. All are in `catalog.json` |
| `reader_policy_json` | `compute/ec2` `inline_policies`, `compute/lambda-microvm` `execution_role.inline_policies`, `security/iam/role` `inline_policies[*].json` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `recovery_window_in_days` | `7` | `7` | `30` | `30` |

Terraform never knows the value: put it in by hand or with a pipeline. Each environment has its own secrets.

## Architecture & Managed Resources

```mermaid
flowchart LR
  kms[security/kms] -->|kms_key_arn| secret[aws_secretsmanager_secret.this]
  person[A person or your CI/CD] -->|stores the value| secret
  access["reader_arns, writer_arns, policy_statements"] --> policy["aws_secretsmanager_secret_policy.this[0]"] --> secret
  function[Your Lambda function] -->|rotation.lambda_arn| rotation["aws_secretsmanager_secret_rotation.this[0]"] --> secret
  secret -->|replicas| copy[Copy in another Region]
  secret -->|events| rule["aws_cloudwatch_event_rule.alert[label]"] --> sns[Your SNS topic]
  secret -->|arn| other[Module that needs the secret]
  secret -->|reader_policy_json, writer_policy_json| role[security/iam/role]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_secretsmanager_secret.this` | Always | `application`, `environment`, `name`, `secret_name`, `description`, `encryption`, `kms_key_arn`, `recovery_window_in_days`, `replicas`, `overwrite_replicas` |
| `aws_secretsmanager_secret_policy.this[0]` | With one of the three inputs | `reader_arns`, `writer_arns`, `policy_statements` |
| `aws_secretsmanager_secret_rotation.this[0]` | With `rotation` | `rotation` |
| `aws_lambda_permission.rotation[0]` | With `rotation` | Lets Secrets Manager call your function, only for this secret |
| `aws_cloudwatch_event_rule.alert["<label>"]` and its target | One for each entry | `alerts` |

The rotation waits for the permission on the function, because AWS tries the function at once.

### Store the value

Terraform makes the secret, you fill it. The value is then in no Terraform code, plan or state.

1. Apply. Take the ARN from the output `arn`.
2. Store the value in the console, or with the AWS CLI from a file:

   ```bash
   aws secretsmanager put-secret-value --secret-id <arn> --secret-string file://value.json
   rm value.json
   ```

3. Only now start the app, and turn on `rotation`.

- Until then a read fails with `ResourceNotFoundException`. Some modules need the value at apply, such as `network/vpn`.
- **A new value** is the same command again. Terraform shows no change. AWS keeps the last one as `AWSPREVIOUS`.
- A module that takes a version, such as `version_id` in `network/vpn`, gets the ID that the command prints.

### Choosing inputs

| You need | Use |
| --- | --- |
| An app in this account that reads the value | `reader_policy_json` on its role. No input is needed here |
| A role, user or account outside, or without its own policy | `reader_arns` |
| Somebody who stores the value but cannot read it | `writer_policy_json` on the role, or `writer_arns` |
| Your whole organization, an AWS service, or a Deny | `policy_statements` |
| A service that wants a fixed start of the name | `secret_name`, such as `AmazonMSK_...` or `ecr-pullthroughcache/...` |
| An app in another Region | `replicas`, and `replica_arns` for the app |
| A message when something goes wrong | `alerts` |

### Who can read the value

A reader needs two rights: one on the secret, one on the key.

| Reader | On the secret | On your KMS key |
| --- | --- | --- |
| Role of this account | `reader_policy_json`, **or** `reader_arns` | In `reader_policy_json`. With only `reader_arns`: `decrypt_only_arns` of `security/kms` |
| Role of another account | `reader_arns`, **and** an IAM policy in its account | `kms:Decrypt` in the key policy, **and** in its IAM policy |
| Everybody in the organization | `policy_statements` with `aws:PrincipalOrgID`, and an IAM policy | The same condition in the key policy |

- **Other accounts cannot read a secret with `encryption = "aws_key"`.** The plan stops.
- `*` without a condition on the organization or account is refused, and AWS checks each policy again (`block_public_policy`).
- **Allow does not take rights away.** Every admin of the account with `secretsmanager:GetSecretValue` in an IAM policy can read the
  value too. To stop that, write a Deny in `policy_statements`. A wrong Deny also locks out Terraform
  and you.
- The policy belongs to this module. What you add by hand is removed.

### Key policy

Secrets Manager uses the key with the rights of the caller, so the key needs no statement for the service itself.

| Who | Needs on the key |
| --- | --- |
| A reader | `kms:Decrypt` |
| Who stores a value, and the role of the rotation function | `kms:GenerateDataKey`, `kms:Decrypt` |
| The role that runs Terraform | `kms:DescribeKey`, `kms:Decrypt` and `kms:GenerateDataKey`. With `replicas` also `kms:Encrypt` |

The condition `kms:EncryptionContext:SecretARN` limits a right to one secret, as both policy outputs do. In a key policy use the
name with `*` at the end, as in the [complete example](examples/main.tf): the real ARN would be a circle.

### Rotation

The Lambda function is yours: it makes a new value and changes it in the database or app. This module only sets when it runs.

| `rotation` | Meaning |
| --- | --- |
| `lambda_arn` | Function in the same account and Region, with or without an alias |
| `every_days` or `schedule` | 1 to 1000 days, or `rate(...)` or `cron(...)` in UTC. AWS allows a rotation every 4 hours at most |
| `window_hours` | AWS starts somewhere in this time after the start of the schedule. It must end before midnight UTC |
| `rotate_immediately` | `false`: AWS only tests the function at apply. `true`: the value also changes at apply |

- **Store a value first.** Most functions read the current value and fail on an empty secret.
- The role of the function needs both policy outputs, `secretsmanager:UpdateSecretVersionStage`, and `secretsmanager:GetRandomPassword`
  on `*`, which has no resource. The complete example has this role.
- Apps must read the value again after a rotation, not only at the start.
- Passwords of RDS, Aurora, DocumentDB and Redshift rotate without a function when AWS manages them. Use the setting of the
  database module.

### Copies in other Regions

- AWS copies the value, the tags and the policy, also after each change. The ARN is the same except for the Region.
- A copy can only be read. A new value and the rotation always go to the first secret.
- With `customer_key`, each copy needs a key of its own Region.
- The Region must be turned on in the account. China and GovCloud copy only inside themselves.
- If the first Region fails, make the copy independent with `aws secretsmanager stop-replication-to-replica` in its Region.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `reader_arns` or `policy_statements`, see [Who can read the value](#who-can-read-the-value) |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | `replicas` |

### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_secretsmanager_secret` | `name` | `application`, `environment`, `name`, or `secret_name` |
| | `description`, `recovery_window_in_days` | Same name |
| | `kms_key_id` | `kms_key_arn` |
| | `replica`, `force_overwrite_replica_secret` | `replicas`, `overwrite_replicas` |
| | `tags` | `tags` plus the governance tags |
| | `policy`, `name_prefix`, `type` | Not used, see [Not covered](#not-covered) |
| `aws_secretsmanager_secret_policy` | `policy` | `reader_arns`, `writer_arns`, `policy_statements` |
| | `block_public_policy` | Always `true` |
| `aws_secretsmanager_secret_rotation` | `rotation_lambda_arn`, `rotate_immediately` | `rotation.lambda_arn`, `rotation.rotate_immediately` |
| | `rotation_rules` | `rotation.every_days`, `schedule` and `window_hours` |
| | `rotation_enabled`, `external_secret_rotation_metadata`, `external_secret_rotation_role_arn` | Not used, see [Not covered](#not-covered) |
| All | `region` | Not an input: the Region of the provider |

### Not covered

| Left out | Reason |
| --- | --- |
| `aws_secretsmanager_secret_version` | The module never handles a value or a version. See [Store the value](#store-the-value) |
| `aws_secretsmanager_tag` | For single tags on a secret that somebody else created. This module sets all tags of its own secret |
| Secrets that AWS manages for a database | They belong to the database module. `rotation_enabled` exists only for them |
| Managed external secrets of partners such as Salesforce (`type`, `external_secret_rotation_metadata`, `external_secret_rotation_role_arn`) | No project needs them |
| `policy` on the secret, `name_prefix` | The separate policy resource shows changes better, and names are fixed |

### What this module cannot set

The Terraform provider has no argument for this setting (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| A copy in another **account** (`CrossAccountPrimaryARN`) | AWS CLI or API | Use `reader_arns`: the other account reads this secret |

### What Terraform does not show

- The value, and if there is one. Look in the console, or use `aws secretsmanager list-secret-version-ids`.
- A failed copy: the apply is done before the copy. Look at the status in the console, or use `alerts`.

## Security & Compliance Guardrails

- **The value is never in Terraform.** There is no input for it, and no output has it.
- **Never public.** `*` needs a condition on your organization or accounts.
- **The key is checked before anything is created:** enabled, yours, symmetric, and in the same account and Region, also for copies.
- **Name, description and tags are not encrypted.** Never write a secret there.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has no switch. After a delete you can restore the secret for 7 days, the shortest that AWS allows, or up to 30 (`recovery_window_in_days`). A copy is deleted at once |
| Backup and recovery | `aws secretsmanager restore-secret` in those days. AWS keeps the last value as `AWSPREVIOUS`. AWS Backup does not support it |
| KMS encryption | Your key by default, `aws_key` as a choice. No `off`: AWS always encrypts |
| Encryption in transit | Secrets Manager has only HTTPS |
| Logs | No log group. CloudTrail records every read and change, without the value |
| Alarms and alerts | No alarm: AWS has only the number of all secrets as a metric. `alerts` for events, off by default |
| IAM | No role. `reader_policy_json` and `writer_policy_json` name only this secret and its keys |
| Public access | Never |
| High availability | More than one zone, managed by AWS. A copy in another Region with `replicas`, off by default |
| Secrets | This is the module for them. It never knows the value |
| Cost | A monthly price for each secret and each copy, and for each 10,000 calls. See [prices](https://aws.amazon.com/secrets-manager/pricing/) |

### Alerts

Off by default. Each entry sends its events to one SNS topic. `enabled = false` pauses it.

| Event | When | Needs a CloudTrail trail |
| --- | --- | --- |
| `rotation_failed` | A rotation or its test failed, or AWS gave up | Yes |
| `replication_failed` | A copy failed | Yes |
| `deleted` | Somebody deleted the secret | Yes |
| `policy_changed` | Somebody changed or removed the policy, also Terraform | Yes |
| `value_changed` | A new current value, by hand or by rotation. Not in the default | No |

- The topic must allow `events.amazonaws.com`, and so must its key. The complete example shows both.
- AWS [lists the events](https://docs.aws.amazon.com/secretsmanager/latest/userguide/cloudtrail_log_entries.html) without their fields. For a failed rotation the ARN is in `additionalEventData.SecretId`, as [other users of this event](https://github.com/nationalarchives/dr2-ingest/blob/main/terraform/common.tf) read it.
  For a failed copy nobody shows one. So that this message can never be missed, `replication_failed` also takes an event without that field, which could then be about another secret.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

1. `database_password` uses every input: a partner account and the reporting team of the organization read it, `on-call` stores new
   values, Ireland has a copy, and two alerts go to SNS.
2. `orders_role` is the app, `rotation_role` is for your rotation function.
3. `kafka_login` has the name that Amazon MSK wants. `chat_webhook` uses the key of AWS.

**Two steps:** apply, store the values, then set `database_password_is_set = true` and apply again. The function
`rotate-orders-database` must exist by then. The roles `billing`, `on-call` and `terraform` must exist before the first apply, and
`terraform` stands for the role that runs Terraform. All IDs are placeholders.

`kms_key_arn` with `encryption = "aws_key"` cannot be combined, nor `every_days` with `schedule`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-`. **A change replaces the secret** | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. **A change replaces the secret** | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 90 characters. **A change replaces the secret** | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `secret_name` | Own name of the secret, 1 to 512 characters. **A change replaces the secret** | `string` | `null` | No |
| `description` | What it is for. Not encrypted | `string` | `null` | No |
| `encryption` | `customer_key` or `aws_key` | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric key in the same account and Region. Needed with `customer_key`, not allowed with `aws_key` | `string` | `null` | No |
| `recovery_window_in_days` | Days to restore a deleted secret: 7 to 30, or 0 for none | `number` | `7` | No |
| `reader_arns` | Label to the ARN of a role, user or account (`:root`) that may read the value | `map(string)` | `{}` | No |
| `writer_arns` | Label to the ARN of a role, user or account that may store a value | `map(string)` | `{}` | No |
| `policy_statements` | Label to `{ effect = "Allow", actions, principals = [{ type, identifiers }], conditions = [{ test, variable, values }] }`. `type` is `AWS` or `Service` | `map(object({...}))` | `{}` | No |
| `replicas` | Region to `{ kms_key_arn }`, a key of that Region. `{}` with `aws_key` | `map(object({...}))` | `{}` | No |
| `overwrite_replicas` | A new copy may replace a secret with the same name in its Region | `bool` | `false` | No |
| `rotation` | `{ lambda_arn, every_days, schedule, window_hours, rotate_immediately = false }`, see [Rotation](#rotation) | `object({...})` | `null` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled = true }`, see [Alerts](#alerts) | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | The ARN again: AWS uses it as the ID | No |
| `arn` | ARN of the secret, for the module that uses it, such as `preshared_key_secret.arn` of `network/vpn` | No |
| `replica_arns` | Region to the ARN of the copy, for apps there | No |
| `reader_policy_json` | Reads this secret and its copies. For `inline_policies` of `security/iam/role` | No |
| `writer_policy_json` | Stores a value in this secret. For `inline_policies` of `security/iam/role` | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name`, `secret_name` | **A new, empty secret with a new ARN.** The old one can be restored for `recovery_window_in_days` |
| `kms_key_arn` | In place. AWS encrypts the current and the last value again. Keep the old key while older versions need it |
| `customer_key` to `aws_key` | The provider does not send this change, and each plan shows it again. First run `aws secretsmanager update-secret --secret-id <arn> --kms-key-id alias/aws/secretsmanager` |
| `recovery_window_in_days` | Used only at a delete, and only after an apply |
| A Region removed from `replicas`, or a new key for it | **The copy is deleted at once**, and made again with the new key |
| `rotation` removed | The value stays as it is and changes no more |
| `reader_arns`, `writer_arns` and `policy_statements` all empty | The policy is removed |

### Move from 3.1.0

The secret and its value stay when the name stays the same. Set `secret_name` when it was not `<application>-<environment>-<name>`.

- The inputs for the value and `version_stages` are gone. The plan destroys `aws_secretsmanager_secret_version`, but AWS keeps the
  current value.
- `policy` is now `policy_statements`, and `rotation_config` is `rotation`.
- **Read the plan: it must not destroy or replace `aws_secretsmanager_secret`.**

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `already scheduled for deletion` at create | A deleted secret still has this name | Restore and import it, or delete it with `--force-delete-without-recovery` |
| `ResourceNotFoundException` when an app reads | The secret has no value yet | [Store the value](#store-the-value) |
| `AccessDeniedException` with KMS in the text | The reader has no right on the key | [Who can read the value](#who-can-read-the-value) |
| `MalformedPolicyDocumentException` | A role or user in the policy does not exist | Create it first |
| Rotation fails | No value yet, wrong rights of the function, or no network to the database and to Secrets Manager | The logs of the function, and [this page](https://docs.aws.amazon.com/secretsmanager/latest/userguide/troubleshoot_rotation.html) |

Do not let a name end with `-` and exactly six characters if you search secrets by a part of the ARN: AWS adds such an end itself.

### Quotas

500,000 secrets for each Region, 65,536 bytes for each value, 20,480 characters for the policy, and 10,000 reads a second. See
[the limits](https://docs.aws.amazon.com/secretsmanager/latest/userguide/reference_limits.html).

### Sandbox test

`tests/sandbox` creates a secret with the key of AWS, then one with two KMS keys, a copy, a policy and an alert, and then a
rotation. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1` and `us-west-2`. A helper stores a test value and makes a Lambda function that does nothing.
- The KMS keys stay in "Pending deletion" for 7 days.
- It does not test another account, an organization, or if the messages arrive.

## AWS References

- Secrets Manager: <https://docs.aws.amazon.com/secretsmanager/latest/userguide/intro.html>
- Other accounts: <https://docs.aws.amazon.com/secretsmanager/latest/userguide/auth-and-access_examples_cross.html>
- Policies: <https://docs.aws.amazon.com/secretsmanager/latest/userguide/auth-and-access_resource-policies.html>
- KMS: <https://docs.aws.amazon.com/secretsmanager/latest/userguide/security-encryption.html>
- Copies: <https://docs.aws.amazon.com/secretsmanager/latest/userguide/create-manage-multi-region-secrets.html>
- Schedules: <https://docs.aws.amazon.com/secretsmanager/latest/userguide/rotate-secrets_schedule.html>
- Rights of the function: <https://docs.aws.amazon.com/secretsmanager/latest/userguide/rotating-secrets-required-permissions-function.html>
- Events: <https://docs.aws.amazon.com/secretsmanager/latest/userguide/monitoring-eventbridge.html>
- Delete and restore: <https://docs.aws.amazon.com/secretsmanager/latest/userguide/manage_delete-secret.html>
