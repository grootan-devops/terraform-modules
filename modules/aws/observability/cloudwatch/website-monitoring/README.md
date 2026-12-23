# AWS CloudWatch Website Monitoring Module

Shows whether your website works, in two ways. Each part is off until you add an entry, and one works without the other.

| Part | Input | What it does |
| --- | --- | --- |
| Canaries (CloudWatch Synthetics) | `canaries` | Scripts that visit your site or call your API on a schedule. You know that it is down before your customers do |
| App monitors (CloudWatch RUM, real user monitoring) | `app_monitors` | Data from the browsers of real visitors: how fast pages load, which JavaScript errors happen and which requests fail |

A canary with only a script runs every 5 minutes on the newest Playwright runtime, and its results are encrypted with
your key. An app monitor with only its domains records 10% of the visits, sets no cookies and keeps the data for 30 days.

### Architecture & Managed Resources

```mermaid
flowchart LR
  kms[security/kms] -->|kms_key_arn| c
  role[security/iam/role] --> c["aws_synthetics_canary.this[key]"]
  rt[data.aws_synthetics_runtime_version] -->|newest version| c
  c -->|screenshots, logs| s3[artifact_bucket]
  c --> g[aws_synthetics_group.this]
  c -->|SuccessPercent| a[observability/cloudwatch/alarm]
  web[RUM web client in your pages] -->|events| m["aws_rum_app_monitor.this[key]"]
  pool[Cognito identity pool] -->|guest credentials| web
  m --> d["aws_rum_metrics_destination.this[key]"]
  m -->|copy_to_logs| lg[CloudWatch log group]
  m -->|JsErrorCount, Http5xxCount| a
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_synthetics_canary.this["<key>"]` | One per entry | `canaries` |
| `module.canary_role[0]` | With canaries, without `canary_role` | `canary_policy_arns`, `permissions_boundary_arn` |
| `aws_synthetics_group.this[0]` and `aws_synthetics_group_association.this["<key>"]` | When asked, with canaries | `create_canary_group` |
| `aws_synthetics_group_association.existing["<group>/<key>"]` | One per group and canary | `canary_group_names` |
| `aws_rum_app_monitor.this["<key>"]` | One per entry | `app_monitors` |
| `aws_rum_metrics_destination.this["<key>"]` | When asked | `app_monitors[*].extended_metrics` |
| `module.alarms` | When asked | `alarms` |

#### What each part needs

| Input | Canaries | App monitors |
| --- | --- | --- |
| `artifact_bucket` | Required | Not used |
| `encryption`, `kms_key_arn` | `kms_key_arn` is required, unless `encryption = "aws_key"` | Not used: AWS encrypts the data with its own key |
| `create_canary_group`, `canary_group_names`, `canary_policy_arns`, `permissions_boundary_arn` | Optional, for every canary | Not used |
| `alarms` | Up to two alarms for each canary | Up to three alarms for each app monitor |

#### Fields of a canary

| Field | Default | Meaning |
| --- | --- | --- |
| `zip_file` | `null` | Path of a ZIP file with the script, below 225 KB. Give this or the next two |
| `s3_bucket`, `s3_key`, `s3_version` | `null` | ZIP file in S3 |
| `handler` | `index.handler` | `<file>.<function>`. Java: `<package>.<Class>::<method>` |
| `runtime` | `playwright` | See [Runtime](#runtime) |
| `schedule` | `rate(5 minutes)` | `rate(1 minute)` to `rate(1 hour)`, `rate(0 minute)` to run once, or `cron()` with six fields |
| `duration_in_seconds` | `0` | Stop the schedule after this time. `0` never stops |
| `timeout_in_seconds` | 300, or the time between two runs when that is shorter | 3 to 840 |
| `max_retries` | `0` | 0 to 2 more tries after a failed run |
| `memory_in_mb` | Set by AWS | 960 to 3008, in steps of 64 |
| `ephemeral_storage` | Set by AWS: 1024 | Disk in MB, 1024 to 5120 |
| `tracing` | `false` | X-Ray. Only `puppeteer` and `java` |
| `environment_variables` | `{}` | At most 4 KB. Not for secrets |
| `success_retention`, `failure_retention` | `31` | Days that CloudWatch keeps the data about runs, 1 to 455. Files in S3 stay until a lifecycle rule of the bucket deletes them |
| `enabled` | `true` | `false` stops the schedule |
| `vpc` | `null` | `{ subnet_ids, security_group_ids, ipv6 = false }` |

#### Runtime

AWS retires old runtimes, and then no canary can be created on them. `playwright`, `puppeteer`, `selenium` and `java`
therefore mean **the newest version of that family**, read from AWS at each plan. When AWS publishes a new version, the
next plan shows an update. To choose the moment yourself, give a full version such as `syn-nodejs-playwright-9.0`.

#### Private sites

With `vpc` the canary runs in your subnets. The VPC needs DNS resolution and DNS hostnames, and the canary must reach S3
and CloudWatch: through a NAT gateway, or through endpoints for `s3` and `monitoring`.

#### Fields of an app monitor

| Field | Default | Meaning |
| --- | --- | --- |
| `domains` | Required | 1 to 5 domains of your site, without `https://`. `*.example.com` covers subdomains |
| `identity_pool_id` | `null` | Identity pool that allows guests, see [How visitors get access](#how-visitors-get-access) |
| `guest_role_arn` | `null` | Guest role, only for the classic flow |
| `session_sample_rate` | `0.1` | Share of the visits to record, 0 to 1 |
| `telemetries` | `["errors", "performance", "http"]` | What to record |
| `allow_cookies` | `false` | Count visitors and sessions with cookies |
| `tracing` | `false` | Trace requests with X-Ray. Needs `http` in `telemetries` |
| `included_pages` | `[]` | Record only these full URLs, at most 50 |
| `excluded_pages` | `[]` | Do not record these full URLs, at most 50. Not with `included_pages` |
| `favorite_pages` | `[]` | Full URLs with a star in the console, at most 50 |
| `custom_events` | `false` | Accept events from your own code |
| `copy_to_logs` | `false` | Copy events to CloudWatch Logs |
| `extended_metrics` | `false` | Allow extended and custom metrics in CloudWatch |

#### Add it to your pages

Terraform creates only the AWS side. Install the web client in your site, with the output `app_monitor_ids`: open the app
monitor in the console and copy the code snippet, or use the npm package `aws-rum-web`. The settings of the web client
decide what is really sent, so give it the same sample rate, telemetries and cookie setting.

#### How visitors get access

The browser must sign its data. An identity pool is one way to do it, and it is not required.

| Way | Do |
| --- | --- |
| Cognito identity pool with guests (the usual way) | Set `identity_pool_id` of the app monitor, and put each policy of `guest_policies` on the guest role of the pool, as in the [complete example](#complete-production-example) |
| Your site already has AWS credentials | Leave `identity_pool_id` empty and call `cwr('setAwsCredentials', ...)` in the page |
| A policy on the app monitor that lets everybody send | Not in the provider. Add it with the AWS CLI: `aws rum put-resource-policy` |

Leave `guest_role_arn` empty unless the pool uses the older classic flow. `security/iam/role` cannot create the guest role,
because it does not support Cognito as the trusted party.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | To see the metrics and logs: `observability/cloudwatch/cross-account-observability` |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. The key and the identity pool must be in the same Region. |
| Copy it to other Regions | Canaries: AWS can run one in several locations, but the provider cannot. Use one call for each Region. App monitors: AWS has no such feature, but visitors from everywhere can send to one |

#### Argument coverage

Every argument in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_synthetics_canary` | `name` | `application`, `environment`, `name` and the key, in lowercase |
| | `artifact_s3_location` | `artifact_bucket`, folder `<application>-<environment>-<name>/<key>` |
| | `artifact_config`, `kms_key_arn` | `encryption` and `kms_key_arn` |
| | `execution_role_arn` | Not an input: the role of this module |
| | `runtime_version` | `canaries[*].runtime` |
| | `start_canary` | `canaries[*].enabled` |
| | `delete_lambda` | Not an input: always `true` |
| | `schedule`, `run_config`, `vpc_config` | `canaries[*]`, see [Fields of a canary](#fields-of-a-canary) |
| | `success_retention_period`, `failure_retention_period` | `canaries[*].success_retention`, `failure_retention` |
| | All others | Same name in `canaries[*]` or `tags` |
| `aws_synthetics_group` | `name`, `tags` | `create_canary_group` |
| `aws_synthetics_group_association` | `group_name`, `canary_arn` | `create_canary_group`, `canary_group_names` |
| `aws_rum_app_monitor` | `name` | `application`, `environment`, `name` and the key |
| | `domain_list` | `app_monitors[*].domains` |
| | `domain` | Not an input: `domains` takes one domain too |
| | `cw_log_enabled` | `app_monitors[*].copy_to_logs` |
| | `custom_events` | `app_monitors[*].custom_events` |
| | `app_monitor_configuration.enable_xray` | `app_monitors[*].tracing` |
| | All others in `app_monitor_configuration`, and `tags` | Same name in `app_monitors[*]` or `tags` |
| `aws_rum_metrics_destination` | `destination` | `app_monitors[*].extended_metrics`. Always `CloudWatch` |
| | `destination_arn`, `iam_role_arn` | Not an input: only for CloudWatch Evidently, which AWS has shut down |

#### What this module cannot set

AWS has these settings, but the provider does not.

- Canaries: several locations for one canary, Firefox, checks from a JSON file without a script, comparing screenshots,
  and a test run before an update.
- App monitors: the extended and custom metrics themselves. With `extended_metrics = true`, define them in the console or
  with `aws rum batch-create-rum-metric-definitions`.
- App monitors for Android and iOS, source maps to make JavaScript errors readable, and the policy on the app monitor.

#### What Terraform does not show

- A new script in the same `zip_file` path or the same `s3_key`. Give it a new name, or a new `s3_version`.
- Whether the canary succeeds. Use `alarms`.
- The log groups `/aws/lambda/cwsyn-<canary>-<id>`. AWS creates them, without your key and without a retention time. See
  [Logs of canaries](#logs-of-canaries).
- Whether your pages send data. Look at the metric `SessionCount` in `AWS/RUM`.

### Security & Compliance Guardrails

Canaries:

- **Encrypted with your key by default.** One key encrypts the results in S3 and the environment variables.
  `encryption = "aws_key"` uses keys that AWS owns.
- **The key is checked first:** enabled, yours, symmetric, and in the same account and Region.
- The role can write only to its own folder of the bucket and its own log groups, and only metrics of Synthetics. AWS
  needs `s3:ListAllMyBuckets` on `*`. Permissions for X-Ray and the VPC are there only when a canary uses them.
- Keep passwords in Secrets Manager. Let the role read them with `canary_policy_arns`.

App monitors:

- **Everybody can read the app monitor ID and the identity pool ID in your pages.** So each policy in `guest_policies`
  allows only sending, and only to its own app monitor. Someone can still send false data.
- `domains` limits which sites may send.
- **Cookies are off.** Without them you see no returning visitors and no whole sessions. With them, many countries need
  the visitor to agree first.
- Page addresses are recorded. Keep personal data out of them, or use `excluded_pages`.

#### Bucket and key

- A bucket of `storage/s3` accepts only files with its own key. Give the same `kms_key_arn` to both, and do not use
  `encryption = "aws_key"` with it.
- A key of `security/kms` needs no extra statement: its policy lets IAM policies of the account decide. Another key must
  allow `canary_role_arn` to use `kms:Decrypt` and `kms:GenerateDataKey`.
- Whoever runs Terraform needs `kms:CreateGrant` and `kms:Encrypt` on the key.

#### Logs of canaries

A canary runs on Lambda, and each run writes a log to `/aws/lambda/cwsyn-<canary>-<id>`. **The module has no switch to
turn this off:** AWS lists the permissions for CloudWatch Logs as required for the role of a canary.

AWS creates the log group without an end date and without your key. The module cannot create it first: the name is known
only after the canary exists, and a canary that starts can create the group before Terraform does. So keep the logs for 3
days after the first apply. Either run
`aws logs put-retention-policy --log-group-name <name> --retention-in-days 3`, or let Terraform own the group. For that,
add this to your root module after the first apply:

```hcl
import {
  to = module.canary_logs.aws_cloudwatch_log_group.this
  id = module.website.canary_log_group_names["home"]
}

module "canary_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application    = "orders"
  environment    = "prod"
  name           = "home-canary-logs"
  log_group_name = module.website.canary_log_group_names["home"]
  kms_key_arn    = module.kms.arn
}
```

The key must allow CloudWatch Logs, or set `encryption = "aws_key"`. A replaced canary gets a new log group.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Canaries: on by default with your key. App monitors: AWS encrypts the data with its own key, and has no setting for yours. |
| Deletion protection | AWS has none for canaries and app monitors. Results of canaries stay in the bucket. |
| Backup | Canaries: keep the script in Git. App monitors keep events for 30 days; `copy_to_logs` keeps a copy in CloudWatch Logs. |
| High availability | Managed by AWS in one Region. With `vpc`, use subnets in two zones. |
| Logging | Each run of a canary writes a log to the bucket and to CloudWatch Logs; AWS requires this, see [Logs of canaries](#logs-of-canaries). `copy_to_logs` for app monitors is off by default. AWS creates its log group with 30 days; you can change the days there. |
| Alarms | Off by default: `alarms = { create = true }`. See [Alarms](#alarms). |
| Encryption in transit | Canaries can test HTTPS addresses. All calls to AWS use HTTPS. |
| IAM | One role for all canaries. Add rights with `canary_policy_arns`, limit it with `permissions_boundary_arn`, or bring your own with `canary_role`. |
| Public access | Only visitors of your `domains` may send data, through your identity pool. |
| Secrets | Not in `environment_variables`. A canary reads them from Secrets Manager with `canary_policy_arns`. |
| Cost | **Set a lifecycle rule on the bucket, and 3 days on the log groups of canaries.** Both grow for ever otherwise. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 no
resource was deprecated. AWS has shut down Evidently, the other destination for metrics of app monitors.

AWS charges for each run of a canary, and for Lambda, S3 and CloudWatch Logs. A canary that runs every minute costs five
times as much as one that runs every 5 minutes. For app monitors AWS charges for each event, so `session_sample_rate`
sets the cost. `copy_to_logs` and `tracing` cost extra.

## Usage Examples

### Minimal Working Example

For only one part, leave out the other map. Without canaries you need no bucket and no key.

```hcl
module "website_monitoring" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/website-monitoring?ref=<version>"

  application     = "orders"
  environment     = "prod"
  name            = "shop"
  artifact_bucket = "orders-prod-canary-results"
  kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"

  canaries = {
    home = { zip_file = "home-v1.zip" }
  }

  app_monitors = {
    shop = {
      domains          = ["shop.example.com"]
      identity_pool_id = "us-east-1:1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    }
  }
}
```

### Complete Production Example

A shop with four canaries and two app monitors, and everything that they need: the key, the bucket for the results, the
alarm topic, the identity pool and the role of the visitors. All names and IDs are placeholders.

```hcl
provider "aws" {
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "website-monitoring"

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = ["111122223333"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:orders-prod-website-alerts" }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "website-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "results" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "canary-results"
  kms_key_arn = module.kms.arn

  lifecycle_configuration = {
    rules = {
      delete-old-results = {
        expiration                    = { days = 90 }
        noncurrent_version_expiration = { noncurrent_days = 7 }
      }
    }
  }

  logging = {
    create = true
    s3     = { target_bucket = "orders-prod-access-logs" }
  }
}

resource "aws_iam_policy" "read_test_user" {
  name = "orders-prod-read-test-user"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "secretsmanager:GetSecretValue"
      Resource = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-prod-test-user-a1b2c3"
    }]
  })
}

resource "aws_cognito_identity_pool" "visitors" {
  identity_pool_name               = "orders-prod-visitors"
  allow_unauthenticated_identities = true
}

resource "aws_iam_role" "visitors" {
  name = "orders-prod-visitors"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = "cognito-identity.amazonaws.com" }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals             = { "cognito-identity.amazonaws.com:aud" = aws_cognito_identity_pool.visitors.id }
        "ForAnyValue:StringLike" = { "cognito-identity.amazonaws.com:amr" = "unauthenticated" }
      }
    }]
  })
}

resource "aws_iam_role_policy" "visitors" {
  for_each = module.website_monitoring.guest_policies

  name   = "send-to-${each.key}"
  role   = aws_iam_role.visitors.name
  policy = each.value
}

resource "aws_cognito_identity_pool_roles_attachment" "visitors" {
  identity_pool_id = aws_cognito_identity_pool.visitors.id
  roles            = { unauthenticated = aws_iam_role.visitors.arn }
}

module "website_monitoring" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/website-monitoring?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "shop"
  tags        = { Team = "payments" }

  encryption               = "customer_key"
  kms_key_arn              = module.kms.arn
  artifact_bucket          = module.results.name
  create_canary_group      = true
  canary_group_names       = ["all-websites"]
  canary_policy_arns       = [aws_iam_policy.read_test_user.arn]
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/workload-boundary"

  canaries = {
    home = {
      zip_file = "home-v1.zip"
    }

    checkout = {
      handler            = "checkout.handler"
      s3_bucket          = "orders-prod-scripts"
      s3_key             = "canaries/checkout.zip"
      s3_version         = "3sL4kqtJlcpXroDTDmJrmSpXd3dIbrHY"
      runtime            = "syn-nodejs-puppeteer-19.0"
      schedule           = "rate(10 minutes)"
      timeout_in_seconds = 120
      max_retries        = 1
      memory_in_mb       = 1536
      ephemeral_storage  = 2048
      tracing            = true
      success_retention  = 7
      failure_retention  = 90

      environment_variables = {
        BASE_URL = "https://shop.example.com"
      }
    }

    admin = {
      zip_file = "admin-v3.zip"
      schedule = "cron(0 8-18 ? * MON-FRI *)"

      vpc = {
        subnet_ids         = ["subnet-0a1b2c3d4e5f60718", "subnet-1a2b3c4d5e6f70819"]
        security_group_ids = ["sg-0a1b2c3d4e5f60718"]
        ipv6               = false
      }
    }

    sale = {
      zip_file            = "sale-v1.zip"
      runtime             = "selenium"
      handler             = "sale.handler"
      schedule            = "rate(1 minute)"
      duration_in_seconds = 86400
      enabled             = false
    }
  }

  app_monitors = {
    shop = {
      domains             = ["shop.example.com", "*.shop.example.com"]
      identity_pool_id    = aws_cognito_identity_pool.visitors.id
      session_sample_rate = 0.5
      telemetries         = ["errors", "performance", "http"]
      allow_cookies       = true
      tracing             = true
      excluded_pages      = ["https://shop.example.com/admin"]
      favorite_pages      = ["https://shop.example.com/checkout"]
      custom_events       = true
      copy_to_logs        = true
      extended_metrics    = true
    }

    docs = {
      domains          = ["docs.example.com"]
      identity_pool_id = aws_cognito_identity_pool.visitors.id
      telemetries      = ["errors"]
      included_pages   = ["https://docs.example.com/start"]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["docs_js_errors"]
    thresholds    = { checkout_failing = 100, checkout_duration = 20000, shop_js_errors = 50, shop_page_speed = 2500 }
  }
}

output "app_monitor_ids" {
  description = "IDs for the code snippets in the pages."
  value       = module.website_monitoring.app_monitor_ids
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Letters, digits, `_` and `-`. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. The whole name is at most 194 characters. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `canaries` | Key to canary, see [Fields of a canary](#fields-of-a-canary). A key has lowercase letters, digits and `_`. | `map(object({...}))` | `{}` | No |
| `artifact_bucket` | Name of an existing bucket for the canary results, without a period. Required with canaries. | `string` | `null` | No |
| `encryption` | Canary results: `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. Required with canaries and `customer_key`. | `string` | `null` | No |
| `create_canary_group` | Create a group with every canary of this call, at most 10. | `bool` | `false` | No |
| `canary_group_names` | Existing groups that every canary joins. | `set(string)` | `[]` | No |
| `canary_role` | `{ arn }` of your own role for the canaries. The module then creates none. | `object({ arn = string })` | `null` | No |
| `canary_policy_arns` | More policies for the canary role. | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Policy that caps the canary role. | `string` | `null` | No |
| `app_monitors` | Key to app monitor, see [Fields of an app monitor](#fields-of-an-app-monitor). A key has lowercase letters, digits and `_`. | `map(object({...}))` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`, for both parts. Keys: see [Alarms](#alarms). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `canary_names` | Canary key to name. | No |
| `canary_arns` | Canary key to ARN. | No |
| `canary_log_group_names` | Canary key to the log group that AWS creates for its runs. | No |
| `canary_runtime_versions` | Canary key to runtime version. | No |
| `canary_role_arn` | Role of the canaries, or null. | No |
| `canary_group_arn` | Group, or null. | No |
| `kms_key_arn` | Your key, or null. | No |
| `app_monitor_ids` | App monitor key to the ID for the web client in your pages. | No |
| `app_monitor_names` | App monitor key to name. | No |
| `app_monitor_arns` | App monitor key to ARN. | No |
| `guest_policies` | App monitor key to the policy for the guest role. | No |
| `log_group_names` | App monitor key to the log group with the copy. Only with `copy_to_logs`. | No |
| `alarm_arns` | Alarm key to ARN. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment` or `name` | **Replaces all canaries and app monitors**, as in the next two rows |
| A canary key | **Replaces the canary.** The history of its runs is lost, the files in S3 stay |
| An app monitor key | **Replaces the app monitor.** Its data is lost, and the pages need the new ID |
| Any other field of a canary | In place. The canary stops, changes and starts again, so it runs at once |
| Any other field of an app monitor | In place |
| `kms_key_arn` | In place. Old results keep the old key, so do not delete it |
| Destroying the module | Deletes the canaries with their Lambda functions, and the app monitors with their data. The files in S3 and the log groups stay |

### Alarms

| You want | Set in `alarms` |
| --- | --- |
| All alarms | `create = true` |
| No alarms | Nothing, or `create = false` |
| All but one | `disabled = ["<canary>_failing"]` |
| Another limit | `thresholds = { <app monitor>_js_errors = 50 }` |
| A message | `sns_topic_arn`. The topic **and its KMS key** must allow `cloudwatch.amazonaws.com`, as in the [complete example](#complete-production-example) |

| Key | Goes off when | Default threshold |
| --- | --- | --- |
| `<canary>_failing` | The success rate is below the threshold for two periods in a row, or for one period with `cron()` | 90 (percent) |
| `<canary>_duration` | The runs take this many **milliseconds** or more | None: only with a threshold |
| `<app monitor>_page_speed` | For one of four visits the main content (LCP) needs this many **milliseconds** or more, for 30 minutes. Google calls 2500 good | None: only with a threshold |
| `<app monitor>_js_errors` | That many JavaScript errors in 5 minutes | 10 |
| `<app monitor>_http_5xx` | That many failed requests (5xx) in 5 minutes | 10 |

A canary on a `rate()` without an end also alarms when it stops sending data. Alarms of app monitors count only the
recorded visits: with a sample rate of 0.1, 10 errors stand for about 100. An app monitor without `errors`, `http` or
`performance` in `telemetries` has no alarm for it.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| Every run fails with an S3 or KMS error | The bucket or the key does not allow the role | See [Bucket and key](#bucket-and-key) |
| The runtime version is not supported | You gave a full version that AWS has retired | Use a newer one, or the family name |
| Runs time out with `vpc` | No way to S3, CloudWatch or the site | See [Private sites](#private-sites) |
| The browser shows 403 for `dataplane.rum` | The guest role lacks the policy of this app monitor | See [How visitors get access](#how-visitors-get-access) |
| `AccessDenied` with `copy_to_logs` | Whoever runs Terraform lacks `logs:PutResourcePolicy` | Allow it |

### Sandbox test

`tests/sandbox` first creates an app monitor alone, then a key, a bucket, two canaries and an app monitor with every feature
except an identity pool. How to run it: [module standard, file
07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- `canary.zip` holds one script, `index.mjs`, which opens a page.
- The test does not wait for a run. Look in the console whether the canary `once` succeeded.
- The key stays in "Pending deletion" for 7 days. The log groups `/aws/lambda/cwsyn-*` stay, and
  `/aws/vendedlogs/RUMService_*` may stay: delete them by hand.
- It works in Regions that have CloudWatch RUM. It does not work in opt-in Regions, because groups do not exist there.

## AWS References

- Canaries, runtime versions:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch_Synthetics_Canaries_Library.html
- Canaries, role:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch_Synthetics_Canaries_CanaryPermissions.html
- Canaries, encryption of results:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch_Synthetics_artifact_encryption.html
- Canaries, VPC: https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch_Synthetics_Canaries_VPC.html
- Canaries, groups: https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch_Synthetics_Groups.html
- App monitors, access for visitors:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-RUM-get-started-authorization.html
- App monitors, metrics: https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-RUM-metrics.html
- App monitors, extended and custom metrics:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-RUM-custom-and-extended-metrics.html
- App monitors, data protection:
  https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-RUM-data-protection.html
- App monitors, web client settings: https://github.com/aws-observability/aws-rum-web/blob/main/docs/configuration.md
