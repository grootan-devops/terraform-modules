# AWS License Manager Module

Counts how many software licenses you use on AWS, such as Windows Server, SQL Server or Oracle that you bought yourself, and
can stop new servers when they are used up. It also passes licenses from AWS Marketplace on to other accounts.

With only the required inputs it creates nothing.

### Architecture & Managed Resources

```mermaid
flowchart LR
  licensesin[licenses] --> lic["aws_licensemanager_license_configuration.this[label]"]
  lic --> assoc["aws_licensemanager_association.this[label/resource]"]
  assoc --> ami[AMI, instance or host]
  grantsin[grants] --> grant["aws_licensemanager_grant.this[label]"]
  grant -->|grant_arns| accept["aws_licensemanager_grant_accepter.this[label] in the other account"]
  lic -->|usage metric| alarms[module.alarms]
  alertsin[alerts] --> alert["aws_cloudwatch_event_rule.alert[label/event]"] --> topic[Your SNS topic]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_licensemanager_license_configuration.this["<label>"]` | One per entry | `licenses` |
| `aws_licensemanager_association.this["<label>/<resource>"]` | One per resource | `licenses[*].resource_arns` |
| `aws_licensemanager_grant.this["<label>"]` | One per entry | `grants` |
| `aws_licensemanager_grant_accepter.this["<label>"]` | One per entry | `accept_grants` |
| `module.alarms`: `aws_cloudwatch_metric_alarm` | One per license with a `count` | `alarms` |
| `aws_cloudwatch_event_rule.alert["<label>/<event>"]` and `aws_cloudwatch_event_target.alert["<label>/<event>"]` | One per event | `alerts` |

Names are `<application>-<environment>-<name>-<label>`, for alarms and alerts `<application>-<environment>-<name>-license-manager-<label>`.

#### Choosing inputs

There are two kinds of licenses. Do not mix them up:

| You have | Use |
| --- | --- |
| Licenses that you bought outside AWS ("bring your own") | `licenses` |
| A license from AWS Marketplace or a seller, for other accounts too | `grants` here, and `accept_grants` in the other account |

For `licenses`:

| You need | Set |
| --- | --- |
| Only to count | `counting_type` |
| To see how much is left, and an alarm | `count` too |
| To stop new servers when all are used | `hard_limit = true` |
| Every server from an image counted by itself | The ARN of the AMI in `resource_arns` |
| The same license in other accounts | `security/ram` with `license_arns`, as in the [complete example](#complete-production-example) |

`counting_type` follows your contract. Each one allows its own `rules`:

| Rule | Value | Core | Instance | Socket | vCPU |
| --- | --- | --- | --- | --- | --- |
| `allowedTenancy` | `EC2-Default`, `EC2-DedicatedInstance`, `EC2-DedicatedHost`, or several with a comma | Yes | Yes | Yes | Yes |
| `includedStoppedInstances` | `True` counts stopped servers too | Yes | Yes | Yes | Yes |
| `licenseAffinityToHost` | Days that a license stays on a host, 1 to 180 | Yes | No | Yes | No |
| `honorVcpuOptimization` | `True` counts only the vCPUs that you turned on | No | No | No | Yes |
| `minimumCores`, `maximumCores` | 1 to 10000 | Yes | No | No | No |
| `minimumSockets`, `maximumSockets` | 1 to 10000 | No | No | Yes | No |
| `minimumVcpus`, `maximumVcpus` | 1 to 10000 | No | Yes | No | Yes |

**AWS does not check your contract.** You are responsible that the rules fit it.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `licenses`: share `license_arns` with `security/ram`. `grants`: `share_with`, and `accept_grants` there |
| Create it in another Region | `licenses`: one call for each Region, because AWS counts in each Region. `grants` and `accept_grants`: only in `us-east-1` |
| Copy it to other Regions | Not supported by AWS |

With an organization, turn on trusted access first: `license-manager.amazonaws.com` in `trusted_services` of
the `organization` module. When License Manager is linked with the organization, member accounts accept grants by themselves.

#### Argument coverage

Every argument of the four resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_licensemanager_license_configuration` | `name`, `tags` | Built from the name, the label and `tags` |
| | `license_counting_type`, `license_count`, `license_count_hard_limit`, `license_rules`, `description` | `counting_type`, `count`, `hard_limit`, `rules`, `description` in `licenses` |
| `aws_licensemanager_association` | `license_configuration_arn`, `resource_arn` | `licenses[*].resource_arns` |
| `aws_licensemanager_grant` | `name` | Built from the name and the label |
| | `license_arn`, `principal`, `allowed_operations` | `license_arn`, `share_with`, `allowed_operations` in `grants` |
| `aws_licensemanager_grant_accepter` | `grant_arn` | `accept_grants` |
| All | `region` | Not an input: the Region of the provider |

#### What this module cannot set

The Terraform provider has no resource or argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it |
| --- | --- |
| Finding software by itself, and removing it when it is uninstalled | Console, "Automated discovery" |
| Expiry date of a license | Console |
| License asset groups, usage reports | Console |
| Link with the organization, and the SNS topic of License Manager | Console, "Settings" |
| Turning an accepted grant on | Console, or `aws license-manager create-grant-version --status ACTIVE` |

Host resource groups are in `management/resource-group`.

#### What Terraform does not show

- Servers that count because they come from an AMI in `resource_arns`. Look at the license in the console.
- Whether a grant is active. Accepted and active are two steps.

### Security & Compliance Guardrails

- **`hard_limit` stops people from starting servers**, also in an emergency. Without it AWS only counts.
- Rules that do not fit the `counting_type` fail at plan.
- `share_with` takes one account, an organization or an OU, never everybody.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | License Manager has no KMS setting. It keeps its data in a bucket that AWS encrypts. |
| Deletion protection | AWS has no such switch. It refuses to delete a license that is in use. |
| Backup | Not applicable: the code is the only copy that is needed. Counts start again. |
| High availability | Managed by AWS in the Region. |
| Logging | The module creates no log group. CloudTrail records the calls. |
| Alarms | Off by default: `alarms = { create = true }`. See [Alarms](#alarms). For events there are `alerts`, also off by default. |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | Creates no role. |
| Public access | `share_with` takes one account, an organization or an OU, never everybody. |
| Secrets | None. |
| Cost | Free. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources was deprecated in the provider, the module used none of their deprecated arguments, and License Manager
was on none of the AWS maintenance, sunset or shutdown lists.

License Manager is free. Alarms have their normal price.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "us-east-1"
}

module "licenses" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/license-manager?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "licenses"

  licenses = {
    windows = { counting_type = "Core", count = 64 }
  }
}
```

### Complete Production Example

Two licenses of your own with rules and an alarm, shared with a second account, and a license from AWS Marketplace that the
second account gets too. All IDs are placeholders.

```hcl
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "workload"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "licenses"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:platform-prod-licenses-alerts" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "licenses-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "licenses" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/license-manager?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "licenses"
  tags        = { Team = "platform" }

  licenses = {
    windows-server = {
      counting_type = "Core"
      count         = 64
      description   = "Windows Server Datacenter, on Dedicated Hosts"

      rules = {
        allowedTenancy        = "EC2-DedicatedHost"
        licenseAffinityToHost = "90"
        minimumCores          = "8"
      }

      resource_arns = { golden-image = "arn:aws:ec2:us-east-1::image/ami-0123456789abcdef0" }
    }

    sql-server = {
      counting_type = "vCPU"
      count         = 64
      hard_limit    = true
      description   = "SQL Server Enterprise"

      rules = {
        honorVcpuOptimization    = "True"
        includedStoppedInstances = "True"
        minimumVcpus             = "4"
      }

      resource_arns = {
        golden-image = "arn:aws:ec2:us-east-1::image/ami-0fedcba9876543210"
        old-server   = "arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0"
      }
    }
  }

  grants = {
    workload = {
      license_arn        = "arn:aws:license-manager::999988887777:license:l-5805db4afcda4f788aa92f1a05601e29"
      share_with         = "444455556666"
      allowed_operations = ["CheckoutLicense", "CheckInLicense", "ExtendConsumptionLicense", "ListPurchasedLicenses"]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["windows-server_usage"]
    thresholds    = { sql-server_usage = 80 }
  }

  alerts = {
    team = {
      sns_topic_arn = module.alerts.arn
      events        = ["expired", "token", "grant"]
      enabled       = true
    }
  }
}

module "licenses_workload" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/license-manager?ref=<version>"
  providers = { aws = aws.workload }

  application = "orders"
  environment = "prod"
  name        = "licenses"

  accept_grants = { marketplace = module.licenses.grant_arns["workload"] }
}

module "share_licenses" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "licenses"

  shares = {
    own-licenses = {
      resource_arns = values(module.licenses.license_arns)
      share_with    = ["444455556666"]
    }
  }
}

output "license_arns" {
  description = "Licenses, for launch templates."
  value       = module.licenses.license_arns
}

output "alarm_arns" {
  description = "ARN of each alarm."
  value       = module.licenses.alarm_arns
}
```

- `security/ram` needs sharing in the organization to be on, see its README.
- The alarm `windows-server_usage` is off here to show `disabled`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `licenses` | Label to `{ counting_type, count = null, hard_limit = false, description = null, rules = {}, resource_arns = {} }`. | `map(object({...}))` | `{}` | No |
| `grants` | Label to `{ license_arn, share_with, allowed_operations }`. Only in `us-east-1`. | `map(object({...}))` | `{}` | No |
| `accept_grants` | Label to the ARN of a grant. Only in the account that receives it. | `map(string)` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events = ["expired", "token", "grant"], enabled = true }`. See [Alerts](#alerts). | `map(object({...}))` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |

`allowed_operations`: `CheckInLicense`, `CheckoutBorrowLicense`, `CheckoutLicense`, `CreateGrant`, `CreateToken`,
`ExtendConsumptionLicense`, `ListPurchasedLicenses` and `ListReceivedLicenses`. You can give only what the license allows you.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `license_arns` | Label to ARN. Used by `security/ram` and by launch templates. | No |
| `grant_arns` | Label to ARN. Used by `accept_grants` in the other account. | No |
| `alarm_arns` | Alarm key to ARN. Empty when alarms are off. | No |
| `alert_rule_arns` | Label and event to the ARN of the rule. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `counting_type`, `rules` | **Replaces the license.** AWS refuses it while a resource uses it: remove `resource_arns` first |
| `count`, `hard_limit`, `description`, the name | In place |
| `license_arn` or `share_with` of a grant | Replaces the grant. The other account must accept again |
| A label | Replaces that entry |

### Alarms

| You want | Set in `alarms` |
| --- | --- |
| All alarms | `create = true` |
| No alarms | Nothing, or `create = false` |
| All but one | `disabled = ["sql-server_usage"]` |
| Another limit | `thresholds = { sql-server_usage = 80 }` |
| A message | `sns_topic_arn`. The topic **and its KMS key** must allow `cloudwatch.amazonaws.com`, as in the [complete example](#complete-production-example) |

| Key | Goes off when | Default threshold |
| --- | --- | --- |
| `<license>_usage` | This share of `count` is used, in percent | 90 |

- Only licenses with a `count` have an alarm.
- AWS sends this metric once an hour, so an alarm can come an hour late.

### Alerts

An alarm watches a number. An alert tells you that something happened. Each entry of `alerts` sends the events that you choose to an SNS
topic; without an entry there are none.

| Event | You get a message when |
| --- | --- |
| `expired` | A license ran out |
| `token` | A token for servers outside AWS expires within 15 days |
| `grant` | A license that somebody shared with this account waits for acceptance |

- `enabled = false` pauses an alert.
- The topic must be in the same Region, and not FIFO. Its policy **and its KMS key** must allow `events.amazonaws.com`, as in the
  [complete example](#complete-production-example). In the key use only `aws:sns:topicArn` as the condition.
- AWS sends these events as well as it can, but does not promise each one.
- **Only for licenses from a seller**, not for your own `licenses`, and only in the home Region of the license.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| Instances do not start, with an error about license configuration | `hard_limit` is on and all licenses are used | Raise `count`, or stop an instance |
| A license cannot be deleted | A resource still uses it | Remove its `resource_arns`, and stop instances from the AMI |
| A grant is refused | The license does not allow the operation, or the provider is not in `us-east-1` | Ask the seller, or change the provider |
| The other account cannot use the grant | It is accepted but not active | Turn it on, see [What this module cannot set](#what-this-module-cannot-set) |
| The first call fails with a missing service-linked role | License Manager was never opened in this account | Open its console once, or create the role with `aws iam create-service-linked-role --aws-service-name license-manager.amazonaws.com` |

### Sandbox test

`tests/sandbox` creates a license of each counting type with rules, and three alarms. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It costs a few cents for the alarms, leaves nothing behind and works in any Region.
- It does not test `resource_arns`, which need an image or server, or grants, which need a license from a seller.

## AWS References

- Rules and parameters: https://docs.aws.amazon.com/license-manager/latest/userguide/config-overview.html
- Sharing: https://docs.aws.amazon.com/license-manager/latest/userguide/share-license-configuration.html
- Grants: https://docs.aws.amazon.com/license-manager/latest/userguide/distribute-entitlement.html
- Metrics: https://docs.aws.amazon.com/license-manager/latest/userguide/monitoring-cloudwatch.html
