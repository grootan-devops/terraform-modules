# AWS Application Load Balancer Module

Creates one Application Load Balancer (ALB) with its security group, target groups, static target
registrations, HTTP and HTTPS listeners, listener certificates, listener rules, the invoke
permission for Lambda targets and optional CloudWatch alarms. Network Load Balancers and Gateway
Load Balancers are separate modules (`network/nlb`, `network/gwlb`), because the provider silently
drops arguments that do not match the load balancer type.

### Architecture & Managed Resources

| Resource | Owned or referenced | Created when |
| --- | --- | --- |
| `aws_lb` (type `application`) | Owned | Always |
| `aws_security_group` and `aws_vpc_security_group_ingress_rule` / `_egress_rule` (one resource per rule, no inline rules) | Owned | `security_group.create = true` (default) |
| `aws_lb_target_group` | Owned | One per `target_groups` key |
| `aws_lb_target_group_attachment` | Owned | One per `target_groups.<key>.targets` key |
| `aws_lambda_permission` (principal `elasticloadbalancing.amazonaws.com`) | Owned | One per Lambda target, created before its attachment |
| `aws_lb_listener` | Owned | One per `listeners` key |
| `aws_lb_listener_certificate` | Owned | One per `listeners.<key>.additional_certificate_arns` key |
| `aws_lb_listener_rule` | Owned | One per `listeners.<key>.rules` key |
| CloudWatch metric alarms through `observability/cloudwatch/alarm` | Owned (child module) | `alarms.create = true` |
| VPC, subnets | Referenced (`network`) | Inputs from `network/vpc` |
| Existing security groups | Referenced (`security_group.existing_ids`) | Optional |
| ACM certificates | Referenced (`certificate_arn`, `additional_certificate_arns`) | From `security/acm` |
| S3 log bucket, its encryption and its policy | Referenced (`access_logs.bucket` and the other log objects) | Caller-owned, see Log bucket |
| Trust stores (mTLS) | Referenced (`mutual_authentication.trust_store_arn`) | Caller-owned |
| Cognito user pool, client and domain | Referenced (`authenticate_cognito`) | From `security/cognito` |
| Lambda functions, EC2 instances, IP targets | Referenced (`targets`) | Caller-owned |
| WAF association, Route 53 records, CloudFront, Global Accelerator, Shield | Not created | Consumers use `arn`, `dns_name`, `zone_id` |

Integrations:

- `network/vpc`: `network.vpc_id` and `network.subnet_ids`.
- `security/acm`: its `arn` output goes to `listeners.<key>.certificate_arn` or `additional_certificate_arns`.
- ECS services and EC2 Auto Scaling groups consume `target_group_arns` and add an ingress rule on
  their own security group that references `security_group_id`.
- WAF, Shield, CloudFront, Global Accelerator and Route 53 consume `arn`, `dns_name` and `zone_id`.
- Lambda targets: the module writes `aws_lambda_permission` with action `lambda:InvokeFunction`,
  `source_arn` = the target group ARN and `source_account` = the caller's account. When the target
  ARN carries an alias or version, the permission is granted on that qualifier.

High availability: an ALB is always multi-AZ. The module requires at least two subnets in
different Availability Zones, each `/27` or larger with at least 8 free addresses
([subnets](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-subnets.html)).
Cross-zone load balancing is always on for an ALB; `target_groups.<key>.load_balancing_cross_zone_enabled`
can turn it off per target group. Zonal shift is off by default (`load_balancer.zonal_shift_enabled`,
[zonal shift](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/zonal-shift.html)).
Health checks use the defaults on the AWS
[target group health checks](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/target-group-health-checks.html)
page: interval 30 s and timeout 5 s for instance and ip targets, 35 s and 30 s for Lambda, healthy
threshold 5, unhealthy threshold 2, matcher `200` (`12` for gRPC), path `/` (`/AWS.ALB/healthcheck`
for gRPC). The CreateTargetGroup API reference gives different defaults (timeout 6 s for HTTP and
10 s for HTTPS target groups, unhealthy threshold 5 for Lambda). The module sets every value
explicitly, so AWS never applies a default of its own. The health-check protocol defaults to the
target group's protocol here (an HTTPS group is checked over HTTPS); the AWS default is HTTP.
Lambda health checks are off unless `health_check.enabled = true`.

### Security & Compliance Guardrails

- Internal by default (`network.internet_facing = false`). Ingress from `0.0.0.0/0` or `::/0`
  fails validation unless `internet_facing = true`.
- The module's security group starts with no rules (default-deny). Add egress to the target port
  and the health-check port, and ingress from the clients. Rules are TCP only. The VPC default
  security group is never accepted in `existing_ids`.
- HTTPS listeners default to `ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09` instead of the provider
  default `ELBSecurityPolicy-2016-08`. `ssl_policy` accepts only policies whose name starts with
  `ELBSecurityPolicy-TLS13-1-2-` or `ELBSecurityPolicy-TLS13-1-3-`, except the backend-only
  `ELBSecurityPolicy-TLS13-1-2-CNSA2-INTEROP3-FIPS-PQ-2026-07`
  ([security policies](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/describe-ssl-policies.html)).
  No TLS 1.0 or 1.1 policy can be selected.
- HTTP listeners can only redirect (for example to HTTPS) or return a fixed response; they cannot
  forward or authenticate.
- `drop_invalid_header_fields = true`, `desync_mitigation_mode = defensive`, `waf_fail_open = false`
  by default ([attributes](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/edit-load-balancer-attributes.html)).
- Access logs are on by default. The module never creates the log bucket.
- Deletion protection is on by default (`load_balancer.deletion_protection`). It is a caller input,
  not derived from `environment`.
- Certificates must be ACM certificates in the load balancer's account and Region (checked at plan
  time when the ARN is known).
- Mutual TLS: `verify` mode needs a trust store ARN; at most 2 listeners per load balancer may use it
  ([mutual authentication](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/mutual-authentication.html)).
- Authentication: Cognito only, on HTTPS listeners
  ([authenticate users](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/listener-authenticate-users.html)).
  OIDC is not exposed, because `authenticate_oidc.client_secret` has no write-only argument and
  would be stored in state.
- The Lambda invoke permission is scoped with `aws:SourceArn` (target group) and
  `aws:SourceAccount`, as the AWS Lambda-target guide recommends
  ([Lambda targets](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/lambda-functions.html)).
- Security guidance: [Security in Elastic Load Balancing](https://docs.aws.amazon.com/elasticloadbalancing/latest/userguide/security.html).

KMS: none of the resources in this module accepts a KMS key, so the module has no `kms_key_arn`
input, no inline key check and no `kms_key_arn` output (standard 03 section 3.3). There are no
caller key policy statements. Encryption at rest of the log bucket is the bucket owner's concern;
ALB logs require SSE-S3 (see Log bucket).

IAM: the module creates no IAM role and no identity policy. The only resource policy it writes is
the Lambda invoke permission above.

Backup: exempt. Elastic Load Balancing is not a resource type supported by AWS Backup
([feature availability](https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html)),
and the load balancer holds no data: recovery is re-applying this configuration. Recreating the
load balancer changes `dns_name`; see Replacement triggers.

Secrets: no input is a secret.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| hashicorp/aws | >= 6.75.0 |

Validated against `hashicorp/aws` 6.75.0 with Terraform 1.16.0 (unit tests with a mocked provider;
no apply against AWS).

| Child module | Source |
| --- | --- |
| alarms | `../../observability/cloudwatch/alarm` |

## Usage Examples

### Minimal Working Example

```hcl
module "alb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/alb?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "api"

  network = {
    vpc_id     = "vpc-0123456789abcdef0"
    subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  }

  access_logs = {
    bucket = "shop-dev-alb-logs"
  }
}
```

This creates an internal load balancer with access logs and an empty (deny-all) security group,
ready for listeners and target groups. See `examples/minimal`.

### Complete Production Example

```hcl
module "alb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/alb?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "web"

  network = {
    vpc_id          = module.vpc.id
    subnet_ids      = module.vpc.public_subnet_ids
    internet_facing = true
  }

  security_group = {
    ingress = {
      https = { from_port = 443, to_port = 443, cidr_ipv4 = "0.0.0.0/0" }
      http  = { from_port = 80, to_port = 80, cidr_ipv4 = "0.0.0.0/0" }
    }
    egress = {
      targets = { from_port = 8080, to_port = 8080, cidr_ipv4 = "10.0.0.0/16" }
    }
  }

  access_logs = {
    bucket = "shop-prod-alb-logs"
    prefix = "web"
  }

  target_groups = {
    app = {
      target_type  = "ip"
      protocol     = "HTTP"
      port         = 8080
      health_check = { path = "/healthz" }
    }
    reports = {
      target_type = "lambda"
      targets = {
        live = { target_id = "arn:aws:lambda:eu-west-1:111122223333:function:shop-reports:live" }
      }
    }
  }

  listeners = {
    http = {
      port           = 80
      protocol       = "HTTP"
      default_action = { redirect = { protocol = "HTTPS", port = "443" } }
    }
    https = {
      port            = 443
      protocol        = "HTTPS"
      certificate_arn = module.certificate.arn
      default_action  = { forward = { target_groups = { app = {} } } }
      rules = {
        admin = {
          priority   = 10
          conditions = { path_pattern = { values = ["/admin/*"] } }
          action = {
            authenticate_cognito = {
              user_pool_arn       = module.cognito.arn
              user_pool_client_id = module.cognito.client_ids["admin"]
              user_pool_domain    = "auth.shop.example.com"
            }
            forward = { target_groups = { app = {} } }
          }
        }
        reports = {
          priority   = 20
          conditions = { path_pattern = { values = ["/reports/*"] } }
          action     = { forward = { target_groups = { reports = {} } } }
        }
      }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
  }
}
```

See `examples/complete` for the full file. When the log bucket's policy is created in the same
stack, add `depends_on = [aws_s3_bucket_policy.logs]` to the module call: enabling logs fails with
`AccessDenied` if the policy is not in place yet. In that case write the policy statement in the
stack itself (same principal, action and resource as below). Do not build that policy from this
module's `access_logs_bucket_policy_statement_json` output: a policy that reads the output while
the module call depends on the policy is a dependency cycle (Terraform 1.16.0 reports
`Error: Cycle`). Use the output when the bucket and its policy are applied before the load
balancer, for example in a separate stack, as `tests/sandbox/integration.tftest.hcl` does.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name; first part of every name. `^[a-zA-Z0-9][a-zA-Z0-9-]*[a-zA-Z0-9]$`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Name within the application. Same pattern as `application`. | `string` | **Required** | Yes |
| `network` | `vpc_id`, `subnet_ids` (at least 2, one per AZ, each in `vpc_id`, `/27` or larger, at least 8 free addresses), `internet_facing` (`false`), `ip_address_type` (`ipv4`, `dualstack`, `dualstack-without-public-ipv4`; dualstack needs IPv6 subnets). | `object({...})` | **Required** | Yes |
| `access_logs` | `enabled` (`true`), `bucket`, `prefix`. `enabled` needs `bucket`; `prefix` must not contain `AWSLogs`. SSE-S3 bucket only. | `object({...})` | **Required** | Yes |
| `tags` | Caller tags, at most 46, no `aws:` prefix. Mandatory tags win. | `map(string)` | `{}` | No |
| `security_group` | `create` (`true`), `existing_ids` (`[]`), `ingress` and `egress` maps of `{ from_port, to_port, description, cidr_ipv4 \| cidr_ipv6 \| prefix_list_id \| referenced_security_group_id }` (TCP; exactly one source; rules only with `create = true`). At least 1 and at most 5 groups. With `create = true` the group is named `<rendered>-alb` with description `Application Load Balancer <rendered>`; each must be at most 255 characters ([CreateSecurityGroup](https://docs.aws.amazon.com/AWSEC2/latest/APIReference/API_CreateSecurityGroup.html)), so the rendered name may have at most 229 characters. | `object({...})` | `{}` | No |
| `load_balancer` | `deletion_protection` (`true`), `idle_timeout` (`60`, 1 to 4000), `client_keep_alive` (`3600`, 60 to 604800), `drop_invalid_header_fields` (`true`), `desync_mitigation_mode` (`defensive`), `http2_enabled` (`true`), `xff_header_processing_mode` (`append`), `xff_client_port_enabled` (`false`), `preserve_host_header` (`false`), `tls_version_and_cipher_suite_headers_enabled` (`false`), `waf_fail_open` (`false`), `zonal_shift_enabled` (`false`). | `object({...})` | `{}` | No |
| `connection_logs` | `enabled` (`false`), `bucket`, `prefix`. Same rules as `access_logs`. | `object({...})` | `{}` | No |
| `health_check_logs` | `enabled` (`false`), `bucket`, `prefix`. Same rules as `access_logs`. | `object({...})` | `{}` | No |
| `target_groups` | Map keyed `^[a-z][a-z0-9_]{0,30}$`, at most 100. See Target group fields. | `map(object({...}))` | `{}` | No |
| `listeners` | Map keyed `^[a-z][a-z0-9_]{0,30}$`. See Listener fields. | `map(object({...}))` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (`null`), `disabled` (`[]`), `thresholds` (`{}`). Unknown keys fail. | `object({...})` | `{}` | No |

### Target group fields

| Field | Default | Rules |
| --- | --- | --- |
| `target_type` | required | `instance`, `ip` or `lambda` (`alb` rejected) |
| `protocol`, `port` | none | Required for `instance` and `ip` (`HTTP` or `HTTPS`, 1 to 65535; no default backend protocol); forbidden for `lambda` |
| `protocol_version` | `HTTP1` | `HTTP1`, `HTTP2`, `GRPC`; not for `lambda`; `GRPC` only behind HTTPS listeners |
| `ip_address_type` | `ipv4` for `ip` | Only with `target_type = ip`; `ipv6` needs a dualstack load balancer |
| `deregistration_delay` | `300` | 0 to 3600 |
| `slow_start` | `0` | 0 or 30 to 900 |
| `load_balancing_algorithm_type` | `round_robin` | `round_robin`, `least_outstanding_requests`, `weighted_random` |
| `load_balancing_anomaly_mitigation` | `off` | `on` only with `weighted_random` |
| `load_balancing_cross_zone_enabled` | `use_load_balancer_configuration` | `"true"`, `"false"`, `use_load_balancer_configuration` |
| `lambda_multi_value_headers_enabled` | `false` | Lambda only |
| `health_check` | see High availability | `protocol` `HTTP` or `HTTPS` (no TCP; defaults to the group's `protocol`, AWS default `HTTP`), `port` `traffic-port` or 1 to 65535, `interval` 5 to 300, `timeout` 2 to 120, thresholds 2 to 10, `matcher` codes or ranges (comma-separated) from 200 to 499 for `HTTP1` and `HTTP2` (and Lambda) groups and from 0 to 99 for `GRPC`; `enabled = false` only for `lambda`; Lambda takes no `protocol` or `port` |
| `stickiness` | off | `lb_cookie` (no `cookie_name`) or `app_cookie` with a `cookie_name` not starting with `AWSALB`, `AWSALBAPP`, `AWSALBTG`; `cookie_duration` 1 to 604800 (`86400`); not for `lambda` |
| `target_group_health` | off | `dns_failover` and `unhealthy_state_routing` thresholds |
| `targets` | `{}` | Keyed; `target_id` is an instance ID (`instance`), an IP address (`ip`) or a Lambda function ARN with optional alias or version (`lambda`, at most one); `port` only for `instance` and `ip`; `availability_zone` only for `ip` |

### Listener fields

| Field | Default | Rules |
| --- | --- | --- |
| `port`, `protocol` | required | `HTTP` or `HTTPS`; port 1 to 65535, unique |
| `certificate_arn` | none | Required for HTTPS, forbidden for HTTP; ACM, same account and Region |
| `additional_certificate_arns` | `{}` | Map of key to ACM ARN; HTTPS only; at most 25 per load balancer |
| `ssl_policy` | `ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09` | HTTPS only; allowlist above |
| `mutual_authentication` | none | `mode` `off`, `passthrough`, `verify`; `trust_store_arn` only and always with `verify`; `advertise_trust_store_ca_names` (`on`/`off`) and `ignore_client_certificate_expiry` only with `verify`; HTTPS only |
| `response_headers` | provider defaults | HSTS, CSP, `X-Content-Type-Options` (`nosniff`), `X-Frame-Options`, CORS headers, `server_enabled` |
| `request_header_names` | provider defaults | Renames of the `X-Amzn-Mtls-*` and `X-Amzn-Tls-*` headers; HTTPS only |
| `default_action` | required | One action (see Actions) |
| `rules` | `{}` | Keyed; `priority` (required, 1 to 50000, unique per listener), `conditions`, `action`, `transforms` (`host_header_rewrite`, `url_rewrite`) |

Actions: exactly one of `forward` (`target_groups` = 1 to 5 keys of this module's
`target_groups` with `weight` 0 to 999, default 1; optional `stickiness_duration` 1 to 604800),
`redirect` (`status_code` `HTTP_301` default or `HTTP_302`, `protocol`, `host`, `port`, `path`,
`query`) or `fixed_response` (`content_type`, `status_code` 2XX/4XX/5XX, `message_body` up to 1024
characters). `authenticate_cognito` may precede it on HTTPS listeners (`on_unauthenticated_request`
`authenticate`, `scope` `openid`, `session_cookie_name` `AWSELBAuthSessionCookie`,
`session_timeout` 604800, at most 10 `authentication_request_extra_params`).

Conditions: `host_header` and `path_pattern` (`values` or `regex_values`), `http_headers` (list of
`name` with `values` or `regex_values`), `http_request_method`, `query_strings` (list of `key` and
`value`; one condition, any pair matches), `source_ip`. At least one condition per rule and at most
5 condition values per rule in total (AWS limit, not adjustable).

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Load balancer ID (same as `arn`). | No |
| `arn` | Load balancer ARN. | No |
| `name` | Load balancer name (truncated with a hash when longer than 32). | No |
| `dns_name` | DNS name. | No |
| `endpoint` | Same value as `dns_name`. | No |
| `zone_id` | Canonical hosted zone ID for alias records. | No |
| `arn_suffix` | `app/<name>/<id>`, the `LoadBalancer` metric dimension. | No |
| `security_group_id` | Created security group ID, or `null` when `security_group.create = false`. | No |
| `target_group_arns` | Map of target group key to ARN. | No |
| `target_group_arn_suffixes` | Map of target group key to ARN suffix (`TargetGroup` dimension). | No |
| `listener_arns` | Map of listener key to ARN. | No |
| `listener_rule_arns` | Map of `<listener>/<rule>` to ARN. | No |
| `access_logs_bucket_policy_statement_json` | Bucket policy document for log delivery; `null` when access logs are off. | No |
| `alarm_arns` | Map of alarm key to ARN; empty when alarms are off. | No |

There is no `kms_key_arn` output (no KMS input), no `role_arn` (no role) and no `backup_plan_arn`
(backup exempt).

## Log bucket

The module never creates the bucket ([access logs](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/enable-access-logging.html),
[connection logs](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/enable-connection-logging.html),
[health check logs](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/enable-health-check-logging.html)).
The caller owns a bucket that:

- is in the same Region as the load balancer (it may be in another account);
- uses **SSE-S3** (Amazon S3 managed keys) as default encryption. ALB logs do not support SSE-KMS.
  The module does not check this (see the bucket checks below). A `storage/s3/standard` bucket (KMS only)
  cannot be the log target. The SSE-S3 log bucket is pending owner decision on spec O2 (SSE-S3 log
  bucket): it conflicts with the KMS rule of standard 03 section 3.3 and no owner answer is
  recorded. The owner should also weigh O2 option b, CloudWatch Logs vended-log delivery, which
  supports KMS; its support for Elastic Load Balancing logs is not confirmed in the provider 6.75.0
  documentation;
- has a policy statement that allows `logdelivery.elasticloadbalancing.amazonaws.com` to
  `s3:PutObject` on `arn:<partition>:s3:::<bucket>/<prefix>/AWSLogs/<account>/*`.
  `access_logs_bucket_policy_statement_json` contains that statement for the access-log path and
  for connection and health-check logs that use the same bucket. For a different bucket, write the
  same statement with that bucket and prefix.

If the bucket policy or encryption is wrong, enabling logs fails at apply with `AccessDenied`.

Bucket checks: the module does not read the bucket. Provider 6.75.0 has `data.aws_s3_bucket`
(with `region` and `bucket_region`) and `data.aws_s3_bucket_policy`, so a Region and policy check
is possible in principle; no 6.75.0 data source exposes the bucket's default encryption. The real
limit is permission: reading the bucket needs S3 read access to it, which the stack's role usually
lacks when the bucket is in another account (for example a central log account), so such a check
would fail plans that are otherwise valid. Whether to add a same-account check is open (spec O3).

## Alarms

Off by default. Namespace `AWS/ApplicationELB`, period 60 s, 3 of 5 datapoints, missing data
`notBreaching`. Dimensions are `LoadBalancer` = `arn_suffix`, plus `TargetGroup` = the target
group's ARN suffix for per-group keys. Thresholds are module defaults, not AWS guidance; override
them with `alarms.thresholds`. Metrics:
[CloudWatch metrics](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-cloudwatch-metrics.html).

| Key | Metric | Statistic | Condition | When |
| --- | --- | --- | --- | --- |
| `elb_5xx` | `HTTPCode_ELB_5XX_Count` | Sum | >= 10 | Always |
| `target_5xx` | `HTTPCode_Target_5XX_Count` | Sum | >= 20 | Always |
| `rejected_connections` | `RejectedConnectionCount` | Sum | >= 1 | Always |
| `target_connection_errors` | `TargetConnectionErrorCount` | Sum | >= 10 | Always |
| `auth_errors` | `ELBAuthError` | Sum | >= 1 | A listener or rule uses `authenticate_cognito` |
| `unhealthy_hosts__<tg>` | `UnHealthyHostCount` | Maximum | >= 1 | Target group with health checks on |
| `target_response_time__<tg>` | `TargetResponseTime` | p95 | > 5 (seconds) | Every target group |
| `lambda_user_errors__<tg>` | `LambdaUserError` | Sum | >= 1 | Lambda target groups |
| `lambda_internal_errors__<tg>` | `LambdaInternalError` | Sum | >= 1 | Lambda target groups |

Not alarmed on purpose: `ClientTLSNegotiationErrorCount` (scanner noise), `ConsumedLCUs` (a cost
metric). Listeners, rules, certificates, security groups and attachments have no metrics of their
own. Each alarm's description says what to check when it fires.

## Replacement triggers

- Load balancer: `name` (from `application`, `environment`, `name`), `internal`
  (`network.internet_facing`) and the type force a new load balancer with a new `dns_name`, which
  breaks Route 53 records, CloudFront origins and WAF associations until they are updated. With
  deletion protection on, such a plan fails at apply: set `load_balancer.deletion_protection = false`,
  apply, then make the change. The same two steps are needed to destroy the module.
- Target groups: `name`, `port`, `protocol`, `protocol_version`, `target_type`, `ip_address_type`
  and `vpc_id` force a new group. Target group names are always
  `<first 27 characters of <rendered>-<key>>-<4-character MD5>`, and the hash covers those
  attributes, so the replacement is created before the old group is destroyed
  (`create_before_destroy`) without a name clash. This always-on hash differs from the
  "truncate only when longer than 32" rule in standard 12, which applies unchanged to the load
  balancer name.
- Listener rules keep their priorities, which are required inputs, so rules do not reorder.

## Quotas and failure modes

[Quotas](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-limits.html)
checked at plan time (not adjustable or per load balancer): 5 target groups per forward action,
1 Lambda target per target group, 2 mTLS `verify` listeners per load balancer, 5 condition values
per rule, 100 target groups per load balancer, 25 additional certificates per load balancer
(adjustable, but checked at the default), 5 security groups per load balancer.

Not checked (account or adjustable quotas): 50 load balancers per Region, 50 listeners and 100
rules per load balancer, 1,000 targets per load balancer or target group, 3,000 target groups per
Region, 20 trust stores per account.

| Failure | Effect | Alarm | Operator action |
| --- | --- | --- | --- |
| No healthy target | 503 from the load balancer | `elb_5xx`, `unhealthy_hosts__<tg>` | Check target health, security group rules and the health-check path |
| Security group blocks targets | Connection errors, unhealthy targets | `target_connection_errors`, `unhealthy_hosts__<tg>` | Add egress on this group and ingress on the target group's security group |
| Application errors | 5XX from targets | `target_5xx` | Check the application and recent deployments |
| Slow targets | Latency | `target_response_time__<tg>` | Scale or fix the targets |
| Lambda permission or payload error | 502 | `lambda_user_errors__<tg>` | Check the function, its response format and size |
| IdP unreachable | Authentication fails | `auth_errors` | Check Cognito settings and egress to the IdP |
| Log bucket policy or encryption wrong | Apply fails with `AccessDenied` | none | Fix the bucket policy (SSE-S3 only) and apply again |

## Arguments not exposed

| Argument | Reason |
| --- | --- |
| `aws_lb.region`, `*.region` | No region input (standard 06); the stack's provider sets the Region |
| `aws_lb.name_prefix`, `aws_lb_target_group.name_prefix` | Names are deterministic (standard 12) |
| `aws_lb.subnet_mapping` | `subnets` covers ALB; mappings serve NLB Elastic IPs and fixed private addresses |
| `aws_lb.customer_owned_ipv4_pool` | Outposts are out of scope |
| `aws_lb.ipam_pools` | IPAM pools are out of scope for this module |
| `aws_lb.minimum_load_balancer_capacity` | Reserved capacity (LCU reservation) is a paid option; not exposed by owner rule |
| `aws_lb.enable_cross_zone_load_balancing` | Always on for ALB; per target group setting exposed instead |
| `aws_lb.dns_record_client_routing_policy`, `enforce_security_group_inbound_rules_on_private_link_traffic`, `secondary_ips_auto_assigned_per_subnet`, `enable_prefix_for_ipv6_source_nat` | Network Load Balancer only |
| `aws_lb_listener.alpn_policy`, `tcp_idle_timeout_seconds` | NLB or GWLB only |
| `authenticate_oidc` | Client secret would be stored in state (no write-only argument) |
| `jwt_validation` action | Not in the module spec; not exposed |
| `aws_lb_target_group.target_control_port` | Target optimizer not used |
| `connection_termination`, `preserve_client_ip`, `proxy_protocol_v2`, `target_failover`, `target_health_state` | NLB or GWLB only |
| `aws_lb_listener_rule.condition.source_ip.ip_address_type` | NLB only |
| `aws_security_group` inline `ingress` and `egress` | Separate rule resources only |
| `aws_security_group.name_prefix` | Names are deterministic (standard 12) |
| `aws_security_group.revoke_rules_on_delete` | Provider default (`false`); the module's group has only the module's own rules, and groups that reference it are owned elsewhere |
| `aws_lb_target_group_attachment.quic_server_id` | QUIC targets belong to Network Load Balancers; not an ALB argument |
| `aws_lb_listener.default_action.target_group_arn`, `aws_lb_listener_rule.action.target_group_arn` | Shorthand for a single-group forward; the module always writes the `forward` block, which covers one to five groups with weights and stickiness |
| `aws_lambda_permission.statement_id_prefix` | The module sets a deterministic `statement_id` |
| `aws_lambda_permission.event_source_token`, `function_url_auth_type`, `invoked_via_function_url`, `principal_org_id` | Not used for load balancer invocation |
| `timeouts` | Provider defaults |

## Known caveats

- Checks on subnets, existing security groups and certificate Region read data sources or ARNs.
  When the values are unknown at plan (resources created in the same stack), the checks run at
  apply.
- The module does not verify the log bucket's encryption, policy or Region (see Log bucket), or
  that a Lambda function's alias exists.
- A `GRPC` target group behind an HTTP listener is rejected by the HTTP-forward rule (HTTP
  listeners cannot forward at all); there is no separate GRPC rule.
- Internal load balancers with `dualstack`: the provider documentation says internal load
  balancers use `ipv4` only; the module does not reject `dualstack` on an internal load balancer
  because the AWS pages were not confirmed.
