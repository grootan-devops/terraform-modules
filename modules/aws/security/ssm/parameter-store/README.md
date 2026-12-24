# AWS Systems Manager Parameter Store Module

Stores settings and secrets of one application below one path, `/<application>/<environment>/<name>/`, and gives you the IAM policy
to read them. **It never takes, reads into the state or changes the value of a secret.** You store that value yourself.

With only the required inputs nothing is created. Each entry in `parameters` makes one free parameter. Nobody outside the account
can read it.

### Architecture & Managed Resources

```mermaid
flowchart LR
  settings[parameters] --> plain["aws_ssm_parameter.this[key]"]
  settings -->|policies or a new data_type| cloud["aws_cloudcontrolapi_resource.this[key]"]
  secrets[secrets] --> secret["aws_ssm_parameter.secret[key]"]
  kms[security/kms] -->|kms_key_arn| secret
  person[A person or your CI/CD] -->|stores the value| secret
  plain & cloud & secret -->|events| rule["aws_cloudwatch_event_rule.alert[label]"] --> sns[Your SNS topic]
  plain & cloud & secret -->|arns| ram[security/ram] --> other[Another account]
  plain & cloud & secret -->|reader_policy_json| role[security/iam/role]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_ssm_parameter.this["<key>"]` | One for each setting | `parameters` |
| `aws_cloudcontrolapi_resource.this["<key>"]` | In its place, for a setting with `policies` or a `data_type` that the provider does not know yet | `parameters` |
| `aws_ssm_parameter.secret["<key>"]` | One for each secret, with a placeholder | `secrets`, `encryption`, `kms_key_arn` |
| `aws_cloudwatch_event_rule.alert["<label>"]` and its target | One for each entry | `alerts` |

The secrets wait for the check of the key (`depends_on`).

#### Parameter Store or Secrets Manager

| You need | Use |
| --- | --- |
| Settings, names, ports, AMI IDs, feature values | `parameters` here. Free |
| A password or key that you change by hand and that only this account reads | `secrets` here. Free with tier Standard |
| Rotation, a copy in another Region, a policy on the secret, or days to restore it after a delete | [`security/secrets-manager`](../../secrets-manager) |
| A value above 8 KB | [`security/secrets-manager`](../../secrets-manager) (64 KB) or S3 |
| A password that AWS makes and rotates, such as for RDS | The setting of the database module |

#### Store a secret

1. Apply. Each secret now exists with the text `placeholder: store the real value by hand`.
2. Store the real value. `read` asks for it without showing it, so it is not in the history of your shell. **Always name the key, type and tier**:

   ```bash
   read -rs VALUE && printf '%s' "$VALUE" > value.txt && unset VALUE
   aws ssm put-parameter --overwrite --name /shop/prod/api/payment-key --type SecureString \
     --key-id <kms_key_arn> --tier Standard --value file://value.txt
   rm value.txt
   ```

3. Only now start the app. Until then it reads the placeholder.

- An editor adds a line end to the file, and it becomes part of the value. `printf` does not.
- For a webhook add `--data-type aws:ssm:integration`.
- **If the first apply fails, repair it first, and store no value before an apply has passed.** Without `kms:Decrypt` AWS makes the parameter, but
  Terraform cannot read it. A value that you store then would get into the state, and the next apply would delete it.
- **A new value** is the same command. AWS keeps the last 100 versions.
- Leave out `--key-id`, and AWS may encrypt with its own key `aws/ssm`. The next plan then shows a change of `key_id`.

#### Is the value really not in the state

Checked in the Go code of provider 6.75.0 (`internal/service/ssm/parameter.go`):

| Question | Answer |
| --- | --- |
| Is the value in the state or plan? | No. The placeholder is a write-only argument (`value_wo`). When the resource has one, the provider sets `value` to null after each read |
| Does a value that you stored by hand show a change? | No. Only `version` in the state gets a new number, which changes nothing |
| Can an apply write the placeholder again? | Only when `value_wo_version` changes. It is always 1 here |
| Does Terraform see the value at all? | **Yes, for a moment.** The provider reads it with decryption at each refresh and throws it away. So the role that runs Terraform needs `kms:Decrypt` ([issue](https://github.com/hashicorp/terraform-provider-aws/issues/42849)) |
| What about an import? | **Never import a secret.** An import writes the real value into the state, and the next apply replaces it with the placeholder |

**Change `description` or the key of a secret by hand first.** The provider sends an empty value with such a change, and AWS
refuses it: the apply fails, and the value stays as it was
([issue](https://github.com/hashicorp/terraform-provider-aws/issues/50182)). So run `put-parameter` as above with the real value and the
new `--description` or `--key-id`. Then write the same in the code: the plan shows no change.

**`tier` counts only when the secret is made.** Later change it with `put-parameter --tier Advanced`. The code does not change it, and never replaces the
secret for it: the module ignores this argument (`ignore_changes`). Without that, Terraform would delete a secret that somebody raised to Advanced, with its value.

#### Choosing inputs

| You need | Use |
| --- | --- |
| A text | `value` |
| A list | `values = ["card", "invoice"]`. No item can have a comma |
| An AMI ID that AWS checks | `data_type = "aws:ec2:image"` |
| A number, address, host name or JSON that AWS checks | `data_type`, see below |
| Your own rule for the value | `allowed_pattern`, a regular expression |
| A setting that ends by itself, or a reminder | `policies`, paid |
| A webhook for Automation (`aws:invokeWebhook`) | `secrets`, with `data_type = "aws:ssm:integration"` |
| A message when something changes | `alerts` |

| `data_type` | `value` | `values` | Tier |
| --- | --- | --- | --- |
| `text` (default) | Yes | Yes | Any |
| `aws:account:id`, `email`, `ipv4-address`, `ipv6-address` | Yes | Yes | Any |
| `aws:ec2:image`, `aws:region`, `boolean`, `integer`, `float`, `binary`, `hostname` | Yes | No | Any |
| `url`, `json`, `jsonc` | Yes | No | Advanced or Intelligent-Tiering |
| `aws:ssm:integration` | Only in `secrets` | No | Any |

- AWS checks `aws:ec2:image` after the call. With a wrong AMI the parameter is never made, and the apply fails after 2 minutes.
- A webhook has the name `/d9d01087-4a3f-49e0-b0b4-d568d7826553/ssm/integrations/webhook/<application>-<environment>-<name>-<key>`,
  because Automation looks only there. Store JSON such as `{"description": "...", "url": "https://..."}`. `reader_policy_json` does not
  cover it: give the role of the runbook its ARN from `arns`.

#### Parameters with policies or a new data type

The provider has no argument for policies, and knows only the data types `text` and `aws:ec2:image` for a setting. The module makes these
parameters with the Cloud Control API and the type `AWS::SSM::Parameter`. For you they look the same, with these differences:

- A change by hand is not shown by a plan.
- They do not get the `default_tags` of your provider.
- The role that runs Terraform also needs `cloudformation:CreateResource`, `GetResource`, `UpdateResource`, `DeleteResource`,
  `GetResourceRequestStatus` and `DescribeType`.
- **To add or remove `policies`, or to change to or from such a data type, delete the entry, apply, and add it again.** In one step
  Terraform may create the new one before the old one is gone, and AWS answers that it exists already.

| `policies` | Meaning |
| --- | --- |
| `expires_at` | AWS deletes the parameter at this time, such as `2030-06-30T00:00:00Z`. After that a plan stops until you remove the entry |
| `notify_before_expiry` | Events before that, such as `["15 days", "12 hours"]` |
| `notify_when_unchanged_for` | An event when nobody changed the value for this time |

The events need an entry in `alerts`. Up to 10 policies for each parameter.

#### Plans

| Feature | Input | `Standard` (default) | `Advanced` | `Intelligent-Tiering` |
| --- | --- | --- | --- | --- |
| Value up to 4 KB | `value`, `values` | Yes | Yes | Yes, stays Standard |
| Value up to 8 KB | `value`, `values` | Fails at plan | Yes | Yes, becomes Advanced |
| Policies | `policies` | Fails at plan | Yes | Yes, becomes Advanced |
| `url`, `json`, `jsonc` | `data_type` | Fails at plan | Yes | Yes, becomes Advanced |
| Share with another account | `arns` with `security/ram` | No | Yes | Only when it became Advanced |

- Standard is free. Advanced has a price for each parameter and month, and for each read. See [prices](https://aws.amazon.com/systems-manager/pricing/).
- The tier is always sent, so the default of the account does not count.
- **Up:** change `tier`. For a secret do it by hand, see above.
- **Back:** AWS cannot do it. For a setting Terraform deletes the parameter and makes it again. A secret stays Advanced: for a free one use a new name.

#### Who can read it

| Reader | What to do |
| --- | --- |
| App or function of this account | `reader_policy_json` on its role. It reads everything below the path, also with `GetParametersByPath` |
| ECS task or other service that takes an ARN | `arns["<key>"]`, and `reader_policy_json` on the role that starts the task |
| [`management/appconfig`](../../../management/appconfig) | `parameter = { arn = module.<name>.arns["<key>"] }`. For a secret it also needs the right on your key |
| A service that takes a name | `ids["<key>"]` |
| Another account | Tier Advanced, and [`security/ram`](../../ram) with the ARN from `arns`. The other account reads it by the full ARN |
| Another account, a secret | The same, with `encryption = "customer_key"`, and `kms:Decrypt` for that account in the key policy |
| Somebody who stores secrets but cannot read them | `secret_writer_policy_json` |

- One path is one group of readers. For another group use another call with another `name`.
- Deny rules must name all four read actions (`ssm:GetParameter*`), and for `GetParametersByPath` every path above. See
  [how AWS checks reads](https://docs.aws.amazon.com/systems-manager/latest/userguide/ps-retrieval-authorization.html).
- With `encryption = "aws_key"` everybody in the account with `ssm:GetParameter` can decrypt.

#### Key policy

Parameter Store uses the key with the rights of the caller, so the key needs no statement for the service.

| Who | Needs on the key |
| --- | --- |
| A reader, and the role that runs Terraform | `kms:Decrypt` |
| Who stores a value, and the role that runs Terraform | `kms:Encrypt` for tier Standard, `kms:GenerateDataKey` for Advanced |
| The role that runs Terraform | `kms:DescribeKey` |

The condition `kms:EncryptionContext:PARAMETER_ARN` limits a right to some parameters, as both policy outputs do.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Tier Advanced and `security/ram`, read only. See [Who can read it](#who-can-read-it) |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | Not supported by AWS. Call the module again there, and store the secrets again. `security/secrets-manager` can copy |

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_ssm_parameter.this` | `name` | `application`, `environment`, `name` and the key of the map |
| | `type`, `insecure_value` | `value` or `values` |
| | `description`, `data_type`, `allowed_pattern`, `tier` | Same name |
| `aws_ssm_parameter.secret` | `type`, `value_wo`, `value_wo_version` | Always `SecureString`, the placeholder and 1 |
| | `key_id` | `encryption`, `kms_key_arn` |
| | `description`, `data_type` | Same name |
| | `tier` | Same name, only when the secret is made |
| | `allowed_pattern` | Not used: AWS would check the placeholder with it |
| Both | `tags` | `tags` plus the governance tags |
| | `value` | Not used: a plan hides it, also for a setting that is not secret. `insecure_value` shows what changes |
| | `overwrite` | Not used, so AWS refuses to replace a parameter of somebody else |
| | `arn` | Not used: AWS makes it |
| `aws_cloudcontrolapi_resource` | `type_name`, `desired_state` | Made from `parameters` |
| | `role_arn`, `schema`, `type_version_id` | Not used: the defaults are right |
| All | `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| A secret value as an input | The owner stores it by hand |
| Policies on a secret | Cloud Control cannot make a SecureString. Use `put-parameter --policies`, see below |
| Alarms | The only metrics are for the whole account. Use `alerts` |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Policies of a secret (paid) | `put-parameter` as in [Store a secret](#store-a-secret), with `--tier Advanced --policies '[{"Type":"NoChangeNotification","Version":"1.0","Attributes":{"After":"90","Unit":"Days"}}]'` | A reminder to change an old key. AWS keeps the policies at the next value |
| New data types for a secret, such as `json` | `put-parameter` with `--data-type`. The provider would then replace the parameter ([request](https://github.com/hashicorp/terraform-provider-aws/pull/50879)) | Stay with `text` |
| Labels of versions | `aws ssm label-parameter-version` | |

#### What Terraform does not show

- If a secret still has the placeholder: look if the version is above 1, with `aws ssm describe-parameters`.
- Changes by hand on a parameter with policies or a new data type.
- Policies that somebody set by hand.

### Security & Compliance Guardrails

- **The value of a secret is never an input, an output or in the state.**
- **The values in `parameters` are not secret:** they are in the state, in the plan and in the console. AWS does not encrypt them with a key of yours.
- **The key is checked before anything is created:** enabled, yours, symmetric, and in the same account and Region.
- **Names, descriptions and tags are never encrypted.**

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AWS. **A deleted secret is gone at once.** Keep the values in a second place, or use `security/secrets-manager` |
| Backup and recovery | AWS keeps the last 100 versions of a value (`get-parameter-history`), until the parameter is deleted. AWS Backup does not support it |
| KMS encryption | Secrets: your key by default, `aws_key` as a choice. Settings: AWS has no choice |
| Encryption in transit | Parameter Store has only HTTPS |
| Logs | No log group. CloudTrail records every read and change, without the value |
| Alarms and alerts | No alarm. `alerts` for events, off by default |
| IAM | No role. `reader_policy_json` and `secret_writer_policy_json` name only this path and your key |
| Public access | Never |
| High availability | Managed by AWS in the Region |
| Secrets | Only a placeholder from Terraform. The value is stored by hand |
| Cost | Free by default. Advanced and higher throughput are paid |

#### Alerts

Off by default. Each entry sends its events to one SNS topic. `enabled = false` pauses it, `keys` limits it to some names.

| Event | When |
| --- | --- |
| `changed` | A new value, by hand or by Terraform |
| `deleted` | Somebody deleted it |
| `expires_soon`, `expired`, `unchanged` | The policies `notify_before_expiry`, `expires_at` and `notify_when_unchanged_for` |
| `created`, `labelled` | A new parameter, a label on a version. Not in the default |

- An alert without `keys` watches the path, so it also covers parameters that somebody adds by hand.
- The topic must allow `events.amazonaws.com`, and so must its key. The complete example shows both.
- AWS sends these events on a best effort basis: one can be missing.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider, and Parameter Store was not on the AWS lists of retired services.

## Usage Examples

### Minimal Working Example

```hcl
module "api_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/parameter-store?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "api"

  parameters = {
    log-level = { value = "info" }
  }
}
```

### Complete Production Example

1. `api_settings` uses every input: settings of each kind, three secrets, and two alerts.
2. `api_role` is the app, and `on_call_role` stores the secrets.
3. `share` lets the reporting account read the price rules.
4. `batch_settings` uses the key of AWS.

After the apply, [store the three secrets and the one of batch](#store-a-secret). All IDs are placeholders.

`kms_key_arn` with `encryption = "aws_key"` cannot be combined, nor `value` with `values`.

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
  region = local.region
}

locals {
  account_id        = "111122223333"
  reporting_account = "444455556666"
  region            = "us-east-1"
  topic_arn         = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-parameter-alerts"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "parameters"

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

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "parameter-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "api_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/parameter-store?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "api"
  tags        = { Team = "orders" }

  parameters = {
    log-level = {
      value           = "info"
      description     = "Log level of the API."
      allowed_pattern = "^(debug|info|warn|error)$"
    }

    "database/host" = { value = "orders.cluster-example.us-east-1.rds.amazonaws.com", data_type = "hostname" }
    "database/port" = { value = "5432", data_type = "integer" }
    payment-methods = { values = ["card", "invoice", "voucher"] }
    server-image    = { value = "ami-0123456789abcdef0", data_type = "aws:ec2:image" }

    price-rules = {
      value     = jsonencode({ currency = "EUR", discounts = { summer = 10 } })
      data_type = "json"
      tier      = "Advanced"
    }

    summer-campaign = {
      value = "beach"
      tier  = "Intelligent-Tiering"

      policies = {
        expires_at                = "2035-09-30T22:00:00Z"
        notify_before_expiry      = ["15 days", "12 hours"]
        notify_when_unchanged_for = ["90 days"]
      }
    }
  }

  secrets = {
    payment-key = { description = "Key of the payment provider. Stored by hand." }
    licence     = { tier = "Advanced" }
    chat        = { description = "Webhook of the chat, for Automation runbooks.", data_type = "aws:ssm:integration" }
  }

  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  alerts = {
    team = { sns_topic_arn = module.alerts.arn }

    secrets = {
      sns_topic_arn = module.alerts.arn
      events        = ["changed", "deleted", "labelled"]
      keys          = ["payment-key", "licence"]
      enabled       = true
    }
  }
}

module "api_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "api"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { read-settings = { json = module.api_settings.reader_policy_json } }
}

module "on_call_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "store-secrets"
  trusted_principals = { account = { account_ids = [local.account_id], require_mfa = true } }
  inline_policies    = { store-secrets = { json = module.api_settings.secret_writer_policy_json } }
}

module "share" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "parameters"

  shares = {
    price-rules = {
      resource_arns = [module.api_settings.arns["price-rules"]]
      share_with    = [local.reporting_account]
    }
  }
}

module "batch_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/parameter-store?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "batch"
  encryption  = "aws_key"
  secrets     = { mail-token = {} }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the path. Lowercase letters, digits and `-`, not `aws...` or `ssm...`. **A change replaces everything** | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. **A change replaces everything** | `string` | `**Required**` | Yes |
| `name` | Last part of the path. All three together have at most 90 characters. **A change replaces everything** | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `parameters` | Name to `{ value or values, description, data_type = "text", allowed_pattern, tier = "Standard", policies }`. `policies` is `{ expires_at, notify_before_expiry, notify_when_unchanged_for }`. Never a secret | `map(object({...}))` | `{}` | No |
| `secrets` | Name to `{ description, data_type = "text", tier = "Standard" }`. The value is stored by hand. `tier` counts only when the secret is made | `map(object({...}))` | `{}` | No |
| `encryption` | Key of the secrets: `customer_key` or `aws_key` | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric key in the same account and Region. Needed for `secrets` with `customer_key`, not allowed with `aws_key` | `string` | `null` | No |
| `alerts` | Label to `{ sns_topic_arn, events, keys, enabled = true }`, see [Alerts](#alerts) | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `ids` | Key to the full name, for a service that takes a name | No |
| `arns` | Key to the ARN, for `management/appconfig` (`parameter = { arn }`), `security/ram` and ECS task definitions | No |
| `reader_policy_json` | Reads everything below the path. For `inline_policies` of `security/iam/role` | No |
| `secret_writer_policy_json` | Stores the secrets, cannot read them. For `inline_policies` of `security/iam/role`. Null without secrets | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name`, or a key of the maps | **Deletes the parameters and makes new ones. The values of secrets are lost** |
| `value`, `values`, `description`, `allowed_pattern` of a setting | In place, a new version |
| `tier` of a setting from Advanced to Standard | Deleted and made again. With `policies` or a new data type the apply fails: remove the entry, apply, add it again |
| `tier` of a secret | Nothing, see [above](#is-the-value-really-not-in-the-state) |
| `data_type` to or from `aws:ec2:image` | Deleted and made again |
| `policies` or a new data type added or removed | Two applies, see [above](#parameters-with-policies-or-a-new-data-type) |
| `description` or key of a secret | By hand first, see [above](#is-the-value-really-not-in-the-state) |
| An entry of `secrets` removed | **The secret is gone at once** |

#### Move from 3.1.0

`security/ssm` is now `security/ssm/parameter-store` for parameters, and [`security/ssm/node-management`](../node-management) for documents.

- The path is now `/<application>/<environment>/<name>/<key>`, with `name` in it. So every parameter is made again: store the
  secrets again, and give the apps the new path.
- `secure_parameters` is `secrets`, and `secure_values` is gone. `type` is gone: use `value` or `values`.
- `parameter_names` is `ids`, and `parameter_arns` is `arns`.

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `ParameterAlreadyExists` | Somebody made this name by hand, or it moved between the two resource types | Delete it, wait 30 seconds, apply again |
| `ValidationException` about the value of a secret | You changed `description` or the key in the code only | [By hand first](#is-the-value-really-not-in-the-state) |
| `ParameterPatternMismatchException`, or a wrong data type | The value does not fit `allowed_pattern` or `data_type` | Fix the value |
| An app reads `placeholder: store ...` | Nobody stored the value yet | [Store a secret](#store-a-secret) |
| `AccessDeniedException` with KMS in the text | The reader, or the role that runs Terraform, has no `kms:Decrypt` | [Key policy](#key-policy) |
| `ThrottlingException` | More than 40 reads a second in the account | Cache the values, or turn on higher throughput with `account-settings/ssm` (paid) |
| `ParameterMaxVersionLimitExceeded` | The oldest of 100 versions has a label | Move the label |

#### Quotas

For each account and Region: 10,000 Standard and 100,000 Advanced parameters, 40 reads and 3 changes a second for all apps together, 100 versions
of each parameter, 15 levels in a name (this module uses 3). See [the limits](https://docs.aws.amazon.com/general/latest/gr/ssm.html).

#### Sandbox test

`tests/sandbox` creates every kind of setting and secret, an alert, and makes a second plan. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1` and creates a few Advanced parameters, which cost a little.
- The KMS key stays in "Pending deletion" for 7 days.
- It does not test another account, a value stored by hand, or if the messages arrive.

## Known caveats

Not confirmed, because no page of AWS says it and the sandbox test has not run:

- That AWS accepts the placeholder of a webhook.
- That `put-parameter` without `--key-id` keeps your key. The page about KMS says that AWS then uses its own key, so always name it.

## AWS References

- Tiers: https://docs.aws.amazon.com/systems-manager/latest/userguide/parameter-store-advanced-parameters.html
- Data types: https://docs.aws.amazon.com/systems-manager/latest/userguide/parameter-store-data-types.html
- Policies: https://docs.aws.amazon.com/systems-manager/latest/userguide/parameter-store-policies.html
- Sharing: https://docs.aws.amazon.com/systems-manager/latest/userguide/parameter-store-shared-parameters.html
- KMS: https://docs.aws.amazon.com/systems-manager/latest/userguide/secure-string-parameter-kms-encryption.html
- Events: https://docs.aws.amazon.com/systems-manager/latest/userguide/sysman-paramstore-cwe.html
- Webhooks: https://docs.aws.amazon.com/systems-manager/latest/userguide/creating-integrations.html
