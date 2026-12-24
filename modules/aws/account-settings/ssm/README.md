# AWS Systems Manager Account Settings Module

Settings of Systems Manager that exist once per AWS account and Region. **Call it once per account and Region.**

With only the required inputs it does one thing: nobody can share an SSM document with all AWS accounts any more. Every other setting is
left alone until you set it.

**The first apply overwrites what the account has now. Destroy does not bring the old values back**, see
[Destroy and removing a setting](#destroy-and-removing-a-setting).

### Architecture & Managed Resources

```mermaid
flowchart LR
  inputs["public_document_sharing, parameter_store_*, automation_adaptive_concurrency"] --> settings["aws_ssm_service_setting.this[id]"]
  host[default_host_management] --> role["security/iam/role"] --> hostset["aws_ssm_service_setting.default_host_management[0]"]
  sessions[session_manager] --> document["aws_ssm_document.session_manager[0]"]
  kms[security/kms] -->|kms_key_arn| document
  document -->|session_access| people[security/iam/role of people]
  slogs[session_logs] --> sgroup[observability/cloudwatch/log-group] --> document
  alogs[automation_logs] --> agroup[observability/cloudwatch/log-group] --> asettings["aws_ssm_service_setting.automation_log_group[0], automation_log_destination[0]"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_ssm_service_setting.this["/ssm/documents/console/public-sharing-permission"]` | By default | `public_document_sharing` |
| `aws_ssm_service_setting.this["/ssm/parameter-store/default-parameter-tier"]` | When asked | `parameter_store_default_tier` |
| `aws_ssm_service_setting.this["/ssm/parameter-store/high-throughput-enabled"]` | When asked | `parameter_store_higher_throughput` |
| `aws_ssm_service_setting.this["/ssm/automation/enable-adaptive-concurrency"]` | When asked | `automation_adaptive_concurrency` |
| `aws_ssm_service_setting.default_host_management[0]`, `module.host_role[0]` | When asked | `default_host_management` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `aws_ssm_default_patch_baseline.this["<system>"]` | One per entry | `default_patch_baselines` |
| `aws_ssm_document.session_manager[0]` (`SSM-SessionManagerRunShell`) | When asked | `session_manager`, `session_logs` |
| `module.session_log_group[0]` | When asked | `session_logs` |
| `module.automation_log_group[0]` and its two settings | When asked | `automation_logs` |

The log group is set before the destination, and the role exists before its setting (`depends_on`).

#### Choosing inputs

`null` means: this module does not manage it.

| Input | Default | Why this default | What can happen |
| --- | --- | --- | --- |
| `public_document_sharing` | `"block"` | Nothing public by default. Documents that are public now stay public | A job that publishes documents fails |
| `default_host_management` | `null` | It gives AWS a way into every EC2 instance | See [below](#manage-every-ec2-instance) |
| `parameter_store_default_tier` | `null` | A new account has Standard, which is free | Other tiers can cost money |
| `session_access` | `{}` | Policies for people, see [below](#who-may-start-a-session) | |
| `parameter_store_higher_throughput` | `null` | `true` allows 10,000 `GetParameter`, 1,000 `GetParameters` and 500 `GetParametersByPath` a second in place of 40 for all three, and costs money for every read. **`false` could stop apps that need it now** | |
| `automation_adaptive_concurrency` | `null` | Only for accounts with more than 100 runbooks at the same time | |
| `session_manager` | `null` | It replaces the settings that somebody made in the console | See [below](#settings-of-session-manager) |
| `session_logs`, `automation_logs` | `{}` | Logs are off by default | |

#### Manage every EC2 instance

`default_host_management = {}` turns on the Default Host Management Configuration. Every EC2 instance of this account and Region is then a managed
node: patches, inventory and sessions work, without a role for each instance.

- The instance must use IMDSv2, and have SSM Agent 3.2.582.0 or later.
- An instance whose own role allows `ssm:UpdateInstanceInformation`, such as with `AmazonSSMManagedInstanceCore`, uses its own role.
- It takes up to 30 minutes.
- The role has the policy `AmazonSSMManagedEC2InstanceDefaultPolicy` of AWS, and what the sessions need: your key, the log group and the bucket.
- **Everybody who may call `ssm:StartSession` without a limit can reach all instances.** Check these policies first.
- For all accounts of an organization AWS has a type of Quick Setup. Or call this module in each account.

#### Settings of Session Manager

They count for every session of the Region: the console and `aws ssm start-session` use this one document. So a person needs only:

```bash
aws ssm start-session --target i-0123456789abcdef0
```

- AWS has one fixed name for them: `SSM-SessionManagerRunShell`. **If somebody opened the settings in the console before, it exists already.** Import it first:

  ```bash
  terraform import 'module.ssm_settings.aws_ssm_document.session_manager[0]' SSM-SessionManagerRunShell
  ```

- With `customer_key` every node needs `kms:Decrypt` on your key, and every person `kms:GenerateDataKey`. **Without them no session starts.** Give
  `node_policy_json` to the roles of your nodes first. The role of `default_host_management` has it.
- `output.kms_key_arn` is the key of the bucket: without it the nodes cannot write to a bucket with your own key. Leave it out for a bucket with
  `aws_key`.
- With `run_as_user` the user must exist on every Linux and macOS node. A tag `SSMSessionRunAs` on the role of a person wins.
- `session_logs` has everything that is on the screen.

#### Who may start a session

`session_access` makes one IAM policy for each label, in `session_user_policies_json`. Give it to the role of the people:

```hcl
session_access = {
  orders = { Application = "shop" }
}
```

| The policy lets them | How |
| --- | --- |
| Start sessions on nodes with **all** these tags | `ssm:resourceTag/<tag>` |
| Only with the settings of this module | The right on `SSM-SessionManagerRunShell`, and `ssm:SessionDocumentAccessCheck` |
| Resume and end only their own sessions | The ID of the person in the tag of the session |

- Port forwarding and SSH use other documents of AWS, so this policy does not allow them. Such sessions have no log.
- Another policy with `ssm:StartSession` on `*` still opens every node: Allow does not take rights away.

#### Logs of runbooks

`automation_logs = { create = true }` keeps the output of the scripts in runbooks (`aws:executeScript`) of the whole Region. The role of each runbook needs
`automation_log_policy_json`. For the runbooks of AWS, the role or user that starts them needs it. It has `logs:CreateLogGroup` only for this log group,
because AWS asks for it.

#### Default patch baseline

`default_patch_baselines = { AMAZON_LINUX_2023 = module.patching.patch_baseline_ids["linux"] }` makes your rules count for **every** node of this account and Region with that system,
also those of other teams. Make the baseline with [`security/ssm/patching`](../../security/ssm/patching/README.md). It does not change a patch policy of Quick Setup.

#### Destroy and removing a setting

| Setting | After a destroy, or after you remove the input |
| --- | --- |
| All service settings | The default of AWS: parameters are Standard with normal throughput, no Default Host Management. **Public documents may be possible again** |
| `SSM-SessionManagerRunShell` | Deleted. Sessions run without your key and without a log |
| `default_patch_baselines` | The baseline of AWS is the default again |
| Log groups | Deleted with their logs |

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Not possible: a setting counts only for its account |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`, with a key of that Region |
| Copy it to other Regions | Not supported by AWS. Call the module in each Region that you use |

#### Argument coverage

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_ssm_service_setting` | `setting_id`, `setting_value` | One input for each setting |
| `aws_ssm_default_patch_baseline` | `operating_system`, `baseline_id` | `default_patch_baselines` |
| `aws_ssm_document` | `content` | `session_manager`, `session_logs`, `encryption`, `kms_key_arn` |
| | `name`, `document_type`, `document_format` | Fixed by AWS |
| | `tags` | `tags` plus the governance tags |
| | `attachments_source`, `permissions`, `target_type`, `version_name` | Not used: they do not fit this document |
| | `shellProfile` in the content | Always empty: commands at the start belong into the profile of the user on the server |
| All | `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| `/ssm/managed-instance/activation-tier` | Retired: AWS removed the paid tier for servers outside of AWS on 30 June 2026 |
| `/ssm/appmanager/appmanager-enabled` | Application Manager is closed to new customers since 30 July 2026 |
| `/ssm/opsinsights/opscenter` | Insights of OpsCenter. No module here uses OpsCenter |
| Just-in-time access to nodes | A feature with its own price, set up in the console |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Settings of remote desktop recording (`AWS::SSMGuiConnect::Preferences`) | Console, Fleet Manager | Only with just-in-time access |

#### What Terraform does not show

- Which documents are public now: `aws ssm list-documents --filters Key=Owner,Values=Self`, and then `describe-document-permission`.

### Security & Compliance Guardrails

- **Public documents are blocked by default.**
- **The key is checked before anything is created:** enabled, yours, symmetric, and in the same account and Region.
- Who can change these settings can open every server. Limit `ssm:UpdateServiceSetting` to the role that runs Terraform.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AWS |
| Backup and recovery | Not needed: the settings are in the code |
| KMS encryption | Sessions and log groups: your key by default, `aws_key` as a choice |
| Encryption in transit | Always TLS, for sessions also your key |
| Logs | `session_logs` and `automation_logs`, off by default, 3 days, with your key |
| Alarms and alerts | Not supported: AWS has no metric for these settings. CloudTrail records each change |
| IAM | One role for `default_host_management`, with the policy of AWS for it. You can add policies and a boundary, or bring your own. The policies for nodes, people and runbooks are outputs |
| Public access | Blocked by default. `public_document_sharing = "allow"` permits it |
| High availability | Managed by AWS in the Region |
| Secrets | None |
| Cost | Free by default. Higher throughput, other tiers, logs and S3 cost money |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 none of the arguments
in use was deprecated in the provider.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "us-east-1"
}

module "ssm_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ssm?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "account"
}
```

### Complete Production Example

1. `ssm_settings` uses every input.
2. `runbook_role` is a role for runbooks that may write to the log group, `orders_role` one for people of the team orders.
3. `ssm_settings_frankfurt` blocks public documents in a second Region.

The policy `servers` must exist. All IDs are placeholders. `kms_key_arn` cannot be combined with `encryption = "aws_key"`, nor
`default_host_management.role` with its other fields.

```hcl
provider "aws" {
  region = local.region
}

provider "aws" {
  alias  = "frankfurt"
  region = "eu-central-1"
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sessions"

  key_policy_statements = {
    cloudwatch-logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/ssm/platform-prod-account/*"] }]
    }
  }
}

module "session_files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sessions"
  kms_key_arn = module.kms.arn
  retention   = { delete_after_days = 90 }
}

module "ssm_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ssm?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "account"
  tags        = { Team = "platform" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  public_document_sharing           = "block"
  parameter_store_default_tier      = "Intelligent-Tiering"
  parameter_store_higher_throughput = false
  automation_adaptive_concurrency   = true

  default_patch_baselines = { AMAZON_LINUX_2023 = "pb-0123456789abcdef0" }

  default_host_management = {
    managed_policy_arns      = ["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"]
    permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/servers"
  }

  session_manager = {
    idle_minutes = 15
    max_minutes  = 120
    run_as_user  = "ops"
    output       = { bucket_name = module.session_files.id, prefix = "sessions/", kms_key_arn = module.kms.arn }
  }

  session_access = {
    orders   = { Application = "shop" }
    database = { Application = "shop", Role = "database" }
  }

  session_logs    = { create = true, retention_in_days = 3 }
  automation_logs = { create = true, retention_in_days = 3 }
}

module "runbook_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "platform"
  environment      = "prod"
  name             = "runbooks"
  trusted_services = ["ssm.amazonaws.com"]
  trust_conditions = { "ssm.amazonaws.com" = { source_accounts = [local.account_id] } }
  inline_policies  = { logs = { json = module.ssm_settings.automation_log_policy_json } }
}

module "orders_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application        = "platform"
  environment        = "prod"
  name               = "orders-sessions"
  trusted_principals = { account = { account_ids = [local.account_id], require_mfa = true } }
  inline_policies    = { sessions = { json = module.ssm_settings.session_user_policies_json["orders"] } }
}

module "ssm_settings_frankfurt" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ssm?ref=<version>"
  providers = { aws = aws.frankfurt }

  application = "platform"
  environment = "prod"
  name        = "account"
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the names of the role and log groups. Lowercase letters, digits and `-` | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default | `string` | `**Required**` | Yes |
| `name` | Last part of the names. All three together have at most 60 characters | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win | `map(string)` | `{}` | No |
| `encryption` | Key of sessions and logs: `customer_key` or `aws_key` | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric key in the same account and Region. Needed with `customer_key` for `session_manager` and `automation_logs`, not allowed with `aws_key` | `string` | `null` | No |
| `public_document_sharing` | `block`, `allow` or null | `string` | `"block"` | No |
| `default_host_management` | `{ role = { arn }, managed_policy_arns, permissions_boundary_arn }`. `{}` makes the role | `object({...})` | `null` | No |
| `parameter_store_default_tier` | `Standard`, `Advanced`, `Intelligent-Tiering` or null | `string` | `null` | No |
| `parameter_store_higher_throughput` | `true` (paid), `false` or null | `bool` | `null` | No |
| `automation_adaptive_concurrency` | `true`, `false` or null | `bool` | `null` | No |
| `session_manager` | `{ idle_minutes = 20, max_minutes = 60, run_as_user, output = { bucket_name, prefix, kms_key_arn } }`. `{}` uses the defaults | `object({...})` | `null` | No |
| `session_access` | Label to the tags that a node must have, such as `{ orders = { Application = "shop" } }`. Needs `session_manager` | `map(map(string))` | `{}` | No |
| `session_logs` | `{ create = false, retention_in_days = 3 }`. Needs `session_manager` | `object({...})` | `{}` | No |
| `automation_logs` | `{ create = false, retention_in_days = 3 }` | `object({...})` | `{}` | No |
| `default_patch_baselines` | Operating system to the ID of the patch baseline that counts for every node | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `default_host_management_role_arn` | For key policies and bucket policies. Null without `default_host_management` | No |
| `node_policy_json` | For `inline_policies` of the role of your nodes in `security/iam/role`. Null when nothing is needed | No |
| `session_user_policies_json` | Label of `session_access` to the policy. For `inline_policies` of the role of people in `security/iam/role`, or a permission set | No |
| `automation_log_policy_json` | For `inline_policies` of the role of a runbook in `security/iam/role`. Null without `automation_logs` | No |

There is no `id` or `arn`: a setting belongs to the account and has no name of its own.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name` | A new role and new log groups. The old logs are deleted |
| Any setting | In place, at once |
| `session_manager` | The next session uses it. Running ones go on |

#### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `DocumentAlreadyExists` | The settings were made in the console before | [Import it](#settings-of-session-manager) |
| No session starts any more | The node or the person has no right on your key | `node_policy_json` on the role of the nodes, `session_user_policies_json` for people |
| No file in the bucket | `output.kms_key_arn` is missing for a bucket with your own key | Set it |
| An instance does not appear | IMDSv1, an old agent, or an own role with `ssm:UpdateInstanceInformation` | [See above](#manage-every-ec2-instance) |
| A plan shows a setting again and again | AWS writes the value in another way, such as `true` for `True` | Tell us: this is not confirmed without a run in AWS |

#### Quotas

None for these settings. The document counts for the 500 documents of the account and Region. See
[the limits](https://docs.aws.amazon.com/general/latest/gr/ssm.html).

#### Sandbox test

`tests/sandbox` sets every value once, makes a second plan, and puts the defaults of AWS back. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **It changes the settings of the whole account in `us-east-2`.** Use a Region that nobody works in, where `SSM-SessionManagerRunShell` does not exist.
- After it the settings are the defaults of AWS, not what you had before.
- It uses the key of AWS, and starts no session.

## Known caveats

- Not confirmed: that `ssm:SessionDocumentAccessCheck` still has an effect. IAM lists it, but the guide no longer explains it. It does no harm (`BoolIfExists`).

## AWS References

- All settings: https://docs.aws.amazon.com/systems-manager/latest/APIReference/API_UpdateServiceSetting.html
- Block public documents: https://docs.aws.amazon.com/systems-manager/latest/userguide/documents-ssm-sharing.html
- Default Host Management: https://docs.aws.amazon.com/systems-manager/latest/userguide/fleet-manager-default-host-management-configuration.html
- Policies for people: https://docs.aws.amazon.com/systems-manager/latest/userguide/getting-started-restrict-access-quickstart.html
- Session settings: https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-schema.html
- Throughput of Parameter Store: https://docs.aws.amazon.com/systems-manager/latest/userguide/parameter-store-throughput.html
- Logs of runbooks: https://docs.aws.amazon.com/systems-manager/latest/userguide/automation-action-logging.html
- Adaptive concurrency: https://docs.aws.amazon.com/systems-manager/latest/userguide/adaptive-concurrency.html
