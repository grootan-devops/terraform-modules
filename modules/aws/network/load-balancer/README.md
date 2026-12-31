# AWS Load Balancer Module

One module for every load balancer of AWS. `type` says which one: `application` for websites and APIs, `network` for databases and other TCP or UDP, `gateway` for firewall appliances. It also makes target groups
without a load balancer.

You give a type, subnets, a security group, target groups and listeners. The load balancer is private, protected from deletion, speaks only TLS 1.2 and newer, and sends visitors from HTTP to HTTPS.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | One for several apps of an environment, with a rule for each name or path |
| Price while idle | Each load balancer by the hour, also its public IPv4 addresses, `reserved_capacity_units` and `trust_stores` |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `vpc_id` | `network/vpc` `id` | Network of the target groups |
| `subnet_ids` | `network/vpc` `subnet_ids` | The tier `public` for users from the internet, else a private tier |
| `security_group_ids` | `network/security-group` `id` | Who may reach it |
| `certificate_arn` | `security/acm` `arn` | HTTPS |
| `target_groups[*].targets[*].id` | `compute/ec2` `id`, `compute/lambda` `alias_arn` | Only for servers and functions. ECS and EKS register their own |
| `logs.access.bucket` | `storage/s3/standard` `ready` | A log of each request |
| `trust_stores[*].bucket` | `storage/s3/standard` `name` | Certificates of clients, for mutual TLS |
| `listeners[*].more_certificate_arns` | `security/acm` `arn` | More domains on one address |
| `listeners[*].login.user_pool_arn` | `security/cognito` `arn` | Only users who are logged in reach the app |
| `listeners[*].login.client_id` | `security/cognito` `client_ids` | The app in this user pool |
| `listeners[*].login.domain` | `security/cognito` `sign_in_domain` | Where the login page is |
| `listeners[*].jwt.issuer` | `security/cognito` `issuer_url` | Checks the token of each request to an API |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

| Output | Goes to |
| --- | --- |
| `alarm_arns` | `network/arc` `zonal_autoshift[*].outcome_alarm_arns` |
| `arn` | 12 inputs of other modules, such as `compute/ec2` `scaling.requests.load_balancer_arn`, `compute/ecs` `services[*].scaling.requests.load_balancer_arn`, `integration/api-gateway/rest` `routes[*].http.load_balancer_arn`, `network/arc` `zonal_autoshift[*].resource_arn`, `network/cloudfront` `origins[*].arn`, `network/global-accelerator` `listeners[*].endpoint_groups[*].endpoints[*].id`, `network/traffic-mirror` `targets[*].network_load_balancer_arn`, `network/vpc-endpoint-service` `gateway_load_balancer_arns[*]`. All are in `catalog.json` |
| `dns_name` | `network/route53/zone` `records[*].alias.name` |
| `global_accelerator_attachment_arn` | `network/global-accelerator` `listeners[*].endpoint_groups[*].endpoints[*].attachment_arn` |
| `listener_arns` | `integration/api-gateway/http` `routes[*].private.arn` |
| `listener_rule_arns` | `compute/ecs` `services[*].load_balancers[*].release.listener_rule_arn` |
| `target_group_arns` | `compute/ec2` `target_group_arns`, `compute/ecs` `services[*].load_balancers[*].target_group_arn` |
| `zone_id` | `network/route53/zone` `records[*].alias.zone_id` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `deletion_protection` | `false` | `true` | `true` | `true` |
| `alarms.create` | `false` | `true` | `true` | `true` |

TLS policy, HTTPS redirect and the dropping of wrong headers are the same in every environment.

## Architecture & Managed Resources

```mermaid
flowchart LR
  vpc[network/vpc] -->|subnet_ids, vpc_id| lb["aws_lb.this"]
  sg[network/security-group] -->|security_group_ids| lb
  cert[security/acm] -->|certificate_arn| listener["aws_lb_listener.this[key]"]
  lb --> listener
  listener --> rule["aws_lb_listener_rule.this[listener/rule]"]
  listener -->|forward_to| group["aws_lb_target_group.this[key]"]
  rule -->|forward_to| group
  group -->|target_group_arns| apps[compute/ecs, compute/ec2, EKS]
  rule -->|listener_rule_arns| apps
  lb -->|dns_name, zone_id| dns[network/route53/zone]
  lb -->|arn| more[network/waf, network/arc, network/global-accelerator, network/vpc-endpoint-service]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_lb.this` | Once | `type`. Not with `create_load_balancer = false` |
| `aws_lb_target_group.this["<key>"]` | One per entry | `target_groups` |
| `aws_lb_target_group_attachment.this["<group>/<label>"]` | One per target | `target_groups[*].targets` |
| `aws_lambda_permission.this` | One per function | `target_type = "lambda"` |
| `aws_lb_listener.this["<key>"]`, `aws_lb_listener_certificate.this` | One per entry | `listeners` |
| `aws_lb_listener.redirect_http` | With an HTTPS listener | `redirect_http` |
| `aws_lb_listener_rule.this["<listener>/<rule>"]` | One per entry | `listeners[*].rules` |
| `aws_lb_listener_rule.ecs_release["<listener>/<rule>"]`, `aws_lb_listener.ecs_release["<key>"]` | In place of the two above | `ecs_release = true` |
| `aws_lb_trust_store.this`, `aws_lb_trust_store_revocation.this` | One per entry | `trust_stores` |
| `aws_globalaccelerator_cross_account_attachment.this[0]` | Off | `global_accelerator_account_ids` |
| Alarms, by [`alarm`](../../observability/cloudwatch/alarm/README.md) | Off | `alarms` |

### Which type

| | `application` | `network` | `gateway` |
| --- | --- | --- | --- |
| For | HTTP, HTTPS, gRPC, WebSocket | TCP, TLS, UDP, QUIC | Firewall appliances (GENEVE) |
| Choose by host, path, header | Yes | No | No |
| Fixed addresses | No. Use `network/global-accelerator` | `fixed_addresses` | No |
| Login, `network/waf` | Yes | No | No |
| `security_group_ids` | Needed | **Give one at the start:** AWS cannot add the first one later | None |
| Targets | `ip`, `instance`, `lambda` | `ip`, `instance`, `alb` | `ip`, `instance` |
| Traffic between zones | Always | `cross_zone`, off | `cross_zone`, off |

An input that does not fit the type stops the plan and says so.

### Target groups

| Field | Default | Meaning |
| --- | --- | --- |
| `target_type` | `ip` | `ip` for ECS and EKS, `instance`, `lambda`, or `alb` behind a network load balancer |
| `port`, `protocol` | `HTTP` or `TCP` | Where the app listens |
| `ip_type` | `ipv4` | `ipv6` for `ip`, and for `instance` when each instance has a primary IPv6 address. The load balancer needs a dualstack `ip_type` |
| `targets` | - | `{ <label> = { id, port, zone } }`. **Leave it out for ECS, EKS and `compute/ec2`:** they register themselves |
| `health_path` | `/` | Path of the health check |
| `health_check` | - | `protocol`, `port`, `status_codes`, `interval_seconds`, `timeout_seconds`, `healthy_threshold = 5`, `unhealthy_threshold = 2`, `enabled` |
| `draining_seconds` | `300` | Time for open requests when a target goes |
| `sticky` | - | `{}` keeps a visitor on one target. `seconds`, or `cookie_name` of your app |
| `minimum_healthy` | - | When a zone or group counts as broken: `dns_count`, `dns_percent`, `routing_count`, `routing_percent`. What you leave out stays as AWS has it: 1 healthy target |
| Only `application` | - | `protocol_version` (`GRPC`, `HTTP2`), `algorithm`, `anomaly_mitigation`, `slow_start_seconds`, `multi_value_headers`, `control_port` |
| Only `network` | - | `preserve_client_ip`, `proxy_protocol`, `close_connections_on_draining`, `close_unhealthy_connections`, `unhealthy_draining_seconds` |
| Only `gateway` | - | `rebalance_flows` moves running flows away from a broken appliance |

### Listeners and rules

A listener has a `port`, and a `protocol` when it is not the usual one: HTTPS with `application`, TCP with `network`. It and each of its `rules`
has **exactly one** of these actions:

| Action | Does |
| --- | --- |
| `forward_to` | Sends to one target group, by key or ARN |
| `forward_weights` | Sends to several, such as `{ web = 90, new = 10 }`. `sticky_seconds` keeps a visitor on one of them |
| `redirect` | `host`, `path`, `port`, `protocol`, `query`, `permanent = true` |
| `response` | `status`, `content_type`, `body` |

Before the action, `login` asks for a sign-in with [Cognito](../../security/cognito/README.md), or `jwt` checks a token. A rule matches by `hosts`, `paths`, `methods`, `headers`, `query` and
`source_cidr_blocks`; all that you give must match. A rule takes at most 5 values in all of them together; for more, write a second rule. `host_patterns` and `path_patterns` are regular expressions. `rewrite_path` and `rewrite_host` change the request for the target. The lowest `priority` comes first.

**An HTTP listener that forwards is refused**, because nothing is encrypted. If you need it, for example behind CloudFront inside your VPC, set `allow_plain_http = true`.

More fields of a listener: `certificate_arn`, `more_certificate_arns`, `tls_policy`, `client_certificates`, `response_headers`, `request_header_names`, `alpn_policy` and `tcp_idle_seconds`.

### Blue/green, canary and linear releases of ECS

`compute/ecs` moves the traffic between two target groups. Terraform must not set it back, so say `ecs_release = true`:

| `type` | Where | Give to `compute/ecs` |
| --- | --- | --- |
| `application` | On a rule: `forward_weights = { orders_a = 100, orders_b = 0 }` | `listener_rule_arns["https/orders"]` |
| `network` | On the listener itself, with the same weights | `listener_arns["<listener>"]` |
| Test traffic, optional | One more rule or listener with `forward_to = "orders_b"` | The same output |

Terraform then changes everything except the action: also a later change of `login`, `jwt`, `sticky_seconds` or the weights is ignored. For a rule or listener that exists already, move it first, or it is
deleted and made again: `terraform state mv '<module>.aws_lb_listener_rule.this["https/orders"]' '<module>.aws_lb_listener_rule.ecs_release["https/orders"]'`.

### Logs

Give the name of a bucket made with `storage/s3/standard`, with its option for load balancer logs, which also writes the bucket policy. `application` needs a bucket with the encryption of S3 (`aws_key`). A `network` load balancer logs only TLS listeners.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }`. It also works in subnets that another account shares with you |
| Use it from another account | `network/vpc-endpoint-service` for `network` and `gateway`. For a Global Accelerator of another account: `global_accelerator_account_ids`, and `global_accelerator_attachment_arn` there |
| Create it in another Region | `providers = { aws = aws.<alias> }`, with a certificate of that Region |
| Copy it to other Regions | Not supported by AWS. Call it again, and choose with `network/route53/zone` or `network/global-accelerator` |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Shift traffic out of a zone now | Console or CLI, with `zonal_shift = true` | Or `network/arc` |

Not covered:

| Left out | Why |
| --- | --- |
| Sign-in with an own OIDC provider (`authenticate_oidc`) | Its client secret would be in the Terraform state. Connect the provider to Cognito, or use `jwt` |
| `customer_owned_ipv4_pool` | Only for AWS Outposts |
| `cidr_block` of the Global Accelerator attachment | It shares your own address ranges, not a load balancer |
| Classic Load Balancer | The old kind |

## Security & Compliance Guardrails

- The scanner rule `AWS-0053` (public load balancer) is skipped, because `public = true` is your choice. The default is private.
- Private by default. `public = true` is one visible line, and your security group still decides who gets in.
- Only TLS policies with 1.2 or newer. The default also has key exchange that is safe against quantum computers.
- Broken HTTP headers are dropped, and the server header is hidden.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | On. Set `deletion_protection = false` and apply before you destroy it. |
| Backup | Not applicable: nothing is stored. |
| Encryption | Nothing is stored. The logs are encrypted by your bucket. |
| Encryption in transit | TLS 1.2 and newer to the load balancer. To the targets HTTP, unless you set `protocol = "HTTPS"` or `TLS`. |
| Logging | Off. `logs` to your bucket. |
| Alarms | Off. See [Alarms](#alarms). |
| IAM | No role. A function gets a permission only for its target group. |
| Public access | Off. `public`. |
| High availability | At least two zones with `application`. Give two subnets for the others too. |
| Secrets | None. AWS reads the client secret of Cognito by itself. |
| Cost | Per hour and by traffic. With `public = true` also each public IPv4 address per hour; `ip_type = "dualstack-without-public-ipv4"` saves them. `reserved_capacity_units` and `trust_stores` cost extra per hour, `cross_zone` per GB. |

### Alarms

| Type | Key and default |
| --- | --- |
| `application` | `own_errors` 10, `target_errors` 20, `connection_errors` 10, `rejected_connections` 1, `login_errors` 1 |
| `network` | `no_free_ports` 1, `resets` 100, `target_tls_errors` 10 |
| `gateway` | `rejected_flows` 1, `invalid_tunnel` 1, `invalid_cookies` 1 |
| Each target group | `<group>_unhealthy_targets` 1, and `<group>_slow_responses` 5 seconds (`application`) or `<group>_no_healthy_target` (others) |

An alarm fires when 3 of 5 minutes are over the threshold.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-24: no argument used here is deprecated in provider 6.75.0, and Elastic Load Balancing is on none of the AWS maintenance, sunset or shutdown lists. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

A public website with login, a new version for 10 percent of the visitors, partners with client certificates, a function, a private database address, a firewall, and target groups without a load balancer for a second app. The website has IPv6, capacity that is reserved, which costs by the hour, and another account may use it with Global Accelerator. The ARNs of targets and the buckets are placeholders.

These cannot be combined: two actions in one rule; `login` and `jwt`; `fixed_addresses` without `type = "network"`; `hosts` and `host_patterns`; `slow_start_seconds` and an `algorithm` other than `round_robin`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `type` | `application`, `network` or `gateway`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `create_load_balancer` | `false`: only target groups. | `bool` | `true` | No |
| `subnet_ids` | One subnet for each zone. **Needed with a load balancer.** | `list(string)` | `[]` | No |
| `fixed_addresses` | `[{ allocation_id, private_ip, ipv6_address }]`, in the order of `subnet_ids`. Only `network`. | `list(object({...}))` | `[]` | No |
| `security_group_ids` | Your security groups. **Needed with `application`.** | `list(string)` | `[]` | No |
| `public` | Open to the internet. | `bool` | `false` | No |
| `vpc_id` | VPC of the target groups. | `string` | `null` | No |
| `certificate_arn` | Certificate of HTTPS and TLS listeners. | `string` | `null` | No |
| `ip_type` | `ipv4`, `dualstack` or `dualstack-without-public-ipv4`. | `string` | `"ipv4"` | No |
| `deletion_protection` | AWS refuses to delete it. | `bool` | `true` | No |
| `cross_zone` | Traffic between zones. Only `network` and `gateway`. | `bool` | `null` | No |
| `zonal_shift` | Allow moving traffic out of a zone. | `bool` | `false` | No |
| `reserved_capacity_units` | Capacity before a big event. Paid. At least 100 for `application`, and 2750 for each zone for `network`. Raise the quota first, it is 0. | `number` | `null` | No |
| `application_options` | `{ idle_timeout_seconds = 60, keep_alive_seconds = 3600, http2 = true, drop_invalid_headers = true, desync_mode = "defensive", preserve_host_header = false, forwarded_for = "append", forwarded_for_port = false, tls_headers = false, allow_when_waf_fails = false, ipam_pool_id }`. | `object({...})` | `null` | No |
| `network_options` | `{ zone_affinity = "any_availability_zone", check_private_link_traffic = true, extra_ips_per_subnet = 0, ipv6_source_nat = false }`. | `object({...})` | `null` | No |
| `logs` | `{ access, connection, health_check }`, each `{ bucket, prefix }`. | `object({...})` | `{}` | No |
| `target_groups` | See [Target groups](#target-groups). | `map(object({...}))` | `{}` | No |
| `listeners` | See [Listeners and rules](#listeners-and-rules). | `map(object({...}))` | `{}` | No |
| `redirect_http` | Port 80 sends visitors to HTTPS. Your security group must allow port 80 for it. | `bool` | `true` | No |
| `trust_stores` | Key to `{ bucket, key, version, revocations }`. Paid. | `map(object({...}))` | `{}` | No |
| `global_accelerator_account_ids` | Other accounts whose Global Accelerator may use this load balancer. Not for `gateway`. | `set(string)` | `[]` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | The same as `arn`. | No |
| `arn` | ARN. For `network/waf`, `network/arc`, `network/global-accelerator`, `network/vpc-endpoint-service`. | No |
| `dns_name` | Address. For an alias record in `network/route53/zone`. | No |
| `zone_id` | Zone of the address. For the same record. | No |
| `arn_suffix` | For dashboards and scaling by requests. | No |
| `target_group_arns` | Key to ARN. For `compute/ecs` and `compute/ec2`. | No |
| `target_group_arn_suffixes` | Key to ARN suffix. For dashboards and scaling. | No |
| `listener_arns` | Key to ARN. For rules of other stacks, VPC links of `integration/api-gateway/http`, and `compute/ecs` with type `network`. | No |
| `listener_rule_arns` | `"<listener>/<rule>"` to ARN. For blue/green, canary and linear releases of `compute/ecs`. | No |
| `trust_store_arns` | Key to ARN. For `trust_store_arn` of another call. | No |
| `global_accelerator_attachment_arn` | For `attachment_arn` of `network/global-accelerator` in these accounts. Null without them. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `type`, `public`, `application`, `environment`, `name` | **A new load balancer with a new address.** Deletion protection stops it until you turn it off |
| Removing a subnet, or adding the first or removing the last security group, with `network` | The same |
| `port`, `protocol`, `target_type` or `vpc_id` of a target group | A new group is made first, then the old one goes. ECS services must be deployed again |
| The same for a group of a rule or listener with `ecs_release` | **The apply fails**, because the rule still sends to the old group and Terraform leaves it alone. Add two new groups and a new rule, move the service, then remove the old ones |
| `port` of a listener, rules, weights, certificates | In place |
| Taking away a name in `request_header_names`, `tcp_idle_seconds`, `cross_zone` or `preserve_client_ip` | **Nothing changes in AWS.** Write the value of AWS in its place, such as `tcp_idle_seconds = 350` |
| A target group of a network load balancer that is empty on purpose, such as the second one of a release | Its alarm `<group>_no_healthy_target` rings. Put it into `alarms.disabled` |

A name above 32 characters is shortened and gets a hash.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `503` | No target is healthy or registered | Look at the target group in the console |
| `504` or `502` | The security groups, or the app closes idle connections earlier than the load balancer | Set the keep-alive of the app above `idle_timeout_seconds` |
| `The target group does not have an associated load balancer` | ECS starts before the listener | Use the output `target_group_arns`, which waits |
| No logs | The bucket policy or its encryption | See [Logs](#logs) |

AWS [quotas](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-limits.html): 50 load balancers for each type and Region, 100 rules and 25 certificates for each application load balancer. All can be raised.

### Sandbox test

`tests/sandbox` makes one load balancer of each type. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).
Pass `-var 'sandbox_zones=["<zone 1>", "<zone 2>"]'`. It does not cover HTTPS, login and client certificates, because they need a domain.

## AWS References

- Application: <https://docs.aws.amazon.com/elasticloadbalancing/latest/application/introduction.html>
- Network: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/introduction.html>
- Gateway: <https://docs.aws.amazon.com/elasticloadbalancing/latest/gateway/introduction.html>
- TLS policies: <https://docs.aws.amazon.com/elasticloadbalancing/latest/application/describe-ssl-policies.html>
- Health checks: <https://docs.aws.amazon.com/elasticloadbalancing/latest/application/target-group-health-checks.html>
