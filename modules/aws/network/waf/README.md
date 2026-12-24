# AWS WAF Module

A web ACL that stops bad requests before they reach your app. It protects load balancers, API Gateway, AppSync, Cognito, Amplify and CloudFront.

With only the required inputs you get three rule sets of AWS that block the usual attacks, known bad requests and known bad addresses. Add addresses, countries, rate limits and own rules with short inputs.

### Architecture & Managed Resources

```mermaid
flowchart LR
  request[Request] --> own["aws_wafv2_rule_group.own"]
  own --> managed["aws_wafv2_web_acl_rule.managed[set]"]
  managed --> groups["aws_wafv2_web_acl_rule.rule_group[label]"]
  groups --> default[default_action]
  default --> app[Your app]
  ips[allowed_ips, blocked_ips, ip_sets] --> sets["aws_wafv2_ip_set.this"]
  sets --> own
  limits[rate_limits, rules, countries] --> own
  acl["aws_wafv2_web_acl.this"] -->|association_arns| lb[network/load-balancer, security/cognito, integration/api-gateway/rest]
  acl -->|arn| cdn[network/cloudfront]
  acl --> logs[Log group, bucket or Firehose]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_wafv2_web_acl.this` | Once | `scope`, `default_action`, `token_domains`, `body_limit_kb` |
| `aws_wafv2_web_acl_rule.managed["<set>"]` | One per entry | `managed_rules` |
| `aws_wafv2_rule_group.own`, `aws_wafv2_web_acl_rule.own` | With an own rule | `allowed_ips`, `blocked_ips`, countries, `rate_limits`, `rules`, `block_page` |
| `aws_wafv2_ip_set.this["<list>"]` | One per list and IP version | `allowed_ips`, `blocked_ips`, `ip_sets` |
| `aws_wafv2_web_acl_rule.rule_group["<label>"]` | One per entry | `rule_groups` |
| `aws_wafv2_web_acl_association.this["<label>"]` | One per entry | `association_arns` |
| `aws_wafv2_web_acl_logging_configuration.this`, and a [`log-group`](../../observability/cloudwatch/log-group/README.md) | Off | `logs` |
| `aws_wafv2_api_key.this` | Off | `captcha_key_domains` |
| Alarms, by [`alarm`](../../observability/cloudwatch/alarm/README.md) | Off | `alarms` |

#### In which order

1. `allowed_ips`: they get in, and nothing else is checked.
2. `blocked_ips`, `blocked_countries` or `only_countries`
3. `rate_limits`, by name
4. `rules`, by `priority`
5. `managed_rules`
6. `rule_groups`, by `priority`
7. `default_action`

#### Rule sets of AWS

| Name | Stops | Units |
| --- | --- | --- |
| `anti_ddos` | Floods of requests. **Paid** | 50 |
| `ip_reputation` (default) | Addresses that Amazon knows as bad | 25 |
| `anonymous_ip` | VPN, Tor and hosting providers. It also blocks good visitors | 50 |
| `known_bad_inputs` (default) | Requests of known attacks, such as Log4j | 200 |
| `common` (default) | The usual attacks on websites (OWASP) | 700 |
| `admin_protection` | Admin pages from outside | 100 |
| `sql_database` | SQL injection | 200 |
| `linux` | Attacks on Linux files | 200 |
| `posix` | Commands for Linux and Unix | 100 |
| `windows` | Commands for Windows and PowerShell | 200 |
| `php` | Attacks on PHP | 100 |
| `wordpress` | Attacks on WordPress | 100 |
| `account_creation` | Fake sign-ups. **Paid** | 50 |
| `account_takeover` | Stolen passwords at the login. **Paid** | 50 |
| `bot_control` | Bots. **Paid** | 50 |

- **Start with `count_only = true`** for a new set in production. Look at the sampled requests for some days, then remove it.
- `common` blocks bodies above 8 KB (`SizeRestrictions_BODY`). For uploads use `actions = { SizeRestrictions_BODY = "count" }`.
- A wrong rule name in `actions` is ignored by AWS without a message. Copy it from the [list](https://docs.aws.amazon.com/waf/latest/developerguide/aws-managed-rule-groups-list.html).
- **Units:** up to 1500 are in the price, 5000 is the limit. `own_rules_capacity` counts too, 500 by default. The plan stops above 5000.

Settings of the paid sets: `bot_control = { level = "COMMON" | "TARGETED", machine_learning }`, `anti_ddos = { block_sensitivity, challenge, challenge_sensitivity }`, and `login = { path, payload, username_field, password_field, email_field, registration_page }`
for `account_takeover` and `account_creation`.

#### Own rules

| `field` | `compare` | `values` |
| --- | --- | --- |
| `path`, `query`, `method`, `body`, `cookies`, `header:<name>` | `equals`, `starts_with`, `ends_with`, `contains`, `contains_word`, `regex` | Texts. One match is enough |
| The same | `larger_than` | Bytes |
| The same | `sql_injection`, `cross_site_scripting` | None |
| `ip` | `equals` | Keys of `ip_sets` |
| `country`, `asn`, `label` | `equals` | `DE`; the number of a network; a label of an earlier rule |

All conditions of a rule must match. `not = true` turns one around. For "this or that" write two rules.

Actions: `block`, `allow`, `count`, `captcha` (a puzzle) and `challenge` (a silent check of the browser). `captcha` and `challenge` cost extra per request and work only for browsers, not for apps and APIs.

#### CloudFront

Call the module with `scope = "cloudfront"` and a provider in us-east-1. Leave out `association_arns`, and give the output `arn` to the distribution.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | Not supported by AWS: one web ACL for each account. Share the same inputs |
| Create it in another Region | `providers = { aws = aws.<alias> }`. One for each Region, or one for CloudFront |
| Copy it to other Regions | Not supported by AWS. Call the module again |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Rules over all accounts of an organization | AWS Firewall Manager | |

Not covered: payments by bots (`monetization_config`), hiding data in samples (`data_protection_config`), and the answer check of the login sets.

#### What Terraform does not show

- **A change that somebody makes by hand in the rule group of your own rules.** The provider does not compare it. The next change of an own rule writes everything again.
- Rules that somebody added to the web ACL by hand. The module ignores changes of `rule` there, because each rule is a resource of its own. This is what the provider recommends.

### Security & Compliance Guardrails

- `/0` is refused in every list: it would let everybody in, or nobody.
- `client_ip_header` believes a header that everybody can write. Use it only when the app cannot be reached without your proxy.
- The log hides `authorization` and `cookie`.
- An address that is allowed skips all rules, also the ones against attacks.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered. AWS refuses to delete a web ACL that is in use. |
| Backup | Not applicable: the rules are in your code. |
| Encryption | The log group uses `kms_key_arn`, or the key of AWS. |
| Encryption in transit | WAF looks at requests after TLS ends at the protected resource. |
| Logging | Off. `logs`, 3 days. |
| Alarms | Off. `blocked_requests` and `allowed_requests`, with your thresholds. |
| IAM | The module makes no role. |
| Public access | Not applicable. |
| High availability | Run by AWS. A load balancer blocks when WAF does not answer, unless you set `allow_when_waf_fails`. |
| Secrets | `captcha_api_key` is marked as sensitive, but each browser sees it. |
| Cost | Per web ACL, rule and request. The paid sets, `captcha`, `challenge`, `body_limit_kb` and more than 1500 units cost extra: [prices](https://aws.amazon.com/waf/pricing/). |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-24: no argument used here is deprecated in provider 6.75.0. Only the old WAF Classic is shut down; this is the new WAF. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "waf" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/waf?ref=<version>"

  application = "shop"
  environment = "dev"
  name = "web"
  association_arns = {
    web = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/0123456789abcdef"
  }
}
```

### Complete Production Example

A web ACL for a load balancer with every kind of own rule, and one for CloudFront.

These cannot be combined: `blocked_countries` and `only_countries`; `scope = "cloudfront"` and `association_arns`; `logs.destination` and `kms_key_arn`.

```hcl
provider "aws" {
  region = "eu-west-1"
}

provider "aws" {
  alias = "us_east_1"
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name = "waf"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:aws-waf-logs-shop-prod-*"] }]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name = "waf-alerts"
  kms_key_arn = module.kms.arn
  publishers = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }
}

module "load_balancer" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"

  application = "shop"
  environment = "prod"
  name = "web"
  type = "application"
  public = true
  subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  security_group_ids = ["sg-0123456789abcdef0"]
  certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  listeners = { https = { port = 443, response = { status = 200, body = "ok" } } }
}

module "waf" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/waf?ref=<version>"

  application = "shop"
  environment = "prod"
  name = "web"
  tags = { Team = "security" }
  kms_key_arn = module.kms.arn
  association_arns = { web = module.load_balancer.arn }
  allowed_ips = ["203.0.113.0/24"]
  blocked_ips = ["198.51.100.7/32"]
  blocked_countries = ["KP"]
  ip_sets = { office = ["203.0.113.0/24", "2001:db8::/32"] }
  own_rules_capacity = 500
  token_domains = ["example.com"]
  block_page = { body = "<h1>Not allowed</h1>" }

  managed_rules = {
    ip_reputation    = {}
    known_bad_inputs = {}
    common           = { actions = { SizeRestrictions_BODY = "count" } }
    sql_database     = {}
    php              = { count_only = true }
  }

  rate_limits = {
    everybody = { limit = 2000 }
    login     = { limit = 50, window_seconds = 60, paths = ["/login", "/reset"], action = "captcha" }
  }

  rules = {
    admin-only-from-office = {
      priority = 10
      conditions = [
        { field = "path", compare = "starts_with", values = ["/admin"] },
        { field = "ip", values = ["office"], not = true },
      ]
    }
    count-tools = {
      priority   = 20
      action     = "count"
      labels     = ["tool"]
      conditions = [{ field = "header:user-agent", compare = "contains", values = ["curl", "python"] }]
    }
    no-tools-at-checkout = {
      priority = 30
      action   = "challenge"
      conditions = [
        { field = "label", values = ["tool"] },
        { field = "path", compare = "equals", values = ["/checkout"] },
      ]
    }
  }

  logs = {
    create            = true
    retention_in_days = 3
    actions           = ["BLOCK", "COUNT", "CAPTCHA", "CHALLENGE"]
    hidden_headers    = ["authorization", "cookie", "x-api-key"]
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { blocked_requests = 1000 }
  }
}

module "cloudfront_waf" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/waf?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name = "cdn"
  scope = "cloudfront"

  managed_rules = {
    ip_reputation    = {}
    known_bad_inputs = {}
    common           = {}
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `scope` | `regional` or `cloudfront`. | `string` | `"regional"` | No |
| `association_arns` | Label to the ARN of what is protected. | `map(string)` | `{}` | No |
| `default_action` | `allow` or `block`, when no rule matches. | `string` | `"allow"` | No |
| `managed_rules` | Name of a set to `{ count_only = false, actions = {}, version }` and its settings. See [the table](#rule-sets-of-aws). | `map(object({...}))` | `common`, `known_bad_inputs`, `ip_reputation` | No |
| `allowed_ips` | Ranges that always get in. | `list(string)` | `[]` | No |
| `blocked_ips` | Ranges that never get in. | `list(string)` | `[]` | No |
| `blocked_countries` | Codes such as `KP`. | `set(string)` | `[]` | No |
| `only_countries` | Only these get in. | `set(string)` | `[]` | No |
| `rate_limits` | Name to `{ limit, window_seconds = 300, paths = [], action = "block" }`. | `map(object({...}))` | `{}` | No |
| `rules` | Name to `{ priority, action = "block", labels = [], conditions }`. See [Own rules](#own-rules). | `map(object({...}))` | `{}` | No |
| `ip_sets` | Key to ranges, for `rules`. | `map(list(string))` | `{}` | No |
| `own_rules_capacity` | Room for your own rules. | `number` | `500` | No |
| `rule_groups` | Label to `{ arn, priority, count_only = false }`. | `map(object({...}))` | `{}` | No |
| `client_ip_header` | Header with the address of the visitor. | `string` | `null` | No |
| `block_page` | `{ body, status = 403, content_type = "TEXT_HTML" }` for your own rules. | `object({...})` | `null` | No |
| `body_limit_kb` | 16, 32, 48 or 64. Paid above 16. | `number` | `16` | No |
| `token_domains` | Domains that share the token of captcha and challenge. | `set(string)` | `[]` | No |
| `captcha_key_domains` | Domains that show the captcha on their own page. | `set(string)` | `[]` | No |
| `logs` | `{ create = false, retention_in_days = 3, destination = { arn }, actions = [], hidden_headers = ["authorization", "cookie"], hide_query = false }`. | `object({...})` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`, for the log group. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key for the log group. | `string` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the web ACL. | No |
| `arn` | ARN. For `network/cloudfront`. | No |
| `own_rule_group_arn` | For `rule_groups` of another call. | No |
| `captcha_api_key` | For the captcha on your own page. | Yes |
| `log_group_name` | For metric filters and dashboards. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name`, `scope` | A new web ACL. **The app is without protection for a moment** |
| `own_rules_capacity` | A new rule group is made first, then the old one goes |
| Everything else | In place |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `WAFLimitsExceededException` at the rule group | Your own rules need more units | Raise `own_rules_capacity` |
| Good visitors are blocked | A rule set hits them | Look at the sampled requests, then set that rule to `count` |
| `WAFUnavailableEntityException` | The protected resource is new | Apply again |

### Sandbox test

`tests/sandbox` makes a web ACL with own rules and a log, then removes lists that are in use. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test). It does not cover the paid sets.

## AWS References

- How rules work: https://docs.aws.amazon.com/waf/latest/developerguide/web-acl-processing.html
- Rate limits: https://docs.aws.amazon.com/waf/latest/developerguide/waf-rule-statement-type-rate-based.html
- Units: https://docs.aws.amazon.com/waf/latest/developerguide/aws-waf-capacity-units.html
- Logs: https://docs.aws.amazon.com/waf/latest/developerguide/logging.html
- Metrics: https://docs.aws.amazon.com/waf/latest/developerguide/waf-metrics.html
