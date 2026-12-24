# AWS ECR Account Settings Module

Settings of a whole container registry: scanning, copies to other Regions and accounts, and who may write into it. **Call it once for each account and Region.** A second call in the same Region would
overwrite the first. The repositories are in [`compute/ecr`](../../compute/ecr/README.md).

With only the required inputs, every pushed image is scanned for known vulnerabilities, free of charge.

### Architecture & Managed Resources

```mermaid
flowchart LR
  scanning[scanning] --> scan["aws_ecr_registry_scanning_configuration.this"]
  settings[blob_mounting] --> account["aws_ecr_account_setting.this"]
  replication[replication] --> copies["aws_ecr_replication_configuration.this"]
  copies --> other[Registry in another Region or account]
  from[replicate_from, registry_statements] --> policy["aws_ecr_registry_policy.this"]
  repos[compute/ecr] --> scan
  repos --> copies
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_ecr_registry_scanning_configuration.this` | Always | `scanning` |
| `aws_ecr_account_setting.this` | Always: the current scanner and the current policy version | `blob_mounting` adds one |
| `aws_ecr_replication_configuration.this` | Off | `replication` |
| `aws_ecr_registry_policy.this` | Off | `replicate_from`, `registry_statements` |
| `aws_ecr_pull_time_update_exclusion.this["<arn>"]` | One per entry | `ignore_pulls_by` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | One per entry | `alerts` |

#### Copies

- Only images that arrive after the setting are copied.
- **Another account:** that account calls this module with `replicate_from` and your account ID. Without it nothing arrives, and nobody gets a message.
- AWS makes the repository there with its own defaults: tags can move, and the key of AWS. For your settings call `compute/ecr` there first, with the same names.

#### Plans

| Feature | Input | `BASIC` (default) | `ENHANCED` |
| --- | --- | --- | --- |
| Scan when an image is pushed | `scan_on_push` | Yes | Yes |
| Packages of programming languages | - | No | Yes |
| Scan again when a new vulnerability is known | `continuous_scan` | Fails at plan | Yes |

`BASIC` is free. `ENHANCED` is Amazon Inspector, paid for each image and each new scan: [prices](https://aws.amazon.com/inspector/pricing/). To go back, set `BASIC` and remove `continuous_scan`; the findings of Inspector end.
The `critical_findings` alert of `compute/ecr` works only with `BASIC`.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `replicate_from`, `registry_statements` |
| Create it in another Region | One call for each Region that has repositories |
| Copy it to other Regions | The settings are not copied. `replication` copies the images |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Copy images that exist already (replication backfill) | Console or CLI | |
| Copy deletions too | Console or CLI | Leave it off for a spare copy |

Creation templates of ECR are left out: `compute/ecr` already is the template.

### Security & Compliance Guardrails

- The old scanner and the old version of the registry policy are never used.
- A registry policy names each account and exact actions. `*` is refused.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not applicable: these are settings. |
| Backup | Not applicable. `replication` keeps a second copy of the images. |
| Encryption | A setting of each repository, in `compute/ecr`. |
| Encryption in transit | ECR accepts only HTTPS. |
| Logging | Not offered by ECR. Changes are in CloudTrail. |
| Alarms | No metric. See [Alerts](#alerts). |
| IAM | The module makes no role. |
| Public access | None. |
| High availability | `replication` to another Region is off. |
| Secrets | None. |
| Cost | Free. Copies cost storage and traffic, `ENHANCED` costs per image. |

#### Alerts

| Event | You get a message when |
| --- | --- |
| `cache_failed` (default) | A pull through cache cannot copy an image |
| `cache_updated` | It copied one |
| `image_replicated` | An image from another Region or account arrived in this Region |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-24: no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "ecr_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ecr?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "registry"

}
```

### Complete Production Example

**This example is paid**, because of `ENHANCED`.

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "registry"
  service_principals = {
    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:platform-prod-registry-alerts" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "registry-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "ecr_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ecr?ref=<version>"

  application     = "platform"
  environment     = "prod"
  name            = "registry"
  tags            = { Team = "platform" }
  blob_mounting   = true
  ignore_pulls_by = ["arn:aws:iam::111122223333:role/image-scanner"]

  scanning = {
    type            = "ENHANCED"
    scan_on_push    = ["*"]
    continuous_scan = ["shop-prod-*"]
  }

  replication = {
    spare   = { regions = ["us-east-1"], prefixes = ["shop-prod-"] }
    partner = { accounts = { "444455556666" = ["eu-west-1"] }, prefixes = ["base/"] }
  }

  replicate_from = {
    "555566667777" = { prefixes = ["tools/"] }
  }

  registry_statements = {
    PullThroughCache = {
      principal_arns = ["arn:aws:iam::111122223333:role/shop-prod-nodes"]
      actions        = ["ecr:BatchImportUpstreamImage", "ecr:CreateRepository"]
      prefixes       = ["docker-hub/"]
    }
  }

  alerts = {
    cache  = { sns_topic_arn = module.alerts.arn, events = ["cache_failed"] }
    copies = { sns_topic_arn = module.alerts.arn, events = ["image_replicated"], enabled = false }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags of the alerts, at most 46. | `map(string)` | `{}` | No |
| `scanning` | `{ type = "BASIC", scan_on_push = ["*"], continuous_scan = [] }`. | `object({...})` | `{}` | No |
| `replication` | Label to `{ regions = [], accounts = { <id> = [regions] }, prefixes = [] }`. | `map(object({...}))` | `{}` | No |
| `replicate_from` | Account ID to `{ prefixes = [] }`. | `map(object({...}))` | `{}` | No |
| `registry_statements` | Sid to `{ principal_arns, actions, prefixes = [] }`. | `map(object({...}))` | `{}` | No |
| `blob_mounting` | Share layers between repositories. | `bool` | `null` | No |
| `ignore_pulls_by` | Roles and users whose pulls do not count. | `set(string)` | `[]` | No |
| `alerts` | Label to `{ sns_topic_arn, events = ["cache_failed"], enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the registry. For `replication.accounts` of another account. | No |
| `alert_rule_arns` | Label to the ARN of its rule. For the policy of the SNS topic. | No |

The registry has no ARN.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| All inputs | In place |
| Removing the module | Scanning goes back to manual. The copies that exist stay |
| Removing `blob_mounting` | The setting stays in AWS. Set `false` first |

### Sandbox test

`tests/sandbox` sets the free settings of a registry. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var sandbox_second_region=<another Region>` and `-var sandbox_principal_arn=<ARN of a role in the account>`.
- **It replaces the settings of the registry in this Region**, and removes them at the end.

## AWS References

- Scanning: https://docs.aws.amazon.com/AmazonECR/latest/userguide/image-scanning.html
- Copies: https://docs.aws.amazon.com/AmazonECR/latest/userguide/replication.html
- Rights for copies: https://docs.aws.amazon.com/AmazonECR/latest/userguide/registry-permissions-create-replication.html
- Account settings: https://docs.aws.amazon.com/AmazonECR/latest/APIReference/API_PutAccountSetting.html
