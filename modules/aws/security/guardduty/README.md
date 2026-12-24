# AWS GuardDuty Module

Finds threats, such as a stolen key in use or a server that mines coins. It reads events of the account, the traffic of the VPCs and DNS, without anything to install.

With only the required inputs GuardDuty is on, and **all paid extras are off**, also those that AWS turns on by itself in a new account.

### Architecture & Managed Resources

```mermaid
flowchart LR
  account[Events, VPC traffic, DNS] --> detector["aws_guardduty_detector.this"]
  features[features] --> detector
  detector -->|findings_export| bucket[storage/s3/standard]
  detector --> filter["aws_guardduty_filter.this[name]"]
  detector --> rule["aws_cloudwatch_event_rule.alert[label]"] --> topic[integration/sns]
  uploads[Your bucket] --> plan["aws_guardduty_malware_protection_plan.this[label]"] --> rule
  role["module.scan_role[label]"] --> plan
  detector --> org["aws_guardduty_organization_configuration.this"] --> members[Other accounts]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_guardduty_detector.this` | On | `create_detector`, `enabled`, `update_minutes` |
| `aws_guardduty_detector_feature.this["<feature>"]` | One per extra, on or off | `features` |
| `aws_guardduty_publishing_destination.this` | Off | `findings_export` |
| `aws_guardduty_filter.this["<name>"]` | One per entry | `filters` |
| `aws_guardduty_ipset.this["<name>"]`, `aws_guardduty_threatintelset.this["<name>"]` | One per entry | `trusted_ip_lists`, `threat_lists` |
| `aws_guardduty_malware_protection_plan.this["<label>"]`, `module.scan_role["<label>"]` | One per entry | `malware_scans` |
| `aws_guardduty_organization_admin_account.this` | Off | `delegated_admin_account_id` |
| `aws_guardduty_organization_configuration.this`, `aws_guardduty_organization_configuration_feature.this` | Off | `organization` |
| `aws_guardduty_member.this["<label>"]`, `aws_guardduty_member_detector_feature.this` | One per entry | `members` |
| `aws_guardduty_invite_accepter.this` | Off | `accept_invitation_from` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | One per entry | `alerts` |
| `terraform_data.region` | On. Nothing in AWS: it keeps the names of the roles | - |

**Call it once for each account and Region.** AWS allows one detector there. AWS recommends all Regions, also those that you do not use.

#### Plans

| Extra in `features` | What it finds |
| --- | --- |
| `s3_events` | Strange access to files |
| `eks_audit_logs` | Attacks on Kubernetes |
| `ec2_malware` | Malware on the disks of a server that has a finding |
| `rds_logins`, `rds_data_risk` | Strange logins to databases |
| `lambda_network` | Functions that talk to bad addresses |
| `runtime_monitoring` | What happens inside servers and containers. `runtime_agents` lets AWS install the agent |
| `ai_protection`, `ai_analyst` | Threats to AI apps, and help with a finding. Not in every Region: with `null` the module does not touch them |

Each one has 30 free days, then you pay by use: [prices](https://aws.amazon.com/guardduty/pricing/). To go back set it to `false`: it stops at once. **Taking the module out does not turn an extra off in accounts of the organization.**

#### An organization

1. In the management account: `delegated_admin_account_id = "<security account>"`, in each Region.
2. In the security account: `organization = { auto_enable = "ALL" }`. All accounts are on, also new ones.
3. The other accounts need no call.

`organization` and `members` belong into the security account. `members` is for accounts outside of the organization (`invite = true`), or for one account with other `features`.

#### Lists of addresses

AWS calls the plain IP lists of `trusted_ip_lists` and `threat_lists` old, and recommends entity lists, which also know domain names. The provider cannot make those yet. GuardDuty still supports the IP lists.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `organization`, or one call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `members` here and `accept_invitation_from` there |
| Create it in another Region | One call for each Region |
| Copy it to other Regions | Not supported by AWS. Collect the findings with `security/security-hub` |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Entity lists with domain names | Console or CLI | Better than the IP lists |
| Malware scan of backups | `malware_scan` of `storage/backup` | |

### Security & Compliance Guardrails

- The role of a scan reaches only its bucket, and the key only through S3.
- An archived finding sends no message. Make `filters` with `archive = true` as narrow as possible.

#### Key policy

The key of `findings_export` needs `guardduty.amazonaws.com` with `kms:GenerateDataKey`. The key of a scanned bucket must allow the role in `scan_role_arns`.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AWS. **A destroy deletes all findings.** Use `enabled = false` for a break. |
| Backup | GuardDuty keeps findings for 90 days. `findings_export` keeps them longer. |
| Encryption | AWS encrypts the findings with its own key. The export always uses yours. |
| Encryption in transit | GuardDuty uses only TLS. |
| Logging | Calls are in CloudTrail. |
| Alarms | No metric for findings. Use `alerts`. |
| IAM | One role for each scan, or yours. |
| Public access | None. |
| High availability | Regional, run by AWS. |
| Secrets | None. |
| Cost | By the number of events. Paid extras are off. |

#### Alerts

| Event | You get a message when |
| --- | --- |
| `critical`, `high` (default) | A finding has this severity: 9 and more, 7 to 8.9 |
| `medium`, `low` | 4 to 6.9, below 4 |
| `infected_file` (default) | `malware_scans` finds malware in a new file |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: no resource is deprecated in provider 6.75.0. The old `datasources` block is not used. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "guardduty" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/guardduty?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "main"
}
```

### Complete Production Example

The security account of an organization, with extras, an export, a filter, a list, a scan of uploads and alerts.

These cannot be combined: `create_detector` and `existing_detector_id`; `runtime_agents` without `runtime_monitoring`.

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "threats"
  service_principals = {
    guardduty = {
      service         = "guardduty.amazonaws.com"
      actions         = ["kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-threats" }
    }
  }
}

module "findings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "findings"
  kms_key_arn = module.kms.arn

  policy_statements = module.guardduty.bucket_policy_statements
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "threats"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "guardduty" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/guardduty?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  features = {
    s3_events          = true
    ec2_malware        = true
    rds_logins         = true
    runtime_monitoring = true
    runtime_agents     = ["ec2", "ecs"]
  }

  findings_export = { bucket_name = module.findings.ready.name, kms_key_arn = module.kms.arn }

  filters = {
    office-scanner = {
      description = "Our own scanner looks for open ports every night"
      archive     = true
      criteria = {
        type                                                                 = { equals = ["Recon:EC2/Portscan"] }
        "service.action.networkConnectionAction.remoteIpDetails.ipAddressV4" = { equals = ["203.0.113.10"] }
      }
    }
  }

  threat_lists = {
    partner = { location = "s3://shop-prod-lists/bad-addresses.txt" }
  }

  malware_scans = {
    uploads = { bucket_name = "shop-prod-uploads", prefixes = ["incoming/"], kms_key_arn = module.kms.arn }
  }

  organization = {
    auto_enable = "ALL"
    features    = { s3_events = true }
  }

  alerts = { security = { sns_topic_arn = module.alerts.arn } }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `create_detector` | Turn GuardDuty on. | `bool` | `true` | No |
| `existing_detector_id` | Detector that exists already. | `string` | `null` | No |
| `enabled` | `false` pauses it and keeps the findings. | `bool` | `true` | No |
| `update_minutes` | 15, 60 or 360: how often a repeated finding is sent. | `number` | `15` | No |
| `features` | See [Plans](#plans). **Paid.** | `object({...})` | `{}` | No |
| `findings_export` | `{ bucket_name, kms_key_arn, prefix }`. | `object({...})` | `null` | No |
| `filters` | Name to `{ description, archive = false, position, criteria }`. | `map(object({...}))` | `{}` | No |
| `trusted_ip_lists` | Name to `{ location, format = "TXT", enabled = true }`. At most 1. | `map(object({...}))` | `{}` | No |
| `threat_lists` | The same, at most 6. | `map(object({...}))` | `{}` | No |
| `malware_scans` | Label to `{ bucket_name, prefixes = [], tag_files = true, kms_key_arn, role }`. **Paid.** | `map(object({...}))` | `{}` | No |
| `delegated_admin_account_id` | Account that manages the organization. | `string` | `null` | No |
| `organization` | `{ auto_enable = "ALL", features = {} }`. | `object({...})` | `null` | No |
| `members` | Label to `{ account_id, email, invite = false, message, features }`. | `map(object({...}))` | `{}` | No |
| `accept_invitation_from` | Account that may manage GuardDuty here. | `string` | `null` | No |
| `permissions_boundary_arn` | Limits the roles of the module. | `string` | `null` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the detector. | No |
| `arn` | ARN of the detector. Null without `create_detector`. | No |
| `bucket_policy_statements` | For `policy_statements` of `storage/s3/standard`. | No |
| `malware_scan_arns` | Label of each scan to its ARN. | No |
| `scan_role_arns` | Label of each scan to its role. | No |
| `alert_rule_arns` | Label of each alert to the ARN of its rule. | No |
