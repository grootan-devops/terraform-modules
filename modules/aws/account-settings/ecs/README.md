# AWS ECS Account Settings Module

Settings of Amazon ECS that exist once per AWS account and Region. **Call it once per account and Region.**

With only the required inputs it changes nothing. Each setting is its own input, and `null` means: this module does not touch it.

### Architecture & Managed Resources

```mermaid
flowchart LR
  inputs[The inputs that are not null] -->|name, value| setting["aws_ecs_account_setting_default.this[setting]"]
  setting -->|default for| clusters[New clusters]
  setting -->|default for| tasks[New tasks]
  setting -->|default for| servers[New EC2 servers]
  setting -->|when AWS replaces| fargate[Running Fargate tasks]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_ecs_account_setting_default.this["containerInsights"]` | When asked | `container_insights` |
| `aws_ecs_account_setting_default.this["fargateTaskRetirementWaitPeriod"]` | When asked | `fargate_update_wait_days` |
| `aws_ecs_account_setting_default.this["fargateEventWindows"]` | When asked | `fargate_update_windows` |
| `aws_ecs_account_setting_default.this["fargateFIPSMode"]` | When asked | `fargate_fips` |
| `aws_ecs_account_setting_default.this["dualStackIPv6"]` | When asked | `ipv6_addresses` |
| `aws_ecs_account_setting_default.this["awsvpcTrunking"]` | When asked | `more_tasks_per_server` |
| `aws_ecs_account_setting_default.this["defaultLogDriverMode"]` | When asked | `default_log_mode` |

These settings take no names and no tags, so there is no `tags` input. `application`, `environment` and `name` appear only in an error message.

#### Choosing inputs

| You want | Use | Good to know |
| --- | --- | --- |
| More metrics for clusters that other teams make | `container_insights = "enhanced"` | **Paid.** Counts for new clusters. `compute/ecs` always sets its own value |
| Security updates of Fargate sooner or later | `fargate_update_wait_days` | AWS recommends a short time. With `0` it starts right after its message |
| These updates only at night or at the weekend | `fargate_update_windows = true` | Then make an EC2 event window and connect it, see [below](#update-windows-for-fargate) |
| Validated encryption for US authorities | `fargate_fips = true` | Only in GovCloud, and only tasks with `X86_64` |
| IPv6 for tasks | `ipv6_addresses = true` | The VPC and the subnets must have IPv6 |
| More tasks on each own EC2 server | `more_tasks_per_server = true` | Only new servers and certain types. Each gets one more network card, with the **default security group of the VPC** |
| No lost log lines, whatever it costs | `default_log_mode = "blocking"` | **An app can stop when its logs cannot be sent.** Better set it for the one container that needs it |

#### Update windows for Fargate

`fargate_update_windows = true` only allows the windows. Make the window and connect it by hand; the tag says what it counts for:

```bash
aws ec2 create-instance-event-window --name fargate-weekend \
  --time-range StartWeekDay=saturday,StartHour=2,EndWeekDay=saturday,EndHour=10
aws ec2 associate-instance-event-window --instance-event-window-id <id> \
  --association-target "InstanceTags=[{Key=aws:ecs:clusterArn,Value=<cluster ARN>}]"
```

Other tags are `aws:ecs:serviceArn` for one service, and `aws:ecs:fargateTask` with the value `true` for all tasks. A window needs at least 4 hours a week, in parts of at least 2 hours. AWS tries to stay inside it, but does not promise it.

#### Destroy and removing a setting

AWS cannot delete these settings. When you remove an input or destroy the module, the provider writes a fixed value, **not the one from before**:

| Setting | Value after it |
| --- | --- |
| `container_insights`, `fargate_fips`, `more_tasks_per_server` | Off |
| `ipv6_addresses` | Off. **New tasks then get no IPv6 address**, also if the account had it on before |
| `fargate_update_wait_days` | 7 |
| `default_log_mode` | `non-blocking` |
| `fargate_update_windows` | The provider sends "off". AWS calls the setting a one-time step, so it is not confirmed that AWS takes it. If the destroy fails, use the command below |

To give a setting away without a change, run `terraform state rm 'module.<name>.aws_ecs_account_setting_default.this["<setting>"]'` before the input is removed.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Does not apply: each account has its own settings |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not supported by AWS: every Region has its own settings |

#### Argument coverage

| Argument of `aws_ecs_account_setting_default` | Input |
| --- | --- |
| `name` | Follows from the input that you set |
| `value` | The value of that input |
| `region` | Not an input: the Region of the provider |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Runtime Monitoring (`guardDutyActivate`) | Read-only in ECS. GuardDuty sets it, see `security/guardduty` | |
| A setting for one user or role (`put-account-setting`) | `aws ecs put-account-setting --principal-arn <arn> --name <setting> --value <value>` | Avoid it: it wins over this module |

**Not covered**, because AWS has fixed them:

- `serviceLongArnFormat`, `taskLongArnFormat` and `containerInstanceLongArnFormat`: the long names of resources are always on since April 2021.
- `tagResourceAuthorization`: the check of `ecs:TagResource` when something is made with tags is on for all accounts since 29 March 2024, and AWS took the setting away.

#### What Terraform does not show

- A setting that a user or role has for itself. If the role that runs Terraform has one, the plan shows that value and not the one of the account.
- Clusters, tasks and servers from before a change. They keep what they had.

### Security & Compliance Guardrails

- **Nothing changes without an input.** No default turns something on, off or paid.
- FIPS outside GovCloud is refused at plan, because AWS does not offer it there.
- Only administrators should have `ecs:PutAccountSettingDefault`. Everybody with `ecs:PutAccountSetting` can set a value for themselves.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for these settings. See [Destroy](#destroy-and-removing-a-setting). |
| Backup | Nothing to back up: the code is the copy. |
| KMS encryption | Nothing is stored. |
| Encryption in transit | All calls to AWS use HTTPS. `fargate_fips` for validated encryption of tasks. |
| Logs | The module makes no log group. CloudTrail records every change. |
| Alarms and alerts | None: AWS has no metric for these settings. |
| IAM | Makes no role. |
| Public access | Nothing is public. `ipv6_addresses` gives addresses; routes and security groups still decide who gets in. |
| High availability | Regional settings, managed by AWS. |
| Secrets | None. |
| Cost | The settings are free. `container_insights` `basic` and `enhanced` make each new cluster cost more. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet.
On 2026-12-25 neither the resource nor the settings used here were deprecated in the provider, and ECS was on none of the AWS maintenance, sunset or shutdown lists.

## Usage Examples

### Minimal Working Example

One setting. All others stay as they are.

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
  region = "eu-west-1"
}

module "ecs_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ecs?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ecs"

  fargate_update_wait_days = 7
}
```

### Complete Production Example

Every input, and a second call for another account and Region. The account ID and the role are placeholders. `fargate_fips = true` works only in GovCloud, so it is `false` here.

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
  region = "eu-west-1"
}

provider "aws" {
  alias  = "workload"
  region = "us-west-2"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "ecs_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ecs?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ecs"

  container_insights       = "enhanced"
  fargate_update_wait_days = 14
  fargate_update_windows   = true
  fargate_fips             = false
  ipv6_addresses           = true
  more_tasks_per_server    = true
  default_log_mode         = "non-blocking"
}

module "ecs_settings_workload" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ecs?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "ecs"

  fargate_update_wait_days = 7
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name in error messages. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name in error messages. | `string` | `**Required**` | Yes |
| `container_insights` | Default for new clusters: `off`, `basic` or `enhanced`. The last two are paid. | `string` | `null` | No |
| `fargate_update_wait_days` | Days between the message of AWS and the replacement of Fargate tasks: `0`, `7` or `14`. AWS starts with 7. | `number` | `null` | No |
| `fargate_update_windows` | `true` lets AWS replace Fargate tasks inside your EC2 event windows. There is no `false`. | `bool` | `null` | No |
| `fargate_fips` | FIPS 140 for new Fargate tasks. `true` only in GovCloud. | `bool` | `null` | No |
| `ipv6_addresses` | IPv6 addresses for new tasks in subnets with IPv6. | `bool` | `null` | No |
| `more_tasks_per_server` | More network cards for new EC2 servers, and so more tasks on each. | `bool` | `null` | No |
| `default_log_mode` | `non-blocking` can lose log lines, `blocking` can stop the app. AWS starts with `non-blocking`. | `string` | `null` | No |

## Outputs Specification

None. These settings have no ID and no ARN of their own, and no other module takes a value of this one.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| First apply | Overwrites the value that the account has now, for the inputs that are not `null` |
| Another value | Changed in place, for new clusters, tasks and servers |
| Input removed, or destroy | See [Destroy and removing a setting](#destroy-and-removing-a-setting) |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| A setting changes back and forth | Two stacks call this module for one account and Region | Keep one call |
| The plan shows another value after every apply | The role that runs Terraform has a setting for itself | `aws ecs delete-account-setting --name <setting> --principal-arn <role ARN>` |
| New own servers do not join a cluster | `more_tasks_per_server` does not work in shared subnets, or on servers with DNS names of the resource type | Turn it off, or change the subnet or server |
| Tasks fail to start in GovCloud | `fargate_fips` needs `X86_64` | Build the image for `X86_64` |

There is no quota for these settings.

### Sandbox test

`tests/sandbox` changes the account and Region you are logged in to. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **Use an account and Region where no ECS runs.** At the end IPv6 for tasks, container insights and trunking are off, the wait time is 7 days and the log mode `non-blocking`. Put back by hand what the account had before.
- It does not test `fargate_fips` (GovCloud only) and `fargate_update_windows` (no way back described).

## AWS References

- All settings: https://docs.aws.amazon.com/AmazonECS/latest/developerguide/ecs-account-settings.html
- Values: https://docs.aws.amazon.com/AmazonECS/latest/APIReference/API_PutAccountSettingDefault.html
- Updates of Fargate tasks: https://docs.aws.amazon.com/AmazonECS/latest/developerguide/prepare-task-retirement.html
- FIPS on Fargate: https://docs.aws.amazon.com/AmazonECS/latest/developerguide/ecs-fips-compliance.html
- More network cards: https://docs.aws.amazon.com/AmazonECS/latest/developerguide/container-instance-eni.html
