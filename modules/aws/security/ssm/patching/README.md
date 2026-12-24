# AWS Systems Manager Patching Module

Keeps the servers of one account and Region patched: it looks every day what is missing, and installs patches at the time you choose. The servers
can be EC2 instances, or machines anywhere that are registered with Systems Manager. AWS calls them managed nodes.

With only the required inputs nothing is created. `patching = { targets = {...} }` only looks. **Nothing is installed or restarted before you
set `install_schedule`.**

### Architecture & Managed Resources

```mermaid
flowchart LR
  patching --> scan["aws_ssm_association.this[scan]"]
  patching -->|install_schedule| install["aws_ssm_association.this[install]"]
  baselines[patch_baselines] --> baseline["aws_ssm_patch_baseline.this[key]"]
  baseline -->|default = true| default["aws_ssm_default_patch_baseline.this[system]"] --> scan & install
  documents[security/ssm/node-management] -->|hooks, calendars| install
  scan & install -->|output| bucket[Your S3 bucket]
  scan & install -->|failed runs| rule["aws_cloudwatch_event_rule.alert[label]"] --> sns[Your SNS topic]
  scan -->|node_policy_json| role[security/iam/role of the servers]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_ssm_association.this["scan"]` | With `patching` | `patching` |
| `aws_ssm_association.this["install"]` | With `install_schedule` | `patching` |
| `aws_ssm_patch_baseline.this["<key>"]` | One for each entry | `patch_baselines` |
| `aws_ssm_default_patch_baseline.this["<system>"]` | With `default = true` | `patch_baselines[*].default` |
| `aws_cloudwatch_event_rule.alert["<label>"]` and its target | One for each entry | `alerts` |

The associations wait for the default baselines, so that the first scan already uses them (`depends_on`).

#### Before you start: the servers

| Server | What it needs |
| --- | --- |
| EC2 instance | The SSM Agent (in the AMIs of AWS), and a role with `AmazonSSMManagedInstanceCore`. Or `default_host_management` in [`account-settings/ssm`](../../../account-settings/ssm) |
| Server elsewhere | A hybrid activation, by hand: [how](../node-management/README.md#servers-outside-of-aws) |

With `output` or `baseline_override` give the role of the servers also `node_policy_json`.

#### Choosing inputs

| `patching` | Meaning |
| --- | --- |
| `targets` | Exactly one of `all_nodes = true`, `tags = { Role = ["web", "batch"] }`, `resource_group` and `node_ids`. With several tags a server needs all of them |
| `scan_schedule` | Looks what is missing and changes nothing. Every day at 01:00 UTC, and once at the apply |
| `install_schedule` | Installs, in UTC, such as `cron(0 2 ? * SUN *)`. One weekday or all, no months |
| `reboot` | `true` restarts a server when a patch needs it |
| `max_concurrency`, `max_errors` | How many servers at the same time, and after how many errors to stop, such as `10%` or `2`. Only for the installation |
| `hooks` | Command documents, by name or ARN: `before_install`, `after_install` (before the restart), `at_the_end`. Not on macOS |
| `calendars` | Change Calendars, by name or ARN. The installation runs only while they are open |
| `baseline_override` | Other rules for these servers, see [below](#patch-baselines) |
| `output` | S3 bucket for the full output. `kms_key_arn` is the key of the bucket. Leave it out for a bucket with `aws_key` |

- A change in Terraform never starts an installation: it waits for the schedule (`apply_only_at_cron_interval`).
- New servers get their first scan when they start, and are patched at the next `install_schedule`.
- For servers with another time or other rules call the module again with another `name`.

#### Patching: three ways, and which one

| Way | Where | Use it for |
| --- | --- | --- |
| **State Manager** | This module | One account and Region. A patch policy makes the same inside each account |
| Patch policy (Quick Setup) | The console | Many accounts at once, see [below](#many-accounts) |
| Maintenance window | [`node-management`](../node-management) with the document `AWS-RunPatchBaseline` | Only when patching is one step among others, or must stop at a fixed time |

- **Why not a maintenance window by default:** AWS recommends a patch policy in its place. A server that starts after the window waits for the
  next one, and a window has no compliance report of its own.
- **Patch groups are left out.** They exist in the console only for accounts that used them before 22 December 2022, and patch policies do not use them.
- Do not use two ways for the same server: the last scan replaces the result of the one before.

#### Many accounts

| You want | Do |
| --- | --- |
| Everything in Terraform | One call for each account and Region: `providers = { aws = aws.<alias> }` |
| One setting for the whole organization, also for new accounts | A patch policy in the console of Quick Setup, in the management account: [how](https://docs.aws.amazon.com/systems-manager/latest/userguide/quick-setup-patch-manager.html). AWS recommends it. It works in 16 Regions |

This module does not make the patch policy, see [Not covered](#not-covered). `patch_baselines` can be used in one.

#### Patch baselines

A baseline says which patches are approved. Without your own, AWS has one for each system: mostly critical and important security patches after
7 days.

| Your baseline counts | How |
| --- | --- |
| For every server with this system in the account and Region, **also those of other teams** | `default = true` |
| Only for some servers | Store `patch_baselines_json` in S3, and name the file in `baseline_override` |
| In a patch policy | Choose it in the console of Quick Setup |
| Nowhere | `default = false` (the default) and nothing else |

- **Only one call for each account and Region should have `default = true` for a system.** Two calls overwrite each other at each apply. After a destroy the
  baseline of AWS is the default again, for all.
- A baseline with `default = true` does not change a patch policy.
- With `baseline_override` AWS does not write the result into the compliance report, only into the output of the run.
- `filters` have the names of AWS: `CLASSIFICATION` and `SEVERITY` for Amazon Linux, Red Hat and SUSE, `PRIORITY` and `SECTION` for Debian and Ubuntu,
  `CLASSIFICATION` and `MSRC_SEVERITY` for Windows.
- CentOS Stream needs `non_security = true`, because its packages have no class.
- Debian and Ubuntu have no release dates, so `approve_after_days` does not count: patches are approved at once.
- Amazon Linux 2 is refused: it has had no security patches since 30 June 2026.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }`. See [Many accounts](#many-accounts) |
| Use it from another account | Not supported by AWS: an association and a baseline work only in their account |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not supported by AWS. Call the module again there |

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_ssm_association` | `name`, `parameters` | `patching.reboot`, `hooks`, `baseline_override` |
| | `targets`, `schedule_expression` | `targets`, `scan_schedule`, `install_schedule` |
| | `max_concurrency`, `max_errors`, `compliance_severity`, `calendar_names`, `output_location` | `max_concurrency`, `max_errors`, `severity`, `calendars`, `output` |
| | `apply_only_at_cron_interval`, `document_version`, `sync_compliance` | Fixed: only the installation waits, `$DEFAULT`, `AUTO` |
| | `automation_target_parameter_name`, `wait_for_success_timeout_seconds` | Not used: for runbooks, and niche |
| `aws_ssm_patch_baseline` | `operating_system`, `description`, `approved_patches`, `rejected_patches` | Same name |
| | `approval_rule` | `rules` |
| | `approved_patches_compliance_level`, `approved_patches_enable_non_security`, `rejected_patches_action` | `approved_patches_severity`, `approved_patches_non_security`, `block_rejected_dependencies` |
| | `global_filter`, `source`, `available_security_updates_compliance_status` | Not used: few people need them |
| `aws_ssm_default_patch_baseline` | `baseline_id`, `operating_system` | `patch_baselines[*].default` |
| All | `tags` | `tags` plus the governance tags |
| | `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| `aws_ssmquicksetup_configuration_manager` (patch policy) | It runs in the management account, needs its onboarding and two roles with fixed names, and makes stack sets, functions, roles and a bucket that Terraform does not show. The roles of the servers need a tag by hand after the apply. No sandbox can test it |
| `aws_ssm_patch_group` | Replaced by patch policies |
| `InstallOverrideList` (a list of single patches) | For an emergency, not for a schedule: use Run Command in the console |

#### What this module cannot set

The Terraform provider has no argument for this setting (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| **Role of State Manager** (`AssociationDispatchAssumeRole`) | `aws_ssm_association` cannot ([issue](https://github.com/hashicorp/terraform-provider-aws/issues/51025)). `AWS::SSM::Association` with `aws_cloudcontrolapi_resource` can, but does not show changes by hand | See below |

**Know this:** without this role State Manager works with the service-linked role of Systems Manager. **AWS is phasing that out, and has named no date.** The scan and
the installation of this module rest on it. When AWS names a date, or the provider gets the argument, the module must change. Until then nothing is to do.

#### What Terraform does not show

- Which patches are missing. Look at Patch Manager in the console.
- Servers without an agent or without rights: they are not managed nodes, and nobody patches them.

### Security & Compliance Guardrails

- **Nothing is installed or restarted without `install_schedule`.**
- **A default baseline for the whole account is a visible choice.**
- **The document runs as root.** Who can change this module can run commands on its servers.
- Old patch documents of AWS are not used: only `AWS-RunPatchBaseline` and `AWS-RunPatchBaselineWithHooks`.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AWS |
| Backup and recovery | Not needed: everything is in the code. Make a snapshot of a server before an installation with a hook or AWS Backup |
| KMS encryption | Nothing here stores data. The output is encrypted by your bucket |
| Encryption in transit | Systems Manager has only HTTPS |
| Logs | The output in S3 (`output`), off by default. AWS cannot send it to CloudWatch Logs |
| Alarms and alerts | No alarm: AWS has only metrics for all commands of the account. `alerts` for failed runs, off by default |
| IAM | No role. `node_policy_json` names only your bucket, your file and their keys |
| Public access | Never |
| High availability | `max_concurrency` keeps the other servers running during an installation |
| Secrets | None |
| Cost | Free on EC2. Servers outside of AWS and S3 cost money. See [prices](https://aws.amazon.com/systems-manager/pricing/). Give the bucket a lifecycle rule |

#### Alerts

Off by default. Each entry sends a message to one SNS topic when a scan or an installation of this module failed. `enabled = false` pauses it.

- A missing patch is not a failed run. See the compliance report for it.
- The topic must allow `events.amazonaws.com`, and so must its key. The complete example shows both.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider, and Patch Manager was not on the AWS lists of retired services.

## Usage Examples

### Minimal Working Example

Looks for missing patches every night, and installs them on Sundays at 02:00 UTC.

```hcl
module "servers" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/patching?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "servers"

  patching = {
    targets          = { tags = { Application = ["shop"] } }
    install_schedule = "cron(0 2 ? * SUN *)"
  }
}
```

### Complete Production Example

1. `patching` uses every input but `baseline_override`: a step before each installation, a calendar, the output in S3, two baselines and an alert.
   The baseline `linux` counts for the whole account and Region.
2. `steps` makes the document and the calendar.
3. `old_servers_patching` patches two servers with the rules in a file, here both baselines of the first call.
4. `server_role` is for the instances.

All IDs are placeholders. `hooks` cannot be combined with `baseline_override`.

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
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-server-alerts"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "servers"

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
  name        = "server-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "output" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "server-output"
  kms_key_arn = module.kms.arn
  retention   = { delete_after_days = 90 }
}

module "steps" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/node-management?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "steps"

  documents = {
    drain = {
      content = yamlencode({
        schemaVersion = "2.2"
        description   = "Take the server out of the load balancer."
        mainSteps     = [{ action = "aws:runShellScript", name = "drain", inputs = { runCommand = ["/opt/shop/drain.sh"] } }]
      })
    }

    no-work = {
      type    = "ChangeCalendar"
      content = "BEGIN:VCALENDAR\r\nPRODID:-//AWS//Change Calendar 1.0//EN\r\nVERSION:2.0\r\nX-CALENDAR-TYPE:DEFAULT_OPEN\r\nX-WR-CALDESC:No work during the sale\r\nBEGIN:VEVENT\r\nDTSTAMP:20261201T000000Z\r\nUID:sale-2027@example.com\r\nDTSTART:20271126T000000Z\r\nDTEND:20271130T000000Z\r\nSUMMARY:Sale\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
    }
  }
}

module "patching" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/patching?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "servers"
  tags        = { Team = "orders" }

  patching = {
    targets          = { tags = { Application = ["shop"] } }
    scan_schedule    = "cron(0 1 ? * * *)"
    install_schedule = "cron(0 2 ? * SUN *)"
    reboot           = true
    max_concurrency  = "25%"
    max_errors       = "1"
    severity         = "HIGH"
    calendars        = [module.steps.document_arns["no-work"]]
    hooks            = { before_install = module.steps.document_names["drain"] }
    output           = { bucket_name = module.output.id, prefix = "patching/", kms_key_arn = module.kms.arn }
  }

  patch_baselines = {
    linux = {
      operating_system = "AMAZON_LINUX_2023"
      default          = true
      description      = "Security patches after 3 days."

      rules = [{
        filters            = { CLASSIFICATION = ["Security"], SEVERITY = ["Critical", "Important"] }
        approve_after_days = 3
        severity           = "CRITICAL"
      }]

      rejected_patches            = ["mysql*"]
      block_rejected_dependencies = true
    }

    windows = {
      operating_system = "WINDOWS"
      rules            = [{ filters = { CLASSIFICATION = ["SecurityUpdates"], MSRC_SEVERITY = ["Critical", "Important"] } }]
    }
  }

  alerts = {
    team = { sns_topic_arn = module.alerts.arn, enabled = true }
  }
}

resource "aws_s3_object" "rules" {
  bucket       = module.output.id
  key          = "rules.json"
  content      = module.patching.patch_baselines_json
  content_type = "application/json"
}

module "old_servers_patching" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/patching?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "old-servers"

  patching = {
    targets           = { node_ids = ["i-0123456789abcdef0", "mi-0123456789abcdef0"] }
    install_schedule  = "cron(0 3 ? * SUN#1 *)"
    baseline_override = { file = "s3://${aws_s3_object.rules.bucket}/${aws_s3_object.rules.key}", kms_key_arn = module.kms.arn }
  }
}

module "server_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application             = "shop"
  environment             = "prod"
  name                    = "server"
  trusted_services        = ["ec2.amazonaws.com"]
  create_instance_profile = true
  managed_policy_arns     = ["arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"]
  inline_policies = {
    patching    = { json = module.patching.node_policy_json }
    old-servers = { json = module.old_servers_patching.node_policy_json }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-` | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 60 characters | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `patching` | `{ targets, scan_schedule = "cron(0 1 ? * * *)", install_schedule, reboot = true, max_concurrency = "10%", max_errors = "10%", severity, calendars, hooks = { before_install, after_install, at_the_end }, baseline_override = { file, kms_key_arn }, output = { bucket_name, prefix, region, kms_key_arn } }` | `object({...})` | `null` | No |
| `patch_baselines` | Key to `{ operating_system, description, default = false, rules = [{ filters, approve_after_days = 7, approve_until, severity, non_security }], approved_patches, approved_patches_severity, approved_patches_non_security, rejected_patches, block_rejected_dependencies }` | `map(object({...}))` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, enabled = true }`, see [Alerts](#alerts) | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `association_ids` | `scan` and `install` to the ID | No |
| `patch_baseline_ids` | Key to the ID, to find it in Quick Setup | No |
| `patch_baselines_json` | The rules of all baselines, for a file in S3 and `baseline_override` | No |
| `node_policy_json` | For `inline_policies` of the role of the servers in `security/iam/role`. Null without `output` and `baseline_override` | No |

There is no single `id` or `arn`: the module has several main resources.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| Any change of `scan_schedule` or `targets` | **The scan runs at once.** The installation waits for its schedule |
| `hooks` added or removed | The installation gets another document, so its association is made again |
| `operating_system` of a baseline | A new baseline |
| `default` from true to false | The baseline of AWS is the default again, for the whole account and Region |
| `install_schedule` removed | Only the scan stays |

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| A server is not in the list | No agent, no role, or no way to the endpoints of Systems Manager | [Before you start](#before-you-start-the-servers) |
| A run fails on every server | No way to the package sources, or to the S3 buckets of AWS for patches | [Requirements](https://docs.aws.amazon.com/systems-manager/latest/userguide/patch-manager-prerequisites.html) |
| No output in the bucket | The role of the servers has no `node_policy_json`, or `output.kms_key_arn` is missing for a bucket with your own key | Set both |
| `InvalidTarget` | A resource group with more than 5 tags or values | Use `tags` |
| The plan changes the default baseline each time | Two calls have `default = true` for one system | Keep one |

#### Quotas

For each account and Region: 50 patch baselines, 2,000 associations and 20 for one server, 2,400 servers. See
[the limits](https://docs.aws.amazon.com/general/latest/gr/ssm.html).

#### Sandbox test

`tests/sandbox` creates the scan, the installation, three baselines and an alert, for servers that do not exist, and then removes all but the scan. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1`. **While it runs, the default patch baseline for Amazon Linux 2023 of the account is another one.**
- The KMS key stays in "Pending deletion" for 7 days.
- It does not patch a real server, and does not test if the messages arrive.

## Known caveats

- AWS picks the approved patches for each server at its time. Servers that are patched hours apart can get different patches. In a maintenance window all get
  the same.

## AWS References

- Patch policies and what AWS recommends: https://docs.aws.amazon.com/systems-manager/latest/userguide/patch-manager-policies.html
- The document: https://docs.aws.amazon.com/systems-manager/latest/userguide/patch-manager-aws-runpatchbaseline.html
- Hooks: https://docs.aws.amazon.com/systems-manager/latest/userguide/patch-manager-aws-runpatchbaselinewithhooks.html
- Other rules from a file: https://docs.aws.amazon.com/systems-manager/latest/userguide/patch-manager-baselineoverride-parameter.html
- Baselines of AWS: https://docs.aws.amazon.com/systems-manager/latest/userguide/patch-manager-predefined-and-custom-patch-baselines.html
- When associations run: https://docs.aws.amazon.com/systems-manager/latest/userguide/state-manager-about.html
- Schedules: https://docs.aws.amazon.com/systems-manager/latest/userguide/reference-cron-and-rate-expressions.html
