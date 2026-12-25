# AWS Bedrock Account Settings Module

Amazon Bedrock settings that exist once for an account, or once for each Region of it: the form and the terms of models, logs of all model
calls, a guardrail that nobody can skip, and the key of the AgentCore token vault.

With only the required inputs it creates nothing in AWS. Each input turns on one setting.

### Architecture & Managed Resources

```mermaid
flowchart LR
  form[use_case] --> fr["aws_bedrock_use_case_for_model_access.this[0]"]
  terms[model_agreements] --> ag["aws_bedrock_foundation_model_agreement.this[model ID]"]
  fr -->|first| ag
  logs[invocation_logs] --> cfg["aws_bedrock_model_invocation_logging_configuration.this[0]"]
  role["module.role: security/iam/role"] --> cfg
  lg["module.log_group: observability/cloudwatch/log-group"] --> cfg
  bucket[Your S3 bucket: storage/s3/standard] -->|s3_bucket, large_data_bucket| cfg
  guard[Guardrail: ai/bedrock] -->|enforced_guardrail| enf["aws_bedrock_enforced_guardrail_configuration.this[0]"]
  kms[security/kms] -->|kms_key_arn| lg
  kms -->|manage_token_vault_key| vault["aws_bedrockagentcore_token_vault_cmk.this[0]"]
  cfg -->|metrics| alarms[module.alarms] --> sns[Your SNS topic]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_bedrock_use_case_for_model_access.this[0]` | When set | `use_case` |
| `aws_bedrock_foundation_model_agreement.this["<model ID>"]` | One per entry | `model_agreements` |
| `aws_bedrock_model_invocation_logging_configuration.this[0]` | When asked | `invocation_logs` |
| `module.log_group[0]` (`observability/cloudwatch/log-group`) | With `invocation_logs.create` and `cloudwatch` | `invocation_logs`, `encryption`, `kms_key_arn` |
| `module.role[0]` (`security/iam/role`) | The same, without an own `role` | `managed_policy_arns`, `permissions_boundary_arn` |
| `aws_bedrock_enforced_guardrail_configuration.this[0]` | When set | `enforced_guardrail` |
| `aws_bedrockagentcore_token_vault_cmk.this[0]` | When asked | `manage_token_vault_key`, `encryption`, `kms_key_arn` |
| `module.alarms`: `aws_cloudwatch_metric_alarm` | One per alarm | `alarms` |
| `terraform_data.region` | Always. It remembers the Region for the name of the role. Nothing in AWS | - |

#### Choosing inputs

| You need | Use | Cost |
| --- | --- | --- |
| Claude models older than Opus 4.7 | [`use_case`](#form-for-claude-models), or send the form by hand | None |
| Models of other providers, without Marketplace rights for every app | [`model_agreements`](#model-terms) | You accept prices. AWS charges for each model call |
| To see who asked which model what | [`invocation_logs`](#logs-of-model-calls) | CloudWatch Logs or S3 for each GB |
| One guardrail for every model call | [`enforced_guardrail`](#guardrail-for-every-call) | **Charged** for each model call, by the amount of text and the filters |
| Your key for the access tokens of AI agents | [`manage_token_vault_key`](#token-vault) | Requests to your key |

#### Where each setting counts

| Setting | Counts for | How often to call it |
| --- | --- | --- |
| `use_case` | The account, in all normal Regions. A form sent in the **management account** counts for every account of the organization. A Region that you must opt in to needs its own form | Once, in the management account |
| `model_agreements` | The account: a subscription made in one Region is good in all Regions | In one Region of the account |
| `invocation_logs` | One account and Region | Once for each Region |
| `enforced_guardrail` | One account and Region | Once for each Region, each with a guardrail of that Region |
| `manage_token_vault_key` | One account and Region | Once for each Region |

#### What exists already, and what destroy does

| Setting | It exists already, made by hand | Removing the input, or destroy |
| --- | --- | --- |
| `use_case` | The same form is taken over. **A different form stops the apply**, and the error shows both forms | **The form stays in AWS.** AWS has no way to delete it |
| `model_agreements` | AWS does not say what a second agreement does: [import](#take-over-what-exists) it | **Cancels the subscription of the account.** It does not block the model, see [Model terms](#model-terms) |
| `invocation_logs` | **Overwritten** without a question. Only audio keeps its value | **Logs are off.** The old setting does not come back. The log group of the module and its logs are deleted, files in your bucket stay |
| `enforced_guardrail` | Not confirmed: AWS may add a second one or overwrite it. Look first, and [import](#take-over-what-exists) it | **Nothing is enforced any more** |
| `manage_token_vault_key` | **Overwritten** without a question | **The key stays in use.** See [Token vault](#token-vault) before you delete the key |

#### Form for Claude models

Anthropic wants to know once who uses its models. The form is needed for Claude models **older than Opus 4.7**, such as Sonnet 4.6, Opus 4.6
and Haiku 4.5. Newer models, other providers and the `bedrock-mantle` endpoint need none.

**We recommend to send it by hand, and to leave `use_case` out:**

- **The form is company data, and `use_case` puts it into the Terraform state in clear text.** Everybody who can read the state can read it. The
  input is `sensitive`, so a plan does not show it, but a failed apply can.
- It is sent only once, in one account, and nobody can change or delete it with Terraform.

```bash
cat > form.json <<'JSON'
{
  "companyName": "Example Corp",
  "companyWebsite": "https://www.example.com",
  "intendedUsers": "0",
  "industryOption": "Retail",
  "otherIndustryOption": "",
  "useCases": "Summaries of documents for our staff."
}
JSON
aws bedrock put-use-case-for-model-access --form-data "$(base64 < form.json | tr -d '\n')"
aws bedrock get-foundation-model-availability --model-id anthropic.claude-haiku-4-5-20251001-v1:0
```

`intendedUsers` is `0` for internal, `1` for external and `2` for both. In the console: **Model catalog**, open a Claude model, and fill in the form.
Access can take some minutes: AWS sends an email.

If you use `use_case`:

- Send it from the management account, or from the one account that needs it. Leave it out in the other accounts.
- A changed `use_case` stops the plan. Set it to `null` to take it out of the state.

#### Model terms

Models of Amazon, Meta, Mistral AI, DeepSeek, Google, NVIDIA, Qwen and [others](https://docs.aws.amazon.com/bedrock/latest/userguide/model-access.html)
need no agreement. Models that are sold through AWS Marketplace, such as those of Anthropic, do.

**An entry in `model_agreements` is a purchase agreement:** you accept the license and the prices of the provider for the whole account. So each
model needs its own `accept_terms = true`. Read the terms first. This shows the link to the license, the refund rule and the prices:

```bash
aws bedrock list-foundation-model-agreement-offers --model-id anthropic.claude-haiku-4-5-20251001-v1:0 --offer-type PUBLIC
```

- **You often do not need this input.** AWS accepts the public offer by itself at the first call of a model, if the caller has
  `aws-marketplace:Subscribe`, `aws-marketplace:Unsubscribe` and `aws-marketplace:ViewSubscriptions`. With this input only Terraform needs these rights, and no app.
- **Leaving a model out, or removing it, does not block it.** The next caller with these rights accepts the terms again. To block a model, deny
  `bedrock:*` on it with a policy: [Block access to a model](https://docs.aws.amazon.com/bedrock/latest/userguide/model-access.html#model-access-prevent-usage).
- The module accepts the public offer, and only if there is exactly one. Accept a private offer in AWS Marketplace before the first call.
- A new offer of AWS changes nothing in a running agreement, and Terraform does not show it.
- Terraform waits up to 30 minutes for AWS.
- The model ID is the one of the model, such as `anthropic.claude-haiku-4-5-20251001-v1:0`, not of an inference profile.

#### Logs of model calls

`invocation_logs = { create = true }` logs **every model call of the account in this Region**, from all apps: who called, which model, how
many tokens, and the whole request and answer.

**Prompts and answers can hold personal data and secrets.** Give few people access to the logs, and keep them short. `types` says what is in them:

| `types` | Default | Notes |
| --- | --- | --- |
| `text` | On | Prompts and answers |
| `image` | On | Images are files: only S3 takes them |
| `embedding` | On | Vectors, and the text they were made from |
| `video` | Off | |

A type is for all models that have it as input or output. Audio is off in AWS, see [What this module cannot set](#what-this-module-cannot-set).

| Target | Input | What arrives | How long, and which key |
| --- | --- | --- | --- |
| CloudWatch Logs | `cloudwatch = true` (default) | Calls with texts of up to 100 KB, in `/aws/bedrock/<application>-<environment>-<name>/model-invocations` | `retention_in_days`, 3 by default. `encryption` and `kms_key_arn` |
| Your bucket, for large data only | `large_data_bucket` | Images and texts above 100 KB. The log line then has a link to the file. CloudWatch Logs does not take them | Clean-up rules and key of the bucket |
| Your bucket, for everything | `s3_bucket` | Packed JSON files, and files for large data | Clean-up rules and key of the bucket |

- **The bucket must be in the same account and Region.** Give it `retention`, or the files stay forever.
- The bucket needs a policy for `bedrock.amazonaws.com`. With `storage/s3/standard`, use its output `ready.name`, which waits for the policy:

  ```hcl
  policy_statements = {
    BedrockLogs = {
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/calls/AWSLogs/111122223333/BedrockModelInvocationLogs/*"]
      principals        = [{ type = "Service", identifiers = ["bedrock.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:bedrock:us-east-1:111122223333:*"] },
      ]
    }
  }
  ```

  `calls` is the `prefix`. Without a prefix the path starts with `/AWSLogs`.
- AWS describes this policy for `s3_bucket`. That `large_data_bucket` needs the same one, and no right for the role, is not confirmed.
- Calls on the `bedrock-mantle` endpoint are not in the logs. AWS does not support it.

#### Guardrail for every call

`enforced_guardrail` puts one guardrail in front of every model call of the account in this Region. It adds to the guardrail that a caller
chooses, and to one of the organization: the strictest rule wins.

**Before you turn it on:**

1. **Every caller needs `bedrock:ApplyGuardrail` on this guardrail.** Without it, **all their model calls fail** with `AccessDenied`. With a
   guardrail that has your own key, they also need `kms:Decrypt` on that key. The output `guardrail_policy_json` of [`ai/bedrock`](../../ai/bedrock) gives a role both.
2. Try it with `included_models` for one model first.
3. It must have no automated reasoning policy: AWS says that calls then fail.
4. **Put the embedding models that you use into `excluded_models`**, such as `amazon.titan-embed-text-v2:0`. They do not support guardrails, so searches of a
   knowledge base could fail. See the [list of AWS](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-supported.html). It is not confirmed if AWS skips them by itself.

| Field | Meaning |
| --- | --- |
| `version` | A published number, never `DRAFT`. A new number changes the rules for all callers |
| `system_prompts`, `messages` | `COMPREHENSIVE` (default) checks everything. `SELECTIVE` checks only what the caller tagged: use it only if you trust the callers. Without tags, `SELECTIVE` checks no system prompt, but all messages |
| `included_models` | Only these models. Empty is all |
| `excluded_models` | Not these, such as embedding models |

AWS deletes no guardrail that is still enforced: turn this off first.

#### Token vault

AgentCore Identity keeps the access tokens of your AI agents in one vault for each account and Region. AWS encrypts it with its own key.
`manage_token_vault_key = true` sets the key that `encryption` and `kms_key_arn` name.

- The key must be symmetric, in the same account and Region, and **no multi-Region key** (`mrk-`): the plan stops.
- **`false`, `null` and destroy change nothing in AWS.** To go back, apply `encryption = "aws_key"` with `manage_token_vault_key = true`
  first. If the logs must keep their key, use this in place of it:

  ```bash
  aws bedrock-agentcore-control set-token-vault-cmk --token-vault-id default --kms-configuration keyType=ServiceManagedKey
  ```

- **Never delete a key that the vault still uses.** Agents cannot read their tokens then. After the key is gone, only
  [ResetTokenVaultKeyMaterial](https://docs.aws.amazon.com/bedrock-agentcore-control/latest/APIReference/API_ResetTokenVaultKeyMaterial.html) helps, and it
  deletes all tokens for good: people must log in again.
- API keys and client secrets are in Secrets Manager, with the key of the secret.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }`. Send the form only once, in the management account |
| Use it from another account | Does not apply: each account has its own settings. A guardrail for all accounts is a policy of the type `BEDROCK_POLICY` in [`organization`](../../organization) |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. Set `use_case` and `model_agreements` in one Region only |
| Copy it to other Regions | Not supported by AWS: every Region has its own settings |

#### Take over what exists

```hcl
import {
  to = module.bedrock_account_settings.aws_bedrock_foundation_model_agreement.this["anthropic.claude-haiku-4-5-20251001-v1:0"]
  id = "anthropic.claude-haiku-4-5-20251001-v1:0"
}
```

| Setting | Address in the module | `id` |
| --- | --- | --- |
| `use_case` | `aws_bedrock_use_case_for_model_access.this[0]` | Account ID |
| `model_agreements` | `aws_bedrock_foundation_model_agreement.this["<model ID>"]` | Model ID |
| `invocation_logs` | `aws_bedrock_model_invocation_logging_configuration.this[0]` | Region. The plan then shows what changes |
| `enforced_guardrail` | `aws_bedrock_enforced_guardrail_configuration.this[0]` | `configId` from `aws bedrock list-enforced-guardrails-configuration` |
| `manage_token_vault_key` | `aws_bedrockagentcore_token_vault_cmk.this[0]` | `default` |

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_bedrock_use_case_for_model_access` | `form_data` | `use_case` |
| `aws_bedrock_foundation_model_agreement` | `model_id` | Key of `model_agreements` |
| | `offer_token` | The public offer, from `aws_bedrock_foundation_model_agreement_offers`. Later changes are ignored |
| | `timeouts` | Not an input: 30 minutes |
| `aws_bedrock_model_invocation_logging_configuration` | `text_`, `image_`, `embedding_`, `video_data_delivery_enabled` | `invocation_logs.types`. All four are always sent |
| | `cloudwatch_config` | `cloudwatch`, `large_data_bucket` in `invocation_logs`, and `role` |
| | `s3_config` | `invocation_logs.s3_bucket` |
| `aws_bedrock_enforced_guardrail_configuration` | `guardrail_arn`, `guardrail_version` | `enforced_guardrail.arn`, `version` |
| | `selective_content_guarding` | `system_prompts`, `messages`. Always sent |
| | `model_enforcement` | `included_models`, `excluded_models`. Not sent when both are empty: AWS then takes all models |
| `aws_bedrockagentcore_token_vault_cmk` | `kms_configuration` | `encryption`, `kms_key_arn` |
| | `token_vault_id` | Not an input: AWS has only `default` |
| All but the form | `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| Private offers, and a choice between offers | Accept them in AWS Marketplace |
| The guardrail itself, and cost for each app | [`ai/bedrock`](../../ai/bedrock) |
| A guardrail for all accounts | `BEDROCK_POLICY` in [`organization`](../../organization) |
| Blocking a model | A policy of your own, or an SCP in [`organization`](../../organization) |

#### What this module cannot set

The Terraform provider has no argument for these (checked with 6.75.0 on 2026-12-25).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Audio in the logs (`audioDataDeliveryEnabled`) | `aws bedrock put-model-invocation-logging-configuration`, with the whole setting | Off, as in AWS. A later apply keeps it |
| Change or delete the sent form | AWS has no delete. If AWS takes a second form is not confirmed | |
| Token vault after its key was deleted | `aws bedrock-agentcore-control reset-token-vault-key-material --token-vault-id default` | Only in an emergency: all tokens are lost |

#### What Terraform does not show

- Terms and prices that changed after you accepted them.
- Models that AWS accepted by itself at the first call: `aws bedrock get-foundation-model-availability --model-id <model ID>`.
- A second enforced guardrail that somebody made by hand: `aws bedrock list-enforced-guardrails-configuration`.

### Security & Compliance Guardrails

- **Nothing is accepted by accident.** Each model needs `accept_terms = true`.
- **Bedrock of this account and Region only** may use the role of the logs, and it can write only to its own log stream.
- **The guardrail checks everything** unless you choose `SELECTIVE`.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for these settings. See [what destroy does](#what-exists-already-and-what-destroy-does) |
| Backup and recovery | Nothing to back up: the code is the copy. Tokens in the vault cannot be backed up |
| KMS encryption | Log group and token vault: your key by default, `aws_key` as a choice. The bucket has its own key |
| Encryption in transit | The API has only HTTPS |
| Logs | `invocation_logs`, off by default, 3 days. CloudTrail records each change of a setting |
| Alarms and alerts | `alarms` for logs that got lost, off by default. No `alerts`: we found no event of Bedrock for these settings |
| IAM | One role with two rights on one log stream. `managed_policy_arns`, `permissions_boundary_arn` or an own `role` |
| Public access | None |
| High availability | Regional settings, managed by AWS |
| Secrets | None in the state. **The form for Claude is company data and is in the state**, if you use `use_case` |
| Cost | Nothing by default. See [Choosing inputs](#choosing-inputs) |

#### Key policy

Your key needs these statements. The [complete example](#complete-production-example) has them all.

| You use | Principal | Actions | Condition |
| --- | --- | --- | --- |
| Logs in CloudWatch | `logs.<region>.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | `kms:EncryptionContext:aws:logs:arn` |
| A bucket with your key | `bedrock.amazonaws.com` | `kms:GenerateDataKey` | `aws:SourceAccount`, `aws:SourceArn` |
| Token vault | The roles of your account that work with agents | `kms:Encrypt`, `kms:Decrypt`, `kms:GenerateDataKeyWithoutPlaintext` | `kms:ViaService` = `bedrock-agentcore-identity.*.amazonaws.com`, and the ARN of the vault in the encryption context |
| Token vault | The same | `kms:DescribeKey` | `kms:ViaService` |

The AWS page for the vault shows its policy without a principal. The example lets every role of the account use the key, but only through
AgentCore Identity and only for the vault. That this is enough is not confirmed.

#### Alarms

Off by default. The metrics are free. An alarm exists only with its target. The threshold is the number of failures in 5 minutes.

| Key | Fires when | Target | Default |
| --- | --- | --- | --- |
| `cloudwatch_delivery` | Logs did not arrive in CloudWatch Logs | `cloudwatch` | `1` |
| `s3_delivery` | Logs did not arrive in the bucket | `s3_bucket` | `1` |
| `large_data_delivery` | Images or long texts did not arrive in the bucket | `s3_bucket` or `large_data_bucket` | `1` |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-25 none of the arguments
in use was deprecated in the provider. On the AWS lists for maintenance, sunset and shutdown was only one part of Bedrock, Agents Classic, which this module
does not use.

**Rights for Terraform:** next to the Bedrock actions, `iam:PassRole` for the role of the logs, and for `model_agreements` `aws-marketplace:Subscribe`,
`aws-marketplace:Unsubscribe` and `aws-marketplace:ViewSubscriptions`.

## Usage Examples

### Minimal Working Example

Logs of all model calls, for 3 days, with a key of AWS.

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

module "bedrock_account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/bedrock?ref=<version>"

  application     = "platform"
  environment     = "prod"
  name            = "ai"
  encryption      = "aws_key"
  invocation_logs = { create = true }
}
```

### Complete Production Example

Every input but `role`, which does not go together with `managed_policy_arns` and `permissions_boundary_arn`. A second call logs the calls in
Ireland. IDs are placeholders: take the guardrail from [`ai/bedrock`](../../ai/bedrock).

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
  alias  = "ireland"
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ai-account"

  service_principals = {
    bedrock = {
      service         = "bedrock.amazonaws.com"
      actions         = ["kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:bedrock:us-east-1:111122223333:*"]
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:*"] },
      ]
    }

    token-vault = {
      principals = { AWS = ["*"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:GenerateDataKeyWithoutPlaintext"]
      conditions = [
        { test = "StringEquals", variable = "kms:CallerAccount", values = ["111122223333"] },
        { test = "StringLike", variable = "kms:ViaService", values = ["bedrock-agentcore-identity.*.amazonaws.com"] },
        {
          test     = "ArnLike"
          variable = "kms:EncryptionContext:aws-crypto-ec:aws:bedrock-agentcore-identity:token-vault-arn"
          values   = ["arn:aws:bedrock-agentcore:us-east-1:111122223333:token-vault/default"]
        },
      ]
    }

    token-vault-describe = {
      principals = { AWS = ["*"] }
      actions    = ["kms:DescribeKey"]
      conditions = [
        { test = "StringEquals", variable = "kms:CallerAccount", values = ["111122223333"] },
        { test = "StringLike", variable = "kms:ViaService", values = ["bedrock-agentcore-identity.*.amazonaws.com"] },
      ]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ai-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "log_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ai-logs"
  kms_key_arn = module.kms.arn
  retention   = { delete_after_days = 30 }

  policy_statements = {
    BedrockLogs = {
      actions = ["s3:PutObject"]
      resource_suffixes = [
        "/calls/AWSLogs/111122223333/BedrockModelInvocationLogs/*",
        "/large/AWSLogs/111122223333/BedrockModelInvocationLogs/*",
      ]
      principals = [{ type = "Service", identifiers = ["bedrock.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:bedrock:us-east-1:111122223333:*"] },
      ]
    }
  }
}

module "bedrock_account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/bedrock?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ai"
  tags        = { Team = "platform" }

  encryption             = "customer_key"
  kms_key_arn            = module.kms.arn
  manage_token_vault_key = true

  use_case = {
    company_name    = "Example Corp"
    company_website = "https://www.example.com"
    intended_users  = "both"
    industry        = "Other"
    other_industry  = "Museums"
    description     = "Answers for visitors, and summaries of documents for our staff."
  }

  model_agreements = {
    "anthropic.claude-haiku-4-5-20251001-v1:0" = { accept_terms = true }
  }

  invocation_logs = {
    create            = true
    types             = ["text", "image"]
    cloudwatch        = true
    retention_in_days = 7
    large_data_bucket = { name = module.log_bucket.ready.name, prefix = "large" }
    s3_bucket         = { name = module.log_bucket.ready.name, prefix = "calls" }
  }

  managed_policy_arns      = ["arn:aws:iam::111122223333:policy/platform-logs"]
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"

  enforced_guardrail = {
    arn             = "arn:aws:bedrock:us-east-1:111122223333:guardrail/a1b2c3d4e5"
    version         = "1"
    system_prompts  = "SELECTIVE"
    messages        = "COMPREHENSIVE"
    included_models = []
    excluded_models = ["amazon.titan-embed-text-v2:0"]
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["large_data_delivery"]
    thresholds    = { s3_delivery = 5 }
  }
}

module "bedrock_account_settings_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/bedrock?ref=<version>"
  providers = { aws = aws.ireland }

  application     = "platform"
  environment     = "prod"
  name            = "ai"
  encryption      = "aws_key"
  invocation_logs = { create = true }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the names of the log group, role and alarms. Lowercase letters, digits and `-` | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default | `string` | `**Required**` | Yes |
| `name` | Last part of the names. All three together have at most 90 characters | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. The settings themselves take no tags | `map(string)` | `{}` | No |
| `encryption` | Key of the log group and the token vault: `customer_key` or `aws_key` | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your key. Needed exactly with `customer_key` and logs in CloudWatch or `manage_token_vault_key` | `string` | `null` | No |
| `use_case` | `{ company_name, company_website, intended_users, industry, other_industry = "", description }`, see [the form](#form-for-claude-models). **Lands in the state** | `object({...})` | `null` | No |
| `model_agreements` | Model ID to `{ accept_terms = true }`, see [Model terms](#model-terms). **A purchase agreement** | `map(object({...}))` | `{}` | No |
| `invocation_logs` | `{ create = false, types = ["text", "image", "embedding"], cloudwatch = true, retention_in_days = 3, large_data_bucket = { name, prefix }, s3_bucket = { name, prefix } }`, see [Logs](#logs-of-model-calls) | `object({...})` | `{}` | No |
| `role` | Your own role for the CloudWatch logs: `{ arn }`. `bedrock.amazonaws.com` must be able to assume it | `object({...})` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Limit for the role of the module | `string` | `null` | No |
| `enforced_guardrail` | `{ arn, version, system_prompts = "COMPREHENSIVE", messages = "COMPREHENSIVE", included_models = [], excluded_models = [] }`, see [Guardrail](#guardrail-for-every-call). **Can stop callers** | `object({...})` | `null` | No |
| `manage_token_vault_key` | Set the key of the AgentCore token vault, see [Token vault](#token-vault) | `bool` | `false` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms) | `object({...})` | `{}` | No |

## Outputs Specification

These settings have no ARN and no name of their own, so there is no `id` and no `arn`.

| Name | Description | Sensitive |
| --- | --- | --- |
| `log_group_name` | Log group of the model calls, for `observability/cloudwatch/export`. Null without logs in CloudWatch | No |
| `log_role_arn` | Role that the module made for the logs, for a policy that names it. Null with your own role | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| First apply | See [What exists already](#what-exists-already-and-what-destroy-does) |
| `use_case` | **The plan stops**: a sent form cannot be changed |
| A key of `model_agreements` | The old agreement is cancelled, the new one is made |
| `application`, `environment`, `name` | New log group, and the old one with its logs is deleted. New role and alarms |
| `invocation_logs`, `enforced_guardrail` | In place, at once for all callers |
| `encryption`, `kms_key_arn` | In place. Keep the old key as long as you need old logs |

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `resource already exists with different form data` | The account has another form | Set `use_case = null`, or write exactly what AWS has |
| `use_case differs from the form that AWS has` at plan | The input or the form in AWS changed | The same |
| `AWS has 0 public offers` | The model needs no agreement, or the Region does not have it | Remove it from `model_agreements` |
| Plans fail for a model that AWS retired | Terraform reads the offer in every plan | Remove it from `model_agreements` |
| `Failed to validate permissions for log group` | The role cannot write | Look at your own role, or at the key policy |
| All model calls fail with `AccessDenied` | The caller has no `bedrock:ApplyGuardrail` on the enforced guardrail | See [Guardrail](#guardrail-for-every-call), or turn it off |
| No large texts and images in CloudWatch Logs | It takes at most 100 KB for a text, and no files | `large_data_bucket` |
| A setting changes back and forth | Two stacks call this module for one account and Region | Keep one call |
| Every plan shows `video_data_delivery_enabled = false` | The Region has no video in the logs, such as `ca-west-1`, and AWS does not return the value. A [bug of the provider](https://github.com/hashicorp/terraform-provider-aws/issues/49569) | Nothing. The apply changes nothing |
| Agents cannot get tokens | The key of the vault is off, or its policy does not let them | Turn it on again, and see [Key policy](#key-policy) |

#### Quotas

One logging setting and one token vault for each account and Region. AWS lists no quota for the others. An enforced guardrail uses the quota for
guardrail text of the account that calls the model: check it before you turn it on. See
[the quotas of Bedrock](https://docs.aws.amazon.com/bedrock/latest/userguide/quotas.html).

#### Sandbox test

`tests/sandbox` changes the account and Region that you are logged in to. How to run it: [module standard, file
07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **Use an account where nobody uses Bedrock.** It overwrites the logs setting and the key of the token vault, and forces a guardrail on all calls for
  some minutes. At the end the logs are off, no guardrail is forced, and the vault has the key of AWS. Put back by hand what the account had.
- Use a Region with Bedrock Guardrails and [AgentCore Identity](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/agentcore-regions.html).
- If the test stops before its last step, the vault can still have the test key. Set the AWS key by hand, see [Token vault](#token-vault).
- **It sends no form and accepts no terms**: the first stays forever and the second is a purchase. Try both by hand.
- It makes no model call. To see a log line and a large file, call a model while the settings are on.

## AWS References

- Model access, form and terms: https://docs.aws.amazon.com/bedrock/latest/userguide/model-access.html
- Logs of model calls: https://docs.aws.amazon.com/bedrock/latest/userguide/model-invocation-logging.html
- Metrics: https://docs.aws.amazon.com/bedrock/latest/userguide/monitoring-runtime-metrics.html
- Enforced guardrails: https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-enforcements.html
- Policies of a guardrail: https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails-resource-based-policies.html
- Token vault: https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/identity-data-encryption.html
