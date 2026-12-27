# AWS GuardDuty Module

Finds threats, such as a stolen key in use or a server that mines coins. It reads events of the account, the traffic of the VPCs and DNS, without anything to install.

With only the required inputs GuardDuty is on, and **all paid extras are off**, also those that AWS turns on by itself in a new account.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `account` |
| Create it | Once for each account and Region, best for the whole organization from one account |
| Price while idle | None. You pay for the events and logs that it reads |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `findings_export.bucket_name` | `storage/s3/standard` `ready` | Keeps findings for longer than 90 days |
| `findings_export.kms_key_arn` | `security/kms` `arn` | Encrypts them |
| `malware_scans[*].bucket_name` | `storage/s3/standard` `name` | Scans new files of users. **With `notifications` or `alerts` on the bucket set `notifications = { eventbridge = true }` there**, or its next apply stops the scan |
| `malware_scans[*].kms_key_arn` | `security/kms` `arn` | Reads and tags the encrypted files |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a finding |

## Used by

No other module takes an output of this one yet.

## Values by environment

It watches every environment of the account. In a shared account no single environment can be left out, only features, such as `lambda_network`. With own accounts turn on the same features in all of them, except what costs too much for a small account.

## Architecture & Managed Resources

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

### Plans

| Extra in `features` | What it finds |
| --- | --- |
| `s3_events` | Strange access to files |
| `eks_audit_logs` | Attacks on Kubernetes |
| `ec2_malware` | Malware on the disks of a server that has a finding |
| `rds_logins`, `rds_data_risk` | Strange logins to databases. To stop `rds_data_risk` set it to `false`: when it only goes, AWS keeps it on, and you pay |
| `lambda_network` | Functions that talk to bad addresses |
| `runtime_monitoring` | What happens inside servers and containers. `runtime_agents` lets AWS install the agent |
| `ai_protection`, `ai_analyst` | Threats to AI apps, and help with a finding. Not in every Region: with `null` the module does not touch them |

Each one has 30 free days, then you pay by use: [prices](https://aws.amazon.com/guardduty/pricing/). To go back set it to `false`: it stops at once. **Taking the module out does not turn an extra off in accounts of the organization.**

### An organization

1. In the management account: `delegated_admin_account_id = "<security account>"`, in each Region.
2. In the security account: `organization = { auto_enable = "ALL" }`. All accounts are on, also new ones.
3. The other accounts need no call.

`organization` and `members` belong into the security account. `members` is for accounts outside of the organization (`invite = true`), or for one account with other `features`.

### Lists of addresses

AWS calls the plain IP lists of `trusted_ip_lists` and `threat_lists` old, and recommends entity lists, which also know domain names. The provider cannot make those yet. GuardDuty still supports the IP lists.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `organization`, or one call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `members` here and `accept_invitation_from` there |
| Create it in another Region | One call for each Region |
| Copy it to other Regions | Not supported by AWS. Collect the findings with `security/security-hub` |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Entity lists with domain names | Console or CLI | Better than the IP lists |
| Malware scan of backups | `malware_scan` of `storage/backup` | |

Not covered: `destination_type` of `findings_export`. AWS can export only to S3.

## Security & Compliance Guardrails

- The role of a scan reaches only its bucket, and the key only through S3.
- An archived finding sends no message. Make `filters` with `archive = true` as narrow as possible.

### Key policy

The key of `findings_export` needs `guardduty.amazonaws.com` with `kms:GenerateDataKey`. The key of a scanned bucket must allow the role in `scan_role_arns`.

### Baseline features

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

### Alerts

| Event | You get a message when |
| --- | --- |
| `critical`, `high` (default) | A finding has this severity: 9 and more, 7 to 8.9 |
| `medium`, `low` | 4 to 6.9, below 4 |
| `infected_file` (default) | `malware_scans` finds malware in a new file |
| `scan_stopped` (default) | AWS cannot scan a bucket any more, for example after somebody turned off EventBridge there |

### Sandbox test

`tests/sandbox` turns on GuardDuty with one paid extra and a filter, then turns the extra off. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **Use an account and Region where GuardDuty is off.** AWS allows one detector, so the test fails where it is on. At the end it deletes its detector with all findings.
- It starts the 30 free days of the account.
- It does not test scans of files, lists, the export, alerts, members and an organization.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: no resource is deprecated in provider 6.75.0. The old `datasources` block is not used. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

- `delegation`: the management account names the security account.
- `guardduty`: the security account of the organization, with extras, an export, a filter, lists, a scan of uploads, a partner account and alerts.
- `partner`: the account outside of the organization that accepts the invitation.
- `app_scan`: an app in an account where GuardDuty is on already.

These cannot be combined: `create_detector` and `existing_detector_id`; `runtime_agents` without `runtime_monitoring`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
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
