# Amazon Macie Module

Finds personal data in S3, such as names, card numbers and passwords, and warns when a bucket becomes public.

With only the required inputs Macie is on and watches the settings of all buckets. **AWS then usually also starts to read samples of your files by itself.** This "automated discovery" is free for 30 days and
then has a price for each GB and each file. The provider cannot turn it off: see [What this module cannot set](#what-this-module-cannot-set).

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `account` |
| Create it | Once for each account and Region, best for the whole organization from one account |
| Price while idle | Each bucket by the month, and automated discovery until you turn it off. Jobs cost by the size of what they read |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `results_export.bucket_name` | `storage/s3/standard` `ready` | Where the results stay for longer than 90 days |
| `results_export.kms_key_arn` | `security/kms` `arn` | Encrypts them |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of personal data or a public bucket |

## Used by

No other module takes an output of this one yet.

## Values by environment

Point `jobs` at the buckets of prod, and once at those of uat and preprod: personal data in a lower environment is a finding by itself.

## Architecture & Managed Resources

```mermaid
flowchart LR
  buckets[Your buckets] --> account["aws_macie2_account.this"]
  jobs[jobs] --> job["aws_macie2_classification_job.this[name]"]
  patterns[data_identifiers] --> identifier["aws_macie2_custom_data_identifier.this[label]"] --> job
  buckets --> job
  job -->|results_export| results[storage/s3/standard]
  account --> rule["aws_cloudwatch_event_rule.alert[label]"] --> topic[integration/sns]
  job --> rule
  account --> filter["aws_macie2_findings_filter.this[name]"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_macie2_account.this` | Always | `enabled`, `update_minutes` |
| `aws_macie2_classification_job.this["<name>"]` | One per entry. **Paid** | `jobs` |
| `aws_macie2_custom_data_identifier.this["<label>"]` | One per entry | `data_identifiers` |
| `aws_macie2_findings_filter.this["<name>"]` | One per entry | `filters` |
| `aws_macie2_classification_export_configuration.this` | Off | `results_export` |
| `aws_macie2_organization_admin_account.this` | Off | `delegated_admin_account_id` |
| `aws_macie2_organization_configuration.this` | Off | `organization` |
| `aws_macie2_member.this["<label>"]` | One per entry | `members` |
| `aws_macie2_invitation_accepter.this` | Off | `accept_invitation_from` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | One per entry | `alerts` |

**Call it once for each account and Region.** Macie is on or off for the whole account there.

### Jobs

- A job reads the files that you choose, and pays by size: [prices](https://aws.amazon.com/macie/pricing/). Begin with a small `sample_percent`.
- A repeated job (`every`) reads only files that are new since the last time.
- **Nearly every change makes a new job.** With `scan_existing = true` it reads and costs everything again.
- A one-time job stays in the list of AWS after it ends. Taking it out of `jobs` changes nothing in the findings.
- A bucket with your own KMS key must allow the role in the output `service_role_arn`.

### An organization

1. In the management account: `delegated_admin_account_id = "<security account>"`, in each Region.
2. In the security account: `organization = {}` turns Macie on in new accounts. Put accounts that exist already into `members`, without `invite`.
3. `jobs` of the security account can read buckets of all of them, with `buckets_of_accounts`.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `members` and `organization`, or one call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `members` here and `accept_invitation_from` there |
| Create it in another Region | One call for each Region. A job reads only buckets of its own Region |
| Copy it to other Regions | Not supported by AWS |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Automated discovery, which looks into a part of all buckets every day | `aws macie2 update-automated-discovery-configuration --status DISABLED`, once in each Region, in an organization in the administrator account | **Expect that it is on after the first apply.** AWS turns it on "depending on your account settings" and does not say which. Turn it off, or accept the [price](https://aws.amazon.com/macie/pricing/) |
| Lists of allowed texts | Console or CLI | `ignore_words` of `data_identifiers` |
| Show the found text in a finding | Console or CLI | |

## Security & Compliance Guardrails

- Macie shows where personal data is, not the data itself.
- An archived finding sends no message. Make `filters` with `archive = true` as narrow as possible.

### Key policy

The key of `results_export` needs `macie.amazonaws.com` with `kms:GenerateDataKey` and `kms:Encrypt`, as in the complete example.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AWS. **A destroy deletes all findings and jobs.** Use `enabled = false` for a break, at most 30 days for a job. |
| Backup | Macie keeps findings for 90 days. `results_export` keeps the details longer. |
| Encryption | AWS encrypts the findings with its own key. The export always uses yours. |
| Encryption in transit | Macie uses only TLS. |
| Logging | Calls are in CloudTrail. AWS writes a log of the jobs to `/aws/macie/classificationjobs`. |
| Alarms | No metric for findings. Use `alerts`. |
| IAM | Only the service role of AWS. |
| Public access | None. It warns about public buckets. |
| High availability | Regional, run by AWS. |
| Secrets | None. |
| Cost | For each bucket, for each GB that automated discovery and jobs read, and for each file that automated discovery watches. No job by default. |

### Alerts

| Event | You get a message when |
| --- | --- |
| `personal_data` (default) | A job finds personal data or secrets |
| `bucket_setting` (default) | A bucket becomes public, is shared, or loses its encryption |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

### Sandbox test

`tests/sandbox` turns on Macie with a pattern and a filter. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **Use an account and Region where Macie is off.** At the end the test turns Macie off, and AWS deletes the findings.
- It reads no file with a job, and needs no organization. Look in the console if automated discovery is on.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

Two repeated jobs, an own pattern, an export, a filter, new accounts of the organization and alerts.

These cannot be combined: `buckets` or `buckets_of_accounts` with `bucket_tags`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `enabled` | `false` pauses Macie. | `bool` | `true` | No |
| `update_minutes` | 15, 60 or 360: how often a repeated finding is sent. | `number` | `15` | No |
| `results_export` | `{ bucket_name, kms_key_arn, prefix }`. | `object({...})` | `null` | No |
| `jobs` | Name to `{ description, buckets, buckets_of_accounts, bucket_tags, every = "once", on_weekday = "MONDAY", on_day = 1, scan_existing = true, sample_percent = 100, prefixes, extensions, skip_prefixes, skip_extensions, identifiers, paused = false }`. **Paid.** | `map(object({...}))` | `{}` | No |
| `data_identifiers` | Label to `{ regex, description, keywords, max_distance = 50, ignore_words }`. | `map(object({...}))` | `{}` | No |
| `filters` | Name to `{ description, archive = false, position, criteria }`. | `map(object({...}))` | `{}` | No |
| `delegated_admin_account_id` | Account that manages the organization. | `string` | `null` | No |
| `organization` | `{ auto_enable = true }`. | `object({...})` | `null` | No |
| `members` | Label to `{ account_id, email, invite = false, message, enabled = true }`. | `map(object({...}))` | `{}` | No |
| `accept_invitation_from` | Account that may manage Macie here. | `string` | `null` | No |
| `alerts` | Label to `{ sns_topic_arn, events, only_high = false, enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the Macie account. | No |
| `service_role_arn` | Role of AWS that reads the buckets. | No |
| `bucket_policy_statements` | For `policy_statements` of `storage/s3/standard`. | No |
| `job_ids` | Name of each job to its ID. | No |
| `data_identifier_ids` | Label of each own pattern to its ID. | No |
| `alert_rule_arns` | Label of each alert to the ARN of its rule. | No |
