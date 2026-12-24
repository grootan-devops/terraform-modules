# AWS Systems Manager Node Management Module

Runs work on servers: your own documents, State Manager associations, maintenance windows, and the copy of the inventory to S3. The servers can be
EC2 instances, or machines anywhere that are registered with Systems Manager. AWS calls them managed nodes.

With only the required inputs nothing is created. For patches use [`patching`](../patching). For a shell without SSH use
[`account-settings/ssm`](../../../account-settings/ssm).

### Architecture & Managed Resources

```mermaid
flowchart LR
  documents --> document["aws_ssm_document.this[key]"]
  associations --> association["aws_ssm_association.this[key]"]
  document --> association
  windows[maintenance_windows] --> window["aws_ssm_maintenance_window.this[key]"] --> task["aws_ssm_maintenance_window_task.this[key/task]"]
  document --> task
  role[security/iam/role: maintenance window] -->|service_role_arn| task
  runbooks[security/iam/role: automation] -->|AutomationAssumeRole| association & task
  logs[task_logs] --> group[observability/cloudwatch/log-group] --> task
  kms[security/kms] -->|kms_key_arn| group
  association & window -->|failed runs| rule["aws_cloudwatch_event_rule.alert[label]"] --> sns[Your SNS topic]
  sync["aws_ssm_resource_data_sync.this[key]"] --> bucket[Your S3 bucket]
  document -->|document_names, document_arns| patching[security/ssm/patching]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_ssm_document.this["<key>"]` | One for each entry | `documents` |
| `aws_ssm_association.this["<key>"]` | One for each entry | `associations` |
| `aws_ssm_maintenance_window.this["<key>"]`, its target and its tasks | One for each entry | `maintenance_windows` |
| `aws_ssm_resource_data_sync.this["<key>"]` | One for each entry | `data_syncs` |
| `module.window_role[0]` | With a maintenance window, unless you bring your own | `roles.maintenance_window` |
| `module.automation_role[0]` | When a runbook runs and `roles.automation` has rights, unless you bring your own | `roles.automation` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `module.task_log_group[0]` | With `create = true` | `task_logs`, `encryption`, `kms_key_arn` |
| `aws_cloudwatch_event_rule.alert["<label>"]` and its target | One for each entry | `alerts` |

The associations and tasks wait for the roles, because AWS checks a role when it starts (`depends_on`).

#### Before you start: the nodes

| Node | What makes it a managed node |
| --- | --- |
| EC2 instance | The SSM Agent (in the AMIs of AWS), and a role with `AmazonSSMManagedInstanceCore`. Or `default_host_management` in [`account-settings/ssm`](../../../account-settings/ssm), without a role for each |
| Server elsewhere | A hybrid activation, by hand, see [below](#servers-outside-of-aws) |

With `output` or `task_logs` give the role of the nodes also `node_policy_json`. It has the log group, the buckets and the keys of the buckets.
`output.kms_key_arn` is the key of the bucket: without it the nodes cannot write to a bucket with your own key. Leave it
out for a bucket with `aws_key`.

#### Choosing inputs

| You need | Use |
| --- | --- |
| Something that must always be so: an agent, a setting, the inventory. Also on new servers | `associations` |
| Work at a fixed time with a hard end, or several steps in an order | `maintenance_windows` |
| Patches | [`patching`](../patching) |
| A shell on a server without SSH, keys or open ports | [`account-settings/ssm`](../../../account-settings/ssm) |
| A Lambda function or state machine at a fixed time | [`integration/eventbridge/scheduler`](../../../integration/eventbridge/scheduler) |
| The inventory of all servers in S3, for Athena | `data_syncs` and an association with `AWS-GatherSoftwareInventory` |

| `targets` | Meaning |
| --- | --- |
| `all_nodes = true` | Every node of this account and Region, also new ones. Not in a maintenance window |
| `tags = { Role = ["web", "batch"] }` | Nodes with one of the values. With several tags a node needs all of them |
| `resource_group = "web"` | Nodes of this resource group |
| `node_ids = ["i-...", "mi-..."]` | Exactly these |

Take exactly one. **Who can write an association or a document can do everything on its nodes**, because the agent runs as root.

#### Associations

- `run_now = true` (default) runs at the apply, **after each change here**, on new servers and by the schedule. `false` waits for the
  schedule, and needs a cron.
- The schedule is in UTC. At least 30 minutes between two runs, no months, and one weekday or all.
- A runbook acts on AWS, not on the server. It needs [a role](#roles). With `targets` it runs once for each target, and `target_parameter`
  names the parameter that gets the ID, such as `InstanceId`.
- `parameters` takes one text for each parameter. The provider cannot send a list with several entries.
- Set `severity` to see it in the compliance report, and `calendars` to stop it on some days.

#### Maintenance windows

- `schedule` has six fields: `cron(<minute> <hour> <day> <month> <weekday> <year>)`, in `timezone`. `offset_days = 1` with
  `SAT#2` is the day after the second Saturday.
- In the last `cutoff_hours` no new task starts. A task that runs goes on, unless `cancel_at_cutoff = true`.
- Tasks with the same `priority` run at the same time. The next number starts when they are done, **also when they failed**.
- A runbook in a window with `targets` runs once for each node. Use `{{RESOURCE_ID}}` for its ID, or `run_once = true`.
- `parameters` are in the state. Never write a secret there.

#### Roles

| Role | Made | Rights |
| --- | --- | --- |
| Maintenance window | With the first window | `ssm:SendCommand` for the documents of the tasks, on the nodes of this account and Region. Start of these runbooks only |
| Automation | When a runbook is used and you give it rights | **What you write in `roles.automation.statements`.** AWS cannot say what a runbook needs: read its page, or its steps |

- `*` as the resource: `ssm:CancelCommand`, `ssm:DescribeInstanceInformation`, `ssm:GetCommandInvocation`, `ssm:ListCommands`,
  `ssm:ListCommandInvocations`, `tag:GetResources` and `resource-groups:ListGroups` have no resource in IAM.
- The automation role trusts only automations of this account. The page of AWS about maintenance windows shows no such condition, so the first role has none.
- A runbook must have the parameter `AutomationAssumeRole` and use it as `assumeRole`. The runbooks of AWS have it.
- If you pass `AutomationAssumeRole` yourself in a window, extend the window role with `iam:PassRole` for it.
- **State Manager has a third role that this module does not set**, see [What this module cannot set](#what-this-module-cannot-set).

#### Servers outside of AWS

The resource `aws_ssm_activation` is left out: it writes the activation code into the state, and anybody with the code can register a server.
Make the activation by hand:

```bash
aws ssm create-activation --iam-role <name of a role that trusts ssm.amazonaws.com> \
  --registration-limit 10 --expiration-date 2030-01-31T00:00:00Z --tags Key=Application,Value=shop
```

- The role needs `AmazonSSMManagedInstanceCore` and `node_policy_json`. Make it with `security/iam/role`.
- [Install the agent](https://docs.aws.amazon.com/systems-manager/latest/userguide/hybrid-multicloud-ssm-agent-install-linux.html) with the code. The
  server gets an ID such as `mi-0123456789abcdef0`, and works like an EC2 instance here.
- Run Command and Session Manager cost money on these servers.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Documents: `document_arns` with [`security/ram`](../../ram), in the same Region. The other account uses the ARN. The inventory: `share_with_organization`. The rest is not supported by AWS |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`; for `task_logs` with a key of that Region |
| Copy it to other Regions | Not supported by AWS. Call the module again there |

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_ssm_document` | `name`, `content`, `target_type`, `version_name` | The key of `documents`, same name |
| | `document_type`, `document_format` | `type`; the format is found from the content |
| | `permissions` | `public` |
| | `attachments_source` | Not used: only for software packages (Distributor) |
| `aws_ssm_association` | `name` | `document` or `runbook` |
| | `schedule_expression`, `apply_only_at_cron_interval` | `schedule`, `run_now` |
| | `automation_target_parameter_name`, `calendar_names`, `compliance_severity` | `target_parameter`, `calendars`, `severity` |
| | `output_location` | `output` |
| | `wait_for_success_timeout_seconds` | Not used: niche |
| | `document_version`, `parameters`, `targets`, `max_concurrency`, `max_errors` | Same name |
| | `sync_compliance` | Always `AUTO` |
| `aws_ssm_maintenance_window` | All but `region`, `allow_unassociated_targets` | `maintenance_windows` |
| | `allow_unassociated_targets` | Always `false`: the nodes are in `targets` |
| `aws_ssm_maintenance_window_target` | `targets`, `resource_type` | `maintenance_windows[*].targets` |
| | `owner_information` | Not used: a free text for events |
| `aws_ssm_maintenance_window_task` | `task_arn`, `task_type`, `priority`, `cutoff_behavior`, `max_*`, `service_role_arn` | `maintenance_windows[*].tasks`, `roles` |
| | `run_command_parameters` | `parameters`, `document_version`, `timeout_seconds`, `output`, `task_logs` |
| | `document_hash`, `comment`, `notification_config` and its `service_role_arn` | Not used: niche. `alerts` needs no extra role |
| | `lambda_parameters`, `step_functions_parameters` | Not used: `integration/eventbridge/scheduler` does it |
| `aws_ssm_resource_data_sync` | All but `region` | `data_syncs`. `sync_format` has only one value |
| All | `tags` | `tags` plus the governance tags |
| | `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| `aws_ssm_patch_baseline`, `aws_ssm_default_patch_baseline`, `aws_ssm_patch_group`, `aws_ssmquicksetup_configuration_manager` | Patching: [`patching`](../patching), which also says why the last two are not used |
| Session Manager | One document counts for the whole account and Region: [`account-settings/ssm`](../../../account-settings/ssm) |
| Tasks with a Lambda function or a state machine | [`integration/eventbridge/scheduler`](../../../integration/eventbridge/scheduler) |
| Software packages (document type Package) | Few people need them |
| `aws_ssm_activation` | The code would be in the state, see [Servers outside of AWS](#servers-outside-of-aws) |
| `aws_ssm_service_setting` | For the whole account: [`account-settings/ssm`](../../../account-settings/ssm) |
| Change Manager, Application Manager, Incident Manager | Closed to new customers. Document types for them are refused |
| Sharing documents by account ID (`permissions`) | AWS recommends `security/ram`, which also takes an organization. Both together do not work on one document |
| The old documents `AWS-ApplyPatchBaseline`, `AWS-FindWindowsUpdates`, `AWS-InstallMissingWindowsUpdates`, `AWS-InstallSpecificWindowsUpdates`, `AWS-RunAnsiblePlaybook`, `AWS-ListWindowsInventory` | AWS no longer supports them. The plan stops |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| **Role of State Manager** (`AssociationDispatchAssumeRole`) | `aws_ssm_association` cannot ([issue](https://github.com/hashicorp/terraform-provider-aws/issues/51025)). `AWS::SSM::Association` with `aws_cloudcontrolapi_resource` can, but does not show changes by hand | See below |
| Days after the schedule (`ScheduleOffset`), and longest time (`Duration`), of an association | The first also with Cloud Control, both with `aws ssm update-association` | Use a maintenance window for both |
| One association for many accounts (`TargetLocations`) | `aws ssm create-association --target-locations` | Call the module for each account |
| Stop on a CloudWatch alarm (`AlarmConfiguration`) | AWS CLI | |
| Data sync for OpsCenter (`SyncFromSource`) | Console of OpsCenter, or `aws ssm create-resource-data-sync --sync-type SyncFromSource` | The page Explorer ends on 31 December 2026, the sync stays |

**Know this:** without its own role State Manager works with the service-linked role of Systems Manager. **AWS is phasing that out, and has named no date.** All
`associations` rest on it. When AWS names a date, or the provider gets the argument, the module must change. Until then nothing is to do.

#### What Terraform does not show

- If a run failed. Look at State Manager and Compliance in the console, or use `alerts`.
- Nodes that have no agent or no rights: they are not managed nodes, and no document runs there.

### Security & Compliance Guardrails

- **The document runs as root.** Who can change this module can do everything on its nodes.
- **Documents are private.** `public = true` is a choice for each, and `account-settings/ssm` blocks it for the account.
- **The key is checked before anything is created:** enabled, yours, symmetric, and in the same account and Region.
- **Documents and parameters are not secret.** Read a secret inside the script, from Secrets Manager or Parameter Store.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AWS |
| Backup and recovery | Not supported, and not needed: everything is in the code. AWS keeps old versions of documents |
| KMS encryption | Log group: your key by default, `aws_key` as a choice. AWS has no key setting for the other resources |
| Encryption in transit | Systems Manager has only HTTPS |
| Logs | `task_logs`, off by default, 3 days, with your key. Associations write only to S3 (`output`) |
| Alarms and alerts | No alarm: AWS has only metrics for all commands of the account. `alerts` for failed runs, off by default |
| IAM | Two roles with only the rights for the tasks, see [Roles](#roles). The policy for the nodes is an output |
| Public access | Off. `documents[*].public` for one document |
| High availability | Managed by AWS in the Region |
| Secrets | None. The code of an activation stays out of Terraform |
| Cost | Free on EC2, but runbook steps, logs and S3 cost money, and so does Run Command on servers outside of AWS. See [prices](https://aws.amazon.com/systems-manager/pricing/). Give the bucket a lifecycle rule |

#### Alerts and logs

Alerts are off by default. Each entry sends its events to one SNS topic. `enabled = false` pauses it.

| Event | When |
| --- | --- |
| `association_failed` | A run of an association of this module failed |
| `window_failed` | A maintenance window failed, took too long, or was left out because the last one still ran |

- The topic must allow `events.amazonaws.com`, and so must its key. The complete example shows both.
- The log group of `task_logs` is `/aws/ssm/<application>-<environment>-<name>/tasks`. The key must allow `logs.<region>.amazonaws.com`, as in the complete example.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider. Of Systems Manager, Change Manager, Application Manager and Incident Manager were on the AWS list of
services in maintenance, and this module uses none of them.

## Usage Examples

### Minimal Working Example

Keeps the SSM Agent of every node up to date.

```hcl
module "servers" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/node-management?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "servers"

  associations = {
    agent = {
      document = "AWS-UpdateSSMAgent"
      targets  = { all_nodes = true }
      schedule = "rate(14 days)"
    }
  }
}
```

### Complete Production Example

1. `servers` uses every input: documents, associations, a maintenance window with a document and two runbooks, logs, the inventory in S3 and an alert.
2. `output` is a bucket with your key, `inventory` one with the key of AWS that Systems Manager may write to.
3. `server_role` is for the instances.
4. `share` lets another account use the document `drain`.

All IDs are placeholders.

These cannot be combined: `document` with `runbook`, `role` with the other fields of `roles`, and `kms_key_arn` with `encryption = "aws_key"`.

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
  topic_arn         = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-server-alerts"
  log_groups        = "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/ssm/shop-prod-servers/*"
}


module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "servers"

  key_policy_statements = {
    cloudwatch-logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = [local.log_groups] }]
    }
  }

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

module "inventory" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "server-inventory"
  encryption  = "aws_key"
  retention   = { delete_after_days = 90 }

  policy_statements = {
    CheckBucket = {
      actions           = ["s3:GetBucketAcl"]
      resource_suffixes = [""]
      principals        = [{ type = "Service", identifiers = ["ssm.amazonaws.com"] }]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }

    WriteInventory = {
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/inventory/*/accountid=${local.account_id}/*"]
      principals        = [{ type = "Service", identifiers = ["ssm.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:ssm:*:${local.account_id}:resource-data-sync/*"] },
      ]
    }
  }
}

module "servers" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/node-management?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "servers"
  tags        = { Team = "orders" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  documents = {
    drain = {
      content = yamlencode({
        schemaVersion = "2.2"
        description   = "Take the server out of the load balancer."
        mainSteps     = [{ action = "aws:runShellScript", name = "drain", inputs = { runCommand = ["/opt/shop/drain.sh"] } }]
      })
    }

    restart = {
      type        = "Automation"
      target_type = "/AWS::EC2::Instance"

      content = yamlencode({
        schemaVersion = "0.3"
        description   = "Restart one server."
        assumeRole    = "{{ AutomationAssumeRole }}"

        parameters = {
          AutomationAssumeRole = { type = "AWS::IAM::Role::Arn" }
          InstanceId           = { type = "AWS::EC2::Instance::Id" }
        }

        mainSteps = [{
          name   = "restart"
          action = "aws:executeAwsApi"
          inputs = { Service = "ec2", Api = "RebootInstances", InstanceIds = ["{{ InstanceId }}"] }
        }]
      })
    }

    report = {
      type = "Automation"

      content = yamlencode({
        schemaVersion = "0.3"
        description   = "List the servers."
        assumeRole    = "{{ AutomationAssumeRole }}"
        parameters    = { AutomationAssumeRole = { type = "AWS::IAM::Role::Arn" } }

        mainSteps = [{
          name   = "list"
          action = "aws:executeAwsApi"
          inputs = { Service = "ec2", Api = "DescribeInstances" }
        }]
      })
    }

    no-work = {
      type    = "ChangeCalendar"
      content = "BEGIN:VCALENDAR\r\nPRODID:-//AWS//Change Calendar 1.0//EN\r\nVERSION:2.0\r\nX-CALENDAR-TYPE:DEFAULT_OPEN\r\nX-WR-CALDESC:No work during the sale\r\nBEGIN:VEVENT\r\nDTSTAMP:20261201T000000Z\r\nUID:sale-2027@example.com\r\nDTSTART:20271126T000000Z\r\nDTEND:20271130T000000Z\r\nSUMMARY:Sale\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
    }
  }

  associations = {
    agent = {
      document = "AWS-UpdateSSMAgent"
      targets  = { all_nodes = true }
      schedule = "rate(14 days)"
    }

    inventory = {
      document   = "AWS-GatherSoftwareInventory"
      targets    = { all_nodes = true }
      schedule   = "rate(30 minutes)"
      parameters = { applications = "Enabled", networkConfig = "Enabled" }
    }

    monday-restart = {
      runbook          = "restart"
      targets          = { tags = { Role = ["batch"] } }
      target_parameter = "InstanceId"
      schedule         = "cron(0 5 ? * MON *)"
      run_now          = false
      max_concurrency  = "1"
      max_errors       = "0"
      severity         = "HIGH"
      calendars        = ["no-work"]
    }
  }

  maintenance_windows = {
    database = {
      description    = "Work on the database servers."
      schedule       = "cron(0 22 ? * SAT#2 *)"
      timezone       = "Europe/Berlin"
      duration_hours = 4
      cutoff_hours   = 1
      offset_days    = 1
      targets        = { tags = { Role = ["database"] } }

      tasks = {
        clean-up = {
          document         = "AWS-RunShellScript"
          parameters       = { commands = ["/opt/shop/clean-up.sh"] }
          priority         = 1
          timeout_seconds  = 1800
          cancel_at_cutoff = true
          max_concurrency  = "1"
          max_errors       = "0"
          output           = { bucket_name = module.output.id, prefix = "tasks/", kms_key_arn = module.kms.arn }
        }

        restart = {
          runbook    = "restart"
          parameters = { InstanceId = ["{{RESOURCE_ID}}"] }
          priority   = 2
        }

        report = {
          runbook  = "report"
          run_once = true
          priority = 3
        }
      }
    }
  }

  roles = {
    automation = {
      statements = {
        RestartServers = {
          actions    = ["ec2:RebootInstances"]
          resources  = ["arn:aws:ec2:${local.region}:${local.account_id}:instance/*"]
          conditions = [{ test = "StringEquals", variable = "aws:ResourceTag/Application", values = ["shop"] }]
        }

        FindServers = {
          actions   = ["ec2:DescribeInstances", "tag:GetResources"]
          resources = ["*"]
        }
      }
    }
  }

  task_logs = { create = true, retention_in_days = 3 }

  data_syncs = {
    inventory = { bucket_name = module.inventory.ready.name, prefix = "inventory" }
  }

  alerts = {
    team = {
      sns_topic_arn = module.alerts.arn
      events        = ["association_failed", "window_failed"]
      enabled       = true
    }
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
  inline_policies         = { node-management = { json = module.servers.node_policy_json } }
}

module "share" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "documents"

  shares = {
    drain = {
      resource_arns = [module.servers.document_arns["drain"]]
      share_with    = [local.reporting_account]
    }
  }
}
```

## Inputs Specification

`targets` is `{ all_nodes = false, node_ids = [], tags = {}, resource_group = null }`, and `output` is `{ bucket_name, prefix, region, kms_key_arn }`, for a task
without `region`.

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and `-`, not `aws...`, `amazon...` or `amzn...` | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default | `string` | `**Required**` | Yes |
| `name` | Last part of the name. All three together have at most 60 characters | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `encryption` | Key of the log group: `customer_key` or `aws_key` | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric key in the same account and Region. Needed with `customer_key` for `task_logs`, not allowed with `aws_key` | `string` | `null` | No |
| `documents` | Key to `{ content, type = "Command", target_type, version_name, public = false }` | `map(object({...}))` | `{}` | No |
| `associations` | Key to `{ document or runbook, document_version = "$DEFAULT", parameters, targets, target_parameter, schedule, run_now = true, max_concurrency = "10%", max_errors = "10%", severity, calendars, output }` | `map(object({...}))` | `{}` | No |
| `maintenance_windows` | Key to `{ schedule, timezone = "Etc/UTC", duration_hours = 3, cutoff_hours = 1, offset_days, start_date, end_date, description, enabled = true, targets, tasks }`. A task is `{ document or runbook, document_version, parameters = { <name> = [<values>] }, run_once = false, priority = 1, max_concurrency = "10%", max_errors = "10%", timeout_seconds = 3600, cancel_at_cutoff = false, description, output }` | `map(object({...}))` | `{}` | No |
| `roles` | `{ maintenance_window, automation }`, each `{ role = { arn }, managed_policy_arns, permissions_boundary_arn }`, and `automation` also `statements` | `object({...})` | `{}` | No |
| `task_logs` | `{ create = false, retention_in_days = 3 }` | `object({...})` | `{}` | No |
| `data_syncs` | Key to `{ bucket_name, region, prefix, kms_key_arn, share_with_organization = false }` | `map(object({...}))` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled = true }`, see [Alerts](#alerts-and-logs) | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `document_names` | Key to the name, such as for `patching.hooks` of `security/ssm/patching` | No |
| `document_arns` | Key to the ARN, for `security/ram` and `patching.calendars` of `security/ssm/patching` | No |
| `association_ids` | Key to the ID | No |
| `maintenance_window_ids` | Key to the ID | No |
| `role_arns` | `maintenance_window` and `automation`, as far as in use. For key policies and resource policies | No |
| `node_policy_json` | For `inline_policies` of the role of the nodes in `security/iam/role`. Null when nothing is needed | No |

There is no single `id` or `arn`: the module has several main resources.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name`, or the key of a document | A new document, and new roles. The old ones go |
| Content of a document | A new version, which becomes the default. Associations with `run_now = true` run again. With `version_name` change that too: AWS wants each only once |
| **`type` of a document** | **Nothing happens, and each plan shows it again.** Use a new key for another type |
| `document` or `runbook` of an association | A new association |
| Any other change of an association with `run_now = true` | **It runs at once on all targets** |
| Any change of `data_syncs` | A new sync. The files stay in the bucket |

#### Move from 3.1.0

`security/ssm` made only parameters and documents. Parameters are now in [`parameter-store`](../parameter-store), and documents here.

- `document_type` is `type`, and `document_format` is gone. `description` belongs into the content.
- The name of a document now has `name` in it, so each one is made again.

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| No server appears | No agent, no role, no way to the endpoints `ssm`, `ssmmessages` and `ec2messages` | [Before you start](#before-you-start-the-nodes) |
| `InvalidDocumentContent` | A mistake in the content | Read the message, it names the line |
| No output in the bucket or the log group | The role of the nodes has no `node_policy_json`, or `output.kms_key_arn` is missing for a bucket with your own key | Set both |
| A runbook fails with `AccessDenied` | `roles.automation.statements` has too little | Look at the failed step |
| A window runs, but a task does not start | The one before took until the cutoff | A longer window, or fewer servers at a time |
| `InvalidTarget` | A resource group with more than 5 tags or values | Use `tags` |
| `ResourceDataSyncInvalidConfigurationException` | The bucket policy does not allow `ssm.amazonaws.com` | See `inventory` in the complete example |

#### Quotas

For each account and Region: 2,000 associations and 20 for one node, 500 documents of 64 KB, 5 public documents, 50 maintenance windows with 20 tasks each and 5 at the
same time, 100 runbooks at the same time, 2,400 nodes. See
[the limits](https://docs.aws.amazon.com/general/latest/gr/ssm.html).

#### Sandbox test

`tests/sandbox` creates everything for nodes that do not exist, and then removes all but one association. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It uses `us-east-1`.
- The KMS key stays in "Pending deletion" for 7 days.
- It does not test a real server, or if the messages arrive.

## AWS References

- State Manager or maintenance windows: https://docs.aws.amazon.com/systems-manager/latest/userguide/state-manager-vs-maintenance-windows.html
- When associations run: https://docs.aws.amazon.com/systems-manager/latest/userguide/state-manager-about.html
- Schedules: https://docs.aws.amazon.com/systems-manager/latest/userguide/reference-cron-and-rate-expressions.html
- Role of maintenance windows: https://docs.aws.amazon.com/systems-manager/latest/userguide/configuring-maintenance-window-permissions-console.html
- Role of runbooks: https://docs.aws.amazon.com/systems-manager/latest/userguide/automation-setup-iam.html
- Sharing documents: https://docs.aws.amazon.com/systems-manager/latest/userguide/documents-ssm-sharing.html
- Inventory in S3: https://docs.aws.amazon.com/systems-manager/latest/userguide/inventory-create-resource-data-sync.html
- Events: https://docs.aws.amazon.com/systems-manager/latest/userguide/reference-eventbridge-events.html
