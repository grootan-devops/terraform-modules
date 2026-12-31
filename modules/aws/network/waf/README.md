# AWS WAF Module

A web ACL that stops bad requests before they reach your app. It protects load balancers, API Gateway, AppSync, Cognito, Amplify and CloudFront.

With only the required inputs you get three rule sets of AWS that block the usual attacks, known bad requests and known bad addresses. Add addresses, countries, rate limits and own rules with short inputs.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | One for all load balancers and APIs of an environment that take the same rules |
| Price while idle | Until 2027-01-31 each web ACL and each rule by the month, then each protected resource by the hour |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `association_arns` | `network/load-balancer` `arn`, `integration/api-gateway/rest` `stage_arn`, `integration/appsync/graphql` `arn`, `integration/appsync/events` `arn`, `security/cognito` `arn` | What it protects. CloudFront takes the `arn` of the web ACL itself |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the log |
| `logs.destination.arn` | `analytics/firehose` `arn`, `storage/s3/standard` `ready` | The log somewhere else. Set `stream_name` or `bucket_name` there: the name must start with `aws-waf-logs-` |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | `integration/api-gateway/rest` `web_acl.arn`, `integration/appsync/events` `web_acl.arn`, `integration/appsync/graphql` `web_acl.arn`, `network/cloudfront` `web_acl_arn` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `logs.create` | `true` | `true` | `true` | `true` |
| `logs.retention_in_days` | `3` | `14` | `30` | `90` |
| `alarms.create` | `false` | `true` | `true` | `true` |

The rules are the same in every environment, so that a rule that blocks your app shows up in dev and not in prod.

## Architecture & Managed Resources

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
| `aws_wafv2_web_acl.this` | Once | `scope`, `default_action`, `token_domains`, `token_valid_seconds`, `body_limit_kb`, `hidden_data`, `block_page` |
| `aws_wafv2_web_acl_rule.managed["<set>"]` | One per entry | `managed_rules` |
| `aws_wafv2_rule_group.own`, `aws_wafv2_web_acl_rule.own` | With an own rule | `allowed_ips`, `blocked_ips`, countries, `rate_limits`, `rules`, `upload_paths`, `block_page` |
| `aws_wafv2_ip_set.this["<list>"]` | One per list and IP version | `allowed_ips`, `blocked_ips`, `ip_sets` |
| `aws_wafv2_web_acl_rule.rule_group["<label>"]` | One per entry | `rule_groups` |
| `aws_wafv2_web_acl_association.this["<label>"]` | One per entry | `association_arns` |
| `aws_wafv2_web_acl_logging_configuration.this`, and a [`log-group`](../../observability/cloudwatch/log-group/README.md) | Off | `logs` |
| `aws_wafv2_api_key.this` | Off | `captcha_key_domains` |
| Alarms, by [`alarm`](../../observability/cloudwatch/alarm/README.md) | Off | `alarms` |

### In which order

1. `allowed_ips`: they get in, and nothing else is checked.
2. `blocked_ips`, `blocked_countries` or `only_countries`
3. `rate_limits`, by name
4. `rules`, by `priority`, and last the one of `upload_paths`
5. `managed_rules`
6. `rule_groups`, by `priority`
7. `default_action`

### Rule sets of AWS

| Name | Stops | Units |
| --- | --- | --- |
| `anti_ddos` | Floods of requests. **Paid until 2027-01-31** | 50 |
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
| `bot_control` | Bots. **Paid**, from 2027-02-01 only the level `TARGETED` | 50 |

- **Start with `count_only = true`** for a new set in production. Look at the sampled requests for some days, then remove it.
- **Uploads:** `common` blocks every body above 8 KB with a 403, also long JSON. Name the paths that may take more: `upload_paths = ["/upload"]`.
  Everywhere else large bodies stay blocked, and all other rules still count on these paths. They read only the first part of a file, so test with
  real files. When a rule stops good files, turn off only this rule in `actions`, such as `CrossSiteScripting_BODY = "count"`. Files can also
  go directly into S3 with a presigned URL: then they never pass WAF.
- A wrong rule name in `actions` is ignored by AWS without a message. Copy it from the [list](https://docs.aws.amazon.com/waf/latest/developerguide/aws-managed-rule-groups-list.html).
- **Units:** up to 1500 are in the price, from 2027-02-01 up to 2500. 5000 is the limit. `own_rules_capacity` counts too, 500 by default. The plan stops above 5000.

- **Only some paths:** `paths = ["/login"]` looks only at requests whose path starts with one of them, and `except_paths = ["/health"]` at all others. Large and small letters are the same. This lowers the price of the sets that
  you pay by request, such as `bot_control`.

Settings of single sets:

| Setting | Fields |
| --- | --- |
| `bot_control` | `level = "COMMON"` or `"TARGETED"`, `machine_learning = true` |
| `anti_ddos` | `block_sensitivity = "LOW"`, `challenge = true`, `challenge_sensitivity = "HIGH"`, `challenge_exempt` |
| `login`, for `account_takeover` and `account_creation` | `path`, `payload = "JSON"`, `username_field`, `password_field`, `regex = false`, `response` |
| `login`, only for `account_creation` | `registration_page`, `email_field`, `address_fields`, `phone_fields`, in the order of your form |

- `challenge_exempt` has 1 to 5 regular expressions for requests that cannot take a challenge. AWS compares them with the name of the host followed by the path, so `^/api/` never matches. The default is the one
  that AWS recommends: paths with `/api`, and files such as pictures and scripts.
- `regex = true` reads `path` and `registration_page` as regular expressions.
- `response` tells WAF which answers of your app are a failed login, so that it can stop who fails too often: `success_codes` and `failure_codes`, or `success_texts` and `failure_texts`. AWS offers it only for
  CloudFront.

### Own rules

| `field` | `compare` | `values` |
| --- | --- | --- |
| `path`, `query`, `query:<name>`, `method`, `body`, `cookies`, `header:<name>` | `equals`, `starts_with`, `ends_with`, `contains`, `contains_word`, `regex` | Texts. One match is enough |
| The same | `larger_than` | Bytes |
| The same | `sql_injection`, `cross_site_scripting` | None |
| `ja4` | As `path`, without the last two | Fingerprints of TLS clients, from the log. Finds one tool behind many addresses. Only for CloudFront and application load balancers |
| `ip` | `equals` | Keys of `ip_sets` |
| `country`, `asn`, `label` | `equals` | `DE`; the number of a network; a label of an earlier rule |

All conditions of a rule must match. `not = true` turns one around. For "this or that" write two rules.

`insert_headers = { partner = "yes" }` tells your app what the rule found. The app gets the header `x-amzn-waf-partner`. It works with every action except `block`.

Actions: `block`, `allow`, `count`, `captcha` (a puzzle) and `challenge` (a silent check of the browser). `captcha` and `challenge` work only for browsers, not for apps and APIs, and cost extra per request until 2027-01-31.

### CloudFront

Call the module with `scope = "cloudfront"` and a provider in us-east-1. Leave out `association_arns`, and give the output `arn` to the distribution.

### Logs and hidden data

| You want | Use |
| --- | --- |
| Only some requests in the log | `logs.actions`, `logs.labels`. One match is enough |
| Parts of a request not in the log | `logs.hidden_headers`, `logs.hide_query`, `logs.hide_path` |
| Parts of a request nowhere, also not in the sampled requests of the console | `hidden_data = { login = { field = "header", keys = ["authorization"] } }` |

Everybody who may read the sampled requests sees the headers of real visitors. Use `hidden_data` for each header, cookie or query argument that holds a secret. The rules still see the real value.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | Not supported by AWS: one web ACL for each account. Share the same inputs |
| Create it in another Region | `providers = { aws = aws.<alias> }`. One for each Region, or one for CloudFront |
| Copy it to other Regions | Not supported by AWS. Call the module again |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Rules over all accounts of an organization | AWS Firewall Manager | |
| More than 8 KB of a body behind a load balancer | `aws wafv2 update-web-acl --association-config`, up to 64 KB. The provider has no field for it yet | Leave it at 8. The next change by Terraform may take it back |

### Argument coverage

Checked with `hashicorp/aws` 6.75.0. Where the name of an argument and an input are not the same:

| Argument | Input |
| --- | --- |
| `captcha_config`, `challenge_config` | `token_valid_seconds` |
| `data_protection_config` | `hidden_data` |
| `custom_response`, `custom_response_body` | `block_page` |
| `override_action` | `managed_rules[*].count_only`, `rule_groups[*].count_only` |
| `single_query_argument`, `query_string`, `single_header`, `ja4_fingerprint` | `rules[*].conditions[*].field`: `query:<name>`, `query`, `header:<name>`, `ja4` |
| `custom_request_handling` | `rules[*].insert_headers` |
| `rule_label` | `rules[*].labels` |
| `scope_down_statement` | `managed_rules[*].paths` and `except_paths`, `rate_limits[*].paths` |
| `response_inspection`, `enable_regex_in_path` | `managed_rules[*].login.response` and `regex` |
| `address_fields`, `phone_number_fields` | `managed_rules[*].login.address_fields` and `phone_fields` |
| `label_name_condition`, `uri_path` of the log | `logs.labels`, `logs.hide_path` |
| `and_statement`, `or_statement`, `not_statement`, `byte_match_statement`, `regex_match_statement`, `size_constraint_statement`, `sqli_match_statement`, `xss_match_statement`, `geo_match_statement`, `asn_match_statement`, `ip_set_reference_statement`, `label_match_statement`, `rate_based_statement` | `rules`, `rate_limits`, countries and addresses. The module writes them into its rule group |

Not covered:

| Left out | Why |
| --- | --- |
| `monetization_config`, `monetize` | Payments by bots are a product of their own, not protection |
| `rule_json` | It replaces all rules of the web ACL with one text, and the provider sees no change by hand in it |
| `regex_pattern_set_reference_statement` | `compare = "regex"` takes several patterns in `values` |
| `all_query_arguments`, `json_body` | `query` and `body` look at the same text |
| `ja3_fingerprint`, `header_order` | `ja4` finds the same clients |
| `uri_fragment` | Browsers never send the part after `#` |
| `excluded_rule` | `rule_groups[*].actions` does the same with `count`, and more |
| `captcha_config` and `challenge_config` of a single rule | `token_valid_seconds` sets the time once for all rules |
| `header` and `json` of `response_inspection` | A status code or a text of the answer says the same |
| `exclude_rate_based_details` and `exclude_rule_match_details` of `data_protection_config` | They show the hidden value again in the details of a rule |
| `app_runner_service` in `body_limit_kb` | AWS App Runner takes no new customers |
| `description` of the address lists and the rule group | Their names say what they hold |

### What Terraform does not show

- **A change that somebody makes by hand in the rule group of your own rules.** The provider does not compare it. The next change of an own rule writes everything again.
- Rules that somebody added to the web ACL by hand. The module ignores changes of `rule` there, because each rule is a resource of its own. This is what the provider recommends.

## Security & Compliance Guardrails

- `/0` is refused in every list: it would let everybody in, or nobody.
- `client_ip_header` believes a header that everybody can write. Use it only when the app cannot be reached without your proxy.
- The log hides `authorization` and `cookie`. The sampled requests show them, unless you set `hidden_data`.
- An address that is allowed skips all rules, also the ones against attacks.

### Baseline features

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
| Cost | **AWS changes the [prices](https://aws.amazon.com/waf/pricing/) on 2027-02-01.** Until then per web ACL, rule and request, and extra for the paid sets, `captcha`, `challenge`, `body_limit_kb` and more than 1500 units. After it per protected resource and request, and extra only for `account_creation`, `account_takeover` and `bot_control` with `TARGETED`. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-24: no argument used here is deprecated in provider 6.75.0. Only the old WAF Classic is shut down; this is the new WAF. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

- `waf`: a load balancer with every kind of own rule, hidden data, a log and alarms.
- `partner_api`: an API behind a proxy that blocks everything except two countries and known partners, and uses the rule group of `waf` again.
- `cloudfront_waf`: a website with a login, bot control only where it is needed, and a larger body.

These cannot be combined: `blocked_countries` and `only_countries`; `scope = "cloudfront"` and `association_arns`; `logs.destination` and `kms_key_arn`; `paths` and `except_paths` of one set; `login.response` and `scope = "regional"`; `block_page.for_default_action` and `default_action = "allow"`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `scope` | `regional` or `cloudfront`. | `string` | `"regional"` | No |
| `association_arns` | Label to the ARN of what is protected. | `map(string)` | `{}` | No |
| `default_action` | `allow` or `block`, when no rule matches. | `string` | `"allow"` | No |
| `managed_rules` | Name of a set to `{ count_only = false, actions = {}, version, paths = [], except_paths = [] }` and its settings. See [the table](#rule-sets-of-aws). | `map(object({...}))` | `common`, `known_bad_inputs`, `ip_reputation` | No |
| `allowed_ips` | Ranges that always get in. | `list(string)` | `[]` | No |
| `blocked_ips` | Ranges that never get in. | `list(string)` | `[]` | No |
| `blocked_countries` | Codes such as `KP`, at most 50. | `set(string)` | `[]` | No |
| `only_countries` | Only these get in, at most 50. | `set(string)` | `[]` | No |
| `rate_limits` | Name to `{ limit, window_seconds = 300, paths = [], action = "block" }`. At most 4. | `map(object({...}))` | `{}` | No |
| `rules` | Name to `{ priority, action = "block", labels = [], insert_headers = {}, conditions }`. See [Own rules](#own-rules). | `map(object({...}))` | `{}` | No |
| `upload_paths` | Paths that take bodies above 8 KB, by how they start, such as `/upload`. Blocked everywhere else. | `list(string)` | `[]` | No |
| `ip_sets` | Key to ranges, for `rules`. | `map(list(string))` | `{}` | No |
| `own_rules_capacity` | Room for your own rules. | `number` | `500` | No |
| `rule_groups` | Label to `{ arn, priority, count_only = false, actions = {} }`. `actions` changes single rules of the group. | `map(object({...}))` | `{}` | No |
| `client_ip_header` | Header with the address of the visitor. | `string` | `null` | No |
| `block_page` | `{ body, status = 403, content_type = "TEXT_HTML", headers = {}, for_default_action = false }` for your own rules, and if you want for `default_action`. | `object({...})` | `null` | No |
| `body_limit_kb` | How much of a body WAF reads: 16, 32, 48 or 64. Paid above 16 until 2027-01-31. A load balancer has 8. | `number` | `16` | No |
| `token_domains` | Domains that share the token of captcha and challenge. | `set(string)` | `[]` | No |
| `token_valid_seconds` | `{ captcha, challenge }`: how long nobody asks the visitor again. `null` is 300, the value of AWS. | `object({...})` | `{}` | No |
| `hidden_data` | Label to `{ field, keys = [], hash = false }`. `field` is `header`, `cookie`, `query_argument`, `query` or `body`. See [Logs and hidden data](#logs-and-hidden-data). | `map(object({...}))` | `{}` | No |
| `captcha_key_domains` | Domains that show the captcha on their own page. | `set(string)` | `[]` | No |
| `logs` | `{ create = false, retention_in_days = 3, destination = { arn }, actions = [], hidden_headers = ["authorization", "cookie"], hide_query = false, hide_path = false, labels = [] }`. | `object({...})` | `{}` | No |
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

`tests/sandbox` has three files. How to run them: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

| File | What it does | Cost |
| --- | --- | --- |
| `integration.tftest.hcl` | A web ACL with own rules, `bot_control` for one path, hidden data and a log, then without the lists in use. A second one blocks by default and takes the rule group of the first | Web ACLs, rules and the paid set `bot_control`, all by the hour while it runs |
| `anti_ddos.tftest.hcl` | `anti_ddos` with the default pattern, own patterns and no challenge | **Paid set** until 2027-01-31, by the hour while it runs |
| `login_sets.tftest.hcl` | `account_takeover` and `account_creation` with answer checks, for CloudFront in `us-east-1` | **Paid sets.** Until 2027-01-31 a monthly fee for each. The price page does not say that a short run costs less, as it does for the other sets |

Without a filter all three run. For one file: `terraform test -verbose -test-directory=tests/sandbox -filter=tests/sandbox/anti_ddos.tftest.hcl`.

- No resource is protected and no request is sent. So it proves that AWS accepts the rules, not that they stop anybody.
- Nothing stays behind.

## AWS References

- How rules work: <https://docs.aws.amazon.com/waf/latest/developerguide/web-acl-processing.html>
- Rate limits: <https://docs.aws.amazon.com/waf/latest/developerguide/waf-rule-statement-type-rate-based.html>
- Units: <https://docs.aws.amazon.com/waf/latest/developerguide/aws-waf-capacity-units.html>
- Logs: <https://docs.aws.amazon.com/waf/latest/developerguide/logging.html>
- Hidden data: <https://docs.aws.amazon.com/waf/latest/developerguide/data-protection-masking.html>
- Headers for your app: <https://docs.aws.amazon.com/waf/latest/developerguide/customizing-the-incoming-request.html>
- Requests without a challenge: <https://docs.aws.amazon.com/waf/latest/APIReference/API_ClientSideAction.html>
- Metrics: <https://docs.aws.amazon.com/waf/latest/developerguide/waf-metrics.html>
