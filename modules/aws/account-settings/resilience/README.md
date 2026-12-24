# AWS Resilience Account Settings Module

Two switches that exist once for each account and Region: messages about problems of a zone, and the emergency stop for failure tests. **Call it once for each account and Region.** A second call in
the same Region would overwrite the first.

With only the required inputs, AWS sends an event each time it moves traffic out of a zone (an autoshift), also when none of your resources moves. The emergency stop is not touched.

### Architecture & Managed Resources

```mermaid
flowchart LR
  notifications[autoshift_notifications] --> observer["aws_arczonalshift_autoshift_observer_notification_status.this"]
  observer -->|event| bus[EventBridge] --> arc["alerts of network/arc"]
  lever[safety_lever] --> state["aws_fis_safety_lever_state.this"]
  state -->|stops all| tests["failure_tests of observability/resilience-hub"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_arczonalshift_autoshift_observer_notification_status.this` | On | `autoshift_notifications` |
| `aws_fis_safety_lever_state.this` | Off | `safety_lever` |

The settings take no names and no tags: `application`, `environment` and `name` are only in error messages.

#### Messages about an autoshift

The setting only makes the event. To get a message, use the `autoshift` event in `alerts` of [`network/arc`](../../network/arc/README.md).

#### Emergency stop

`safety_lever = { stop_all = true, reason = "..." }` stops every running failure test of AWS Fault Injection Service and blocks new ones, **also those of other teams**. Set `stop_all = false` with a
new reason to allow them again.

- **In a new account the lever is off already.** `stop_all = false` then fails, because AWS refuses a new reason without a change. Leave `safety_lever` out until you need it.
- Removing `safety_lever` changes nothing in AWS: a lever that stops the tests goes on stopping them. Set `stop_all = false` first.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Not possible: a setting counts only for its account |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not supported by AWS. Call the module in each Region that you use |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25: nothing is missing.

### Security & Compliance Guardrails

- The emergency stop is never changed by default, and needs a reason.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not applicable: these are settings. |
| Backup | Not applicable. |
| Encryption | No data is stored. |
| Encryption in transit | AWS accepts only TLS. |
| Logging | Changes are in CloudTrail. |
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

Checked on 2026-12-25: no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "resilience_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/resilience?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "account"
}
```

### Complete Production Example

Two Regions. In the first one all failure tests are stopped before a sale.

```hcl
provider "aws" {
  region = "eu-west-1"
}

provider "aws" {
  alias  = "spare"
  region = "eu-central-1"
}

module "resilience_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/resilience?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "account"

  autoshift_notifications = true
  safety_lever            = { stop_all = true, reason = "No failure tests before the sale" }
}

module "resilience_settings_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/resilience?ref=<version>"
  providers = { aws = aws.spare }

  application = "platform"
  environment = "prod"
  name        = "account"
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the label in error messages. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the label in error messages. | `string` | `**Required**` | Yes |
| `autoshift_notifications` | An event for every autoshift in the Region. Null leaves it alone. | `bool` | `true` | No |
| `safety_lever` | `{ stop_all, reason }`. Null leaves it alone. | `object({...})` | `null` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the account. | No |
| `failure_tests_stopped` | `true` while the lever stops all tests. Null when the module does not touch it. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `autoshift_notifications` removed with a destroy, or set to null | AWS sends these events no more |
| `safety_lever` removed | Nothing. The lever stays as it is |
