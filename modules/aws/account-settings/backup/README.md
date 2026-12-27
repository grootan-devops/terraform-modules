# AWS Backup Account Settings Module

Turns on the services that AWS Backup may back up in a Region, and the settings of the organization. **Call it once for each account and Region.** A second call in the same Region would overwrite the
first. Vaults and plans are in [`storage/backup`](../../storage/backup/README.md).

With only the required inputs every service of the list [below](#services) is on. That makes no backup and costs nothing. **Without it, a plan skips a service that is off, with no error.**

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `account` |
| Create it | Once for each account and Region, before the first plan of `storage/backup` |
| Price while idle | None |

## Connects to

Nothing: it takes no output of another module.

## Used by

No other module takes an output of this one yet.

## Values by environment

It knows no dev or prod. What is backed up decides the plan of each environment.

## Architecture & Managed Resources

```mermaid
flowchart LR
  services[services] --> region["aws_backup_region_settings.this"]
  full[full_management] --> region
  organization[organization] --> global["aws_backup_global_settings.this"]
  region --> plans[storage/backup]
  global -->|copies to other accounts| plans
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_backup_region_settings.this` | Always | `services`, `full_management` |
| `aws_backup_global_settings.this` | Off | `organization` |

### Services

On by default: `Aurora`, `CloudFormation`, `DocumentDB`, `DSQL`, `DynamoDB`, `EBS`, `EC2`, `EFS`, `EKS`, `FSx`, `Neptune`, `RDS`, `Redshift`, `Redshift Serverless`, `S3`, `SAP HANA on Amazon EC2`,
`Storage Gateway`, `VirtualMachine`. `services = { S3 = false }` changes only S3. The settings take no names and no tags: `application`, `environment` and `name` are only in error messages.

The list must fit the Region. `aws backup describe-region-settings` shows its names, and [AWS has a table](https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html#supported-services-by-region).

| You see | Do |
| --- | --- |
| The apply stops with `Element present in resource type opt in preference has invalid values` | The Region lacks a service. Leave it out with `null`, such as `services = { DSQL = null }` in Cape Town, or `{ DSQL = null, Neptune = null }` in Milan |
| Every plan wants to remove a name | AWS has a service here that the list lacks, and it stays as it was. Add it. In N. Virginia, Ohio, Oregon, Mumbai, Sydney, Tokyo, Frankfurt and Ireland this is `services = { Timestream = true }` |

`full_management` gives backups of `DynamoDB` and `EFS` their own key, cold storage and copies to other accounts, for the [same price](https://aws.amazon.com/backup/pricing/). A change counts for new backups.
The other services with full management, such as DSQL and S3, always have it.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `organization` in the management account counts for all accounts |
| Create it in another Region | One call for each Region that has backups. `organization` only in one of them |
| Copy it to other Regions | The settings are not copied. Copies of backups are `copy_to` of `storage/backup` |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Incremental backups of DynamoDB | `aws backup update-region-settings` | On for big tables that change little |
| Backup policies of the organization | `organization` | |

## Security & Compliance Guardrails

- Settings of the organization change nothing until you set `organization`.
- `terraform destroy` removes the settings only from the state. In AWS they stay as they are.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not applicable: these are settings. |
| Backup | Turns the services on. The backups are in `storage/backup`. |
| Encryption | A setting of each vault. `full_management` lets DynamoDB and EFS use its key. |
| Encryption in transit | AWS Backup uses only TLS. |
| Logging | Not offered by AWS Backup. Changes are in CloudTrail. |
| Alarms | No metric for settings. |
| IAM | The module makes no role. |
| Public access | None. |
| High availability | Regional settings, run by AWS. |
| Secrets | None. |
| Cost | Free. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-24: no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet. It needs a Region with every service and `Timestream`, such as `eu-west-1`.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

The management account of an organization, with two Regions.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `services` | Name of the service to `true`, `false`, or `null` to leave it out, over the defaults. | `map(bool)` | `{}` | No |
| `full_management` | The same for full management. | `map(bool)` | `{}` | No |
| `organization` | `{ cross_account_backup = false, delegated_administrator = false, multi_party_approval = false }`. Only in the management account. | `object({...})` | `null` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the account. | No |
| `services` | Names of the services that are on. | No |
