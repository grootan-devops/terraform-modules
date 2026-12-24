# Amazon CloudFront Module

Brings a website, an app or an API close to its visitors, over HTTPS, and keeps copies of files all over the world. One module makes a normal site, or one setup for many customers.

With only the required inputs you get a site for a private S3 bucket: HTTPS only, HTTP/3, security headers, and copies that live as long as the files say.

### Architecture & Managed Resources

```mermaid
flowchart LR
  visitor[Visitor] --> dist["aws_cloudfront_distribution.this"]
  waf[network/waf] -->|web_acl_arn| dist
  cert[security/acm in us-east-1] -->|certificate_arn| dist
  fn["aws_cloudfront_function.this[label]"] --> dist
  kvs["aws_cloudfront_key_value_store.this[label]"] --> fn
  dist -->|s3| oac["aws_cloudfront_origin_access_control.this"] --> bucket[storage/s3/standard]
  dist -->|lambda| url[Function URL]
  dist -->|private| vpc["aws_cloudfront_vpc_origin.this[label]"] --> lb[network/load-balancer]
  dist -->|web| web[Any HTTPS address]
  dist --> logs[module.logs]
  zone[network/route53/zone] -->|domain_name| dist
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_cloudfront_distribution.this` | On | `type = "standard"` |
| `aws_cloudfront_multitenant_distribution.this` | Off | `type = "multi_tenant"` |
| `aws_cloudfront_distribution_tenant.this["<label>"]`, `aws_cloudfront_connection_group.this["<label>"]` | One per entry | `tenants`, `connection_groups` |
| `aws_cloudfront_origin_access_control.this["s3"]`, `["lambda"]` | With such an origin | `origins` |
| `aws_cloudfront_vpc_origin.this["<label>"]` | One per private origin with `arn` | `origins` |
| `aws_lambda_permission.url`, `aws_lambda_permission.invoke` | With `function_arn` | `origins` |
| `aws_cloudfront_cache_policy.this`, `aws_cloudfront_origin_request_policy.this`, `aws_cloudfront_response_headers_policy.this` | One per entry | `cache_policies`, `request_policies`, `response_headers_policies` |
| `aws_cloudfront_function.this`, `aws_cloudfront_key_value_store.this`, `aws_cloudfrontkeyvaluestore_keys_exclusive.this` | One per entry | `functions`, `key_value_stores` |
| `aws_cloudfront_public_key.this`, `aws_cloudfront_key_group.this` | One per entry | `public_keys`, `key_groups` |
| `aws_cloudfront_field_level_encryption_profile.this`, `aws_cloudfront_field_level_encryption_config.this` | One per entry | `field_encryption` |
| `aws_cloudfront_trust_store.this`, `aws_cloudfront_connection_function.this` | Off | `client_certificates`, `connection_function` |
| `aws_cloudfront_anycast_ip_list.this` | Off. **Very expensive** | `static_ips` |
| `aws_cloudfront_continuous_deployment_policy.this` | Off | `rollout` |
| `aws_cloudfront_monitoring_subscription.this` | Off. **Paid** | `extra_metrics` |
| `module.logs`, `aws_cloudwatch_log_delivery_source.this`, `aws_cloudwatch_log_delivery_destination.this`, `aws_cloudwatch_log_delivery.this` | Off | `logs` |
| `aws_cloudfront_realtime_log_config.this`, `module.realtime_role` | One per entry. **Paid** | `realtime_logs` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | Off | `alarms.create` |

#### Origins

| `type` | For | Who else can reach it |
| --- | --- | --- |
| `s3` | A private bucket. Add the statement of the complete example to its policy | Nobody |
| `lambda` | A function URL with `AWS_IAM`. `function_arn` gives this site the right to call it | Nobody |
| `private` | A load balancer or server without a public address. Its security group must let in the CloudFront prefix list | Nobody |
| `web` | Any public HTTPS address, such as an API or another provider | **Everybody who knows the address** |

A bucket with your own KMS key also needs `kms:Decrypt` for `cloudfront.amazonaws.com` in the key policy, limited to the ARN of the site.

#### Rules for addresses

`default_behavior` counts for everything, and `behaviors` for some paths, in their order.

| Field | Ready-made values | Left out |
| --- | --- | --- |
| `cache` | `optimized`, `off`, `origin` | `optimized` for `s3`, `off` for the others |
| `forward` | `everything`, `everything_but_host`, `cors_s3` | Nothing for `s3`, `everything_but_host` for the others |
| `response_headers` | `security`, `cors`, `cors_security`, `none` | `security` |
| `methods` | `read`, `read_options`, `all` | `read` for `s3`, `all` for the others |

Each of the first three also takes a label of your own policies. **`cache` with a page that differs for each person shows it to others:** leave it `off`, or put the cookie into the cache policy.

#### Try a change first

1. Call the module a second time with `staging = true` and the changed settings.
2. Apply. Then set `rollout = { staging_domain_name = module.staging.domain_name, percent = 5 }` in the first call. **AWS refuses `rollout` in the apply that makes the site.**
3. When it works, change the first call too, and remove `rollout`.

It does not work together with HTTP/3: set `http_version = "http2"` in both.

#### Many customers

With `type = "multi_tenant"` all customers share origins and rules, and each has own domains, certificate, countries and web ACL. `{{customer}}` in `path` or `domain_name` of an origin takes the value of `parameters`.
The domains of a tenant point to `routing_endpoints` of its connection group. **Certificates of AWS (`managed_certificate`) need this DNS record first.**

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | `vpc_origin_id` and `vpc_origin_account_id` for a private origin of another account, shared with `security/ram` |
| Create it in another Region | CloudFront is global. **Certificate, web ACL, logs and alarms are always in us-east-1** |
| Copy it to other Regions | Not needed. `origin_groups` answers from a second origin when the first fails |

Simplest is to call the module with a provider in us-east-1. Without `logs` and `alarms` any Region works.

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Remove copies after a release | `aws cloudfront create-invalidation --distribution-id <id> --paths "/*"` in your pipeline | New file names are better |
| Fixed monthly plans of CloudFront | Console | |

Left out because AWS calls it old: origin access identities (`aws_cloudfront_origin_access_identity`), `forwarded_values`, signers by account, logs to a bucket with ACL, and TLS below 1.2.

### Security & Compliance Guardrails

- HTTP is sent to HTTPS, and origins are asked only with TLS 1.2 unless you choose `protocol`.
- Security headers are on for every address.
- Buckets, functions and private origins cannot be reached around the site.
- `field_encryption` hides fields from everything but the app with the private key. Private keys never come into Terraform.
- The scanner rules `AWS-0010` (logs) and `AWS-0011` (web ACL) are skipped: both cost money, and are your choice.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS. `keep_on_destroy = true` only switches the site off. |
| Backup | Nothing to back up: the files are in the origin. |
| Encryption | CloudFront encrypts its copies itself. `kms_key_arn` is for the logs in CloudWatch. |
| Encryption in transit | HTTPS for visitors, TLS 1.2 or newer. |
| Logging | Off. `logs` to CloudWatch for 3 days, or to a bucket. |
| Alarms | Off. See [Alarms](#alarms). |
| IAM | One role for each entry of `realtime_logs`. |
| Public access | **The site is public.** Limit it with `web_acl_arn`, `countries`, `key_groups` or `client_certificates`. |
| High availability | Run by AWS all over the world. `origin_groups` for the origin. |
| Secrets | None. `headers` of an origin are readable in the state: no passwords there. |
| Cost | By traffic and requests: [prices](https://aws.amazon.com/cloudfront/pricing/). `edge_locations = "cheapest"` costs less. |

#### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `server_errors` | 5 percent | Look at the origin: up, reachable, certificate valid |
| `client_errors` | 25 percent | Missing files after a release, a wrong bucket policy, or an attack |
| `function_errors_<label>` | 1 | Test the function with a real request |
| `slow_origin`, with `extra_metrics` | 3 seconds | Look at the load of the origin, or keep more copies |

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

module "site" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/cloudfront?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "site"
  origins = {
    files = { type = "s3", domain_name = "shop-dev-site.s3.eu-west-1.amazonaws.com" }
  }
}
```

### Complete Production Example

An app in a bucket, a private API, a function, a web ACL, own headers, redirects from a table, logs, alarms and DNS.

These cannot be combined: `single_page_app` and pages for 403 or 404; `only` and `except` in `countries`; `staging` and `domain_names` or `rollout`; `multi_tenant` and the inputs that say "only for type standard".

```hcl
provider "aws" {
  region = "eu-west-1"
}

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "site-files"
  encryption  = "aws_key"

  policy_statements = {
    CloudFront = {
      actions           = ["s3:GetObject"]
      resource_suffixes = ["/*"]
      principals        = [{ type = "Service", identifiers = ["cloudfront.amazonaws.com"] }]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceArn", values = [module.site.arn] }]
    }
  }
}

module "certificate" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "site"
  domain_name = "www.example.com"
  zone_id     = "Z0123456789ABCDEFGHIJ"
}

module "kms" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "site"
  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/vendedlogs/cloudfront/shop-prod-*"] }]
    }
  }

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "waf" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/waf?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "site"
  scope       = "cloudfront"
}

module "alerts" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "site-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "site" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/cloudfront?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application     = "shop"
  environment     = "prod"
  name            = "site"
  domain_names    = ["www.example.com"]
  certificate_arn = module.certificate.arn
  web_acl_arn     = module.waf.arn
  single_page_app = true

  origins = {
    files = { type = "s3", domain_name = module.files.bucket_regional_domain_name }
    api   = { type = "private", domain_name = "api.example.com", arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-prod-api/0123456789abcdef" }
    price = { type = "lambda", domain_name = "abcdefghij0123456789.lambda-url.eu-west-1.on.aws", function_arn = "arn:aws:lambda:eu-west-1:111122223333:function:prices" }
  }

  default_behavior = { origin = "files", response_headers = "site", functions = { request = "redirects" } }

  behaviors = [
    { path = "/api/*", origin = "api" },
    { path = "/prices", origin = "price", methods = "read", cache = "short" },
  ]

  cache_policies = {
    short = { default_seconds = 60, max_seconds = 300, query_strings = ["product"] }
  }

  response_headers_policies = {
    site = { content_security_policy = "default-src 'self'", frames = "DENY", hsts_subdomains = true }
  }

  key_value_stores = {
    moved = { comment = "Old address to new address", values = { "/sale" = "/offers" } }
  }

  functions = {
    redirects = {
      key_value_store = "moved"
      code            = <<-JS
        import cf from 'cloudfront';
        const moved = cf.kvs();
        async function handler(event) {
          const request = event.request;
          if (await moved.exists(request.uri)) {
            return { statusCode: 301, headers: { location: { value: await moved.get(request.uri) } } };
          }
          return request;
        }
      JS
    }
  }

  logs        = { create = true, retention_in_days = 3 }
  kms_key_arn = module.kms.arn
  alarms      = { create = true, sns_topic_arn = module.alerts.arn }
}

module "zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "public"
  domain_name = "example.com"
  type        = "public"

  records = {
    www  = { description = "The shop", name = "www", type = "A", alias = { name = module.site.domain_name, zone_id = module.site.hosted_zone_id } }
    www6 = { description = "The shop over IPv6", name = "www", type = "AAAA", alias = { name = module.site.domain_name, zone_id = module.site.hosted_zone_id } }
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
| `type` | `standard` or `multi_tenant`. | `string` | `"standard"` | No |
| `enabled` | `false` switches the site off. | `bool` | `true` | No |
| `comment` | Text in the console. | `string` | `null` | No |
| `domain_names` | Your names for the site. | `list(string)` | `[]` | No |
| `certificate_arn` | Certificate in us-east-1. | `string` | `null` | With `domain_names` |
| `minimum_tls` | `TLSv1.2_2021`, `TLSv1.2_2025` or `TLSv1.3_2025`. | `string` | `"TLSv1.2_2025"` | No |
| `index_file` | File for `/`. | `string` | `null` | No |
| `single_page_app` | Unknown addresses get `index.html`. | `bool` | `false` | No |
| `edge_locations` | `all`, `most` or `cheapest`. | `string` | `"all"` | No |
| `ipv6` | Also answer over IPv6. | `bool` | `true` | No |
| `http_version` | `http2and3`, `http3`, `http2` or `http1.1`. | `string` | `"http2and3"` | No |
| `origins` | Label to `{ type, domain_name, path, function_arn, arn, vpc_origin_id, vpc_origin_account_id, protocol = "https", http_port = 80, https_port = 443, ip_type, headers, client_certificate_arn, read_seconds = 30, keepalive_seconds = 5, complete_seconds, connect_attempts = 3, connect_seconds = 10, shield_region }`. | `map(object({...}))` | `**Required**` | Yes |
| `origin_groups` | Label to `{ first, second, on_status = [500, 502, 503, 504] }`. | `map(object({...}))` | `{}` | No |
| `default_behavior` | `{ origin, methods, cache, forward, response_headers = "security", http = "redirect", compress = true, functions, lambda_functions, key_groups, field_encryption, realtime_logs, grpc = false }`. | `object({...})` | `{}` | No |
| `behaviors` | List of the same, each with `path`. | `list(object({...}))` | `[]` | No |
| `cache_policies` | Label to `{ default_seconds = 86400, min_seconds = 1, max_seconds = 31536000, headers, cookies, except_cookies, query_strings, except_query_strings }`. | `map(object({...}))` | `{}` | No |
| `request_policies` | Label to `{ headers, except_headers, cookies, except_cookies, query_strings, except_query_strings }`. | `map(object({...}))` | `{}` | No |
| `response_headers_policies` | Label to `{ hsts_seconds, hsts_subdomains, hsts_preload, no_sniff, frames, referrer, content_security_policy, cors, add, remove, server_timing_percent }`. | `map(object({...}))` | `{}` | No |
| `functions` | Label to `{ code, comment, key_value_store }`. | `map(object({...}))` | `{}` | No |
| `key_value_stores` | Label to `{ comment, values }`. | `map(object({...}))` | `{}` | No |
| `public_keys` | Label to a public key in PEM. | `map(string)` | `{}` | No |
| `key_groups` | Label to labels of `public_keys`. | `map(list(string))` | `{}` | No |
| `field_encryption` | Label to `{ public_key, fields }`. | `map(object({...}))` | `{}` | No |
| `error_pages` | Status to `{ page, status, cache_seconds = 10 }`. | `map(object({...}))` | `{}` | No |
| `countries` | `{ only }` or `{ except }`. | `object({...})` | `{}` | No |
| `web_acl_arn` | Web ACL with scope `cloudfront`. | `string` | `null` | No |
| `client_certificates` | `{ bucket, key, region = "us-east-1", version, trust_store_id, mode = "required", show_ca_names = false, allow_expired = false }`. | `object({...})` | `null` | No |
| `connection_function` | `{ code, comment, key_value_store }`. | `object({...})` | `null` | No |
| `cache_tag_header` | Header with tags for copies. | `string` | `null` | No |
| `static_ips` | `{ ip_count = 21, id }`. **Very expensive.** | `object({...})` | `null` | No |
| `staging` | This is the test copy of another site. | `bool` | `false` | No |
| `rollout` | `{ staging_domain_name, percent = 5, header, value, sticky_seconds, enabled = true }`. | `object({...})` | `null` | No |
| `tenant_parameters` | Name to `{ required = true, default, description }`. | `map(object({...}))` | `{}` | No |
| `connection_groups` | Label to `{ ipv6 = true, static_ips_id, enabled = true }`. | `map(object({...}))` | `{}` | No |
| `tenants` | Label to `{ domains, certificate_arn, managed_certificate = false, parameters, connection_group, web_acl_arn, without_waf = false, only_countries, enabled = true }`. | `map(object({...}))` | `{}` | No |
| `logs` | `{ create = false, bucket_arn, prefix, format = "json", retention_in_days = 3 }`. | `object({...})` | `{}` | No |
| `encryption` | Of the logs in CloudWatch: `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key in us-east-1 for these logs. | `string` | `null` | With such `logs` |
| `realtime_logs` | Label to `{ stream_arn, sample_percent = 100, fields, kms_key_arn }`. **Paid.** | `map(object({...}))` | `{}` | No |
| `extra_metrics` | More metrics. **Paid.** | `bool` | `false` | No |
| `permissions_boundary_arn` | Limits the roles of the module. | `string` | `null` | No |
| `keep_on_destroy` | Only switch the site off at a destroy. | `bool` | `false` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the distribution. | No |
| `arn` | ARN of the distribution. | No |
| `domain_name` | Name of AWS, for the DNS record. | No |
| `hosted_zone_id` | Zone ID of CloudFront, for the DNS record. | No |
| `routing_endpoints` | Connection group to the name for DNS. | No |
| `tenant_ids` | Tenant to ID. | No |
| `static_ips` | Fixed addresses. | No |
| `static_ips_id` | ID of the list. Null without one. | No |
| `function_arns` | Label to ARN. | No |
| `key_value_store_arns` | Label to ARN. | No |
| `public_key_ids` | Label to ID, to sign links. | No |
| `vpc_origin_ids` | Label to ID. | No |
| `log_group_name` | Null without logs in CloudWatch. | No |
| `alarm_arns` | Alarm key to ARN. | No |
