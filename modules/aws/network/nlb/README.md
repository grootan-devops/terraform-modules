# AWS Network Load Balancer Module

Creates one Network Load Balancer (`aws_lb`, `load_balancer_type = "network"`) with its keyed
target groups, static target attachments, TCP, TLS, UDP and TCP_UDP listeners, additional listener
certificates, source-IP listener rules, an optional load balancer security group with separate
rule resources, and CloudWatch alarms. It is the layer 4 entry point for TCP and UDP services,
TLS termination with ACM certificates, mutual TLS in verify mode, and PrivateLink endpoint
services that the caller builds on its `arn`.

### Architecture & Managed Resources

![network/nlb architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

The diagram follows `docs/assets/architecture-template.svg` (standard 11). Traffic path: clients
reach the load balancer (one node per subnet, internal by default) through its security group; a
listener forwards to one to five target groups (or a source-IP rule does, on dualstack), and the
targets (instances, IPs or an Application Load Balancer, not managed) answer. Access logs go to
the caller's bucket. The table lists every resource and when it is created.

| Resource | Owned or referenced | File | Notes |
| --- | --- | --- | --- |
| `aws_lb` | Owned, always | `nlb.tf` | Internal by default; deletion protection on by default |
| `aws_security_group` | Owned, `security_group.enabled` and `create` (both default on) | `security_group.tf` | No rules by default (default deny) |
| `aws_vpc_security_group_ingress_rule`, `aws_vpc_security_group_egress_rule` | Owned, one per `security_group.ingress` / `egress` key | `security_group.tf` | Separate rule resources, never inline blocks |
| `aws_lb_target_group` | Owned, one per `target_groups` key | `target_group.tf` | `create_before_destroy`; name hash covers every ForceNew attribute |
| `aws_lb_target_group_attachment` | Owned, one per `target_groups[*].targets` key | `attachment.tf` | Key `<target group>/<target>` |
| `aws_lb_listener` | Owned, one per `listeners` key | `listener.tf` | Always a `forward` action |
| `aws_lb_listener_certificate` | Owned, one per `additional_certificate_arns` key | `listener_certificate.tf` | Key `<listener>/<label>` |
| `aws_lb_listener_rule` | Owned, one per `listeners[*].rules` key | `rule.tf` | Key `<listener>/<rule>`; `source_ip` condition only |
| `module "alarms"` (`observability/cloudwatch/alarm`) | Owned, `alarms.create` (default off) | `alarms.tf` | Namespace `AWS/NetworkELB` |
| VPC, subnets, Elastic IPs | Referenced (`network`) | | Checked through `aws_subnet` and `aws_availability_zone` data sources |
| Existing security groups | Referenced (`security_group.additional_ids`) | | Checked through `aws_security_group` |
| ACM certificates | Referenced (`certificate_arn`, `additional_certificate_arns`) | | ACM ARNs only, same Region |
| mTLS trust store (`aws_lb_trust_store`) and its CA bundle | Referenced (`trust_store_arn`) | | Created outside this module |
| Targets (instances, IPs, an Application Load Balancer) | Referenced (`targets[*].target_id`) | | |
| Access log bucket and its key | Referenced (`access_logs.bucket`) | | Caller adds the statements from the policy outputs |
| SNS topic | Referenced (`alarms.sns_topic_arn`) | | |

Not created: the VPC and subnets, ACM certificates, the S3 log bucket and its key, instances or
tasks, an ALB used as a target, mTLS trust stores, Route 53 records, Global Accelerator, the
PrivateLink endpoint service and endpoints, Outposts pools and LCU reservations. QUIC and TCP_QUIC
listeners and Lambda targets are not supported (NLB has no Lambda target type). There is no
`main.tf`, `iam.tf` or `kms.tf`: the module creates no IAM role and takes no KMS key.

Consumers:

| Consumer | Contract |
| --- | --- |
| Route 53 alias record | `dns_name`, `zone_id` |
| PrivateLink endpoint service (caller-owned) | `arn`. PrivateLink traffic is filtered by the security group unless `security_group.enforce_inbound_rules_on_private_link_traffic = false` |
| ECS service, EC2 Auto Scaling group | `target_group_arns`. Targets must accept traffic from `security_group_id` on the traffic and health check ports |
| CloudWatch dashboards | `arn_suffix`, `target_group_arn_suffixes` |

### Security & Compliance Guardrails

- **Private by default.** `network.internet_facing = false`. Ingress from `0.0.0.0/0` or `::/0`
  fails at plan unless the load balancer is internet-facing.
- **Default-deny security group.** The module group has no rules until the caller adds
  `security_group.ingress` (clients) and `security_group.egress` (targets and health checks).
  The VPC default security group is rejected in `additional_ids`. No ICMP path-MTU rule is added;
  add one explicitly if clients need it (spec O1).
- **Security groups on by default** (spec O1). An NLB created without a security group can never
  gain one, and "all client traffic can reach the listeners". `security_group.enabled = false`
  is allowed, including on an internet-facing load balancer, but then only the targets' own
  security groups filter traffic. Flipping `enabled` either way replaces the load balancer.
- **TLS.** TLS listeners need an ACM certificate in the load balancer's Region and use an
  allowlisted policy with a TLS 1.2 or TLS 1.3 minimum (29 NLB policy names, listed in
  `locals.tf`). The default is `ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09`, not the provider's
  legacy `ELBSecurityPolicy-2016-08`. IAM server certificates are rejected.
- **Mutual TLS** in verify mode only, with a caller-owned trust store; at most 2 listeners.
- **Access logs on by default** to a caller-owned bucket (standard 08 section 8.3). NLB writes
  access logs only for TLS listeners, so a load balancer without a TLS listener must set
  `access_logs.enabled = false` (spec O3).
- **Deletion protection on by default.** A caller input, not derived from `environment`.
- **No secrets.** No input carries a secret; trust store CA bundles stay in the caller's S3.
- **No IAM.** The module creates no role and no policy. The only policy JSON it writes is the
  log delivery statements for the caller's bucket and key (outputs).
- **Encryption at rest (standard 03 section 3.3).** Not applicable: none of the resources in this
  module (`aws_lb`, listeners, target groups, attachments, certificates, rules, security groups and
  rules) has a KMS or encryption argument in provider v6.75.0, so the module takes no
  `kms_key_arn`, runs no inline key check and has no `kms_key_arn` output. Server certificates stay
  in ACM. The only key involved is the caller's key on the caller-owned log bucket; see
  [Access Logs: Caller-owned Statements](#access-logs-caller-owned-statements).
- **Backup (standard 03 section 3.2).** Exempt: ELB is not a resource type AWS Backup supports,
  and the load balancer is stateless configuration. Recovery is re-applying this configuration.
- AWS security guidance: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/security.html>

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

| Module | Source |
| --- | --- |
| `alarms` | `observability/cloudwatch/alarm` (relative path in this repository) |

No `provider` block and no `region` variable: the calling stack owns the provider and the Region.

Validated against `hashicorp/aws` 6.75.0. Tested on **Terraform 1.17.3**, the latest stable
release, as standard 07 requires: `terraform fmt`, `terraform validate`, the unit tests and
`terraform validate` of both examples. The spec header names Terraform 1.16.0 (the version the ELB
spec tests on); the owner should confirm that 1.17.3 replaces it. Older releases are not tested.

## Usage Examples

### Minimal Working Example

An internal NLB with a TLS listener, one IP target group, the module security group and access
logs to a caller-owned bucket.

```hcl
module "nlb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/nlb?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "edge"

  network = {
    vpc_id     = "vpc-0123456789abcdef0"
    subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  }

  target_groups = {
    app = { protocol = "TCP", port = 8443, target_type = "ip" }
  }

  listeners = {
    tls = {
      port            = 443
      protocol        = "TLS"
      certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
      default_action  = { target_groups = { app = {} } }
    }
  }

  access_logs = {
    bucket = "shop-dev-lb-logs"
  }
}
```

Seven inputs: an NLB without a listener and a target group does nothing, and the default-on
access logs need a bucket (see [Deviations from the Spec](#deviations-from-the-spec)). A TCP-only
load balancer sets `access_logs = { enabled = false }` instead.

### Complete Production Example

Internet-facing dualstack with Elastic IPs, mTLS, an extra certificate, an ALB target, an IPv6
source-IP rule, security group rules, access logs and alarms. The full file is
`examples/complete/main.tf`.

```hcl
module "nlb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/nlb?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "edge"

  network = {
    vpc_id                 = "vpc-0123456789abcdef0"
    internet_facing        = true
    ip_address_type        = "dualstack"
    ipv6_source_nat_prefix = true
    subnet_mappings = {
      a = { subnet_id = "subnet-0123456789abcdef0", allocation_id = "eipalloc-0123456789abcdef0" }
      b = { subnet_id = "subnet-0123456789abcdef1", allocation_id = "eipalloc-0123456789abcdef1" }
    }
  }

  security_group = {
    ingress = {
      tls_ipv4 = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "0.0.0.0/0" }
    }
    egress = {
      targets = { ip_protocol = "tcp", from_port = 8443, to_port = 8443, cidr_ipv4 = "10.0.0.0/16" }
    }
  }

  ha = {
    zonal_shift_enabled = true
  }

  access_logs = {
    bucket = "shop-prod-lb-logs"
    prefix = "edge"
  }

  target_groups = {
    app = {
      protocol     = "TLS"
      port         = 8443
      target_type  = "ip"
      health_check = { protocol = "HTTPS", path = "/healthz", matcher = "200-399" }
      targets      = { a = { target_id = "10.0.1.10" } }
    }
    web = {
      protocol     = "TCP"
      port         = 80
      target_type  = "alb"
      health_check = { protocol = "HTTP", path = "/healthz" }
      targets = {
        alb = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-prod-web/1a2b3c4d5e6f7a8b" }
      }
    }
  }

  listeners = {
    tls = {
      port            = 443
      protocol        = "TLS"
      certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
      mutual_authentication = {
        trust_store_arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:truststore/shop-clients/1a2b3c4d5e6f7a8b"
      }
      default_action = { target_groups = { app = {} } }
    }
    web = {
      port           = 80
      protocol       = "TCP"
      default_action = { target_groups = { web = {} } }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:shop-prod-alerts"
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. First part of every rendered name and the `Application` tag. | `string` | `**Required**` | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only. | `string` | `**Required**` | Yes |
| `name` | Name of this load balancer within the application. | `string` | `**Required**` | Yes |
| `network` | VPC, subnets, scheme, IP address type, IPv6 source NAT prefix, secondary IPs (fields below). | `object({...})` | `**Required**` | Yes |
| `tags` | Caller tags, merged under the four mandatory tags. At most 46 distinct keys counting the 4 mandatory tags; keys 1 to 128 characters and not starting with `aws:`; values at most 256 characters. | `map(string)` | `{}` | No |
| `security_group` | Load balancer security groups (fields below). | `object({...})` | `{}` | No |
| `ha` | High availability settings (fields below). | `object({...})` | `{}` | No |
| `load_balancer` | `deletion_protection` (`bool`, default `true`). | `object({...})` | `{}` | No |
| `access_logs` | Access logs to a caller-owned S3 bucket (fields below). | `object({...})` | `{}` (enabled) | No |
| `listeners` | Listeners keyed by stable key (fields below). | `map(object({...}))` | `{}` | No |
| `target_groups` | Target groups keyed by stable key (fields below). | `map(object({...}))` | `{}` | No |
| `alarms` | CloudWatch alarms, off by default (standard 03 section 3.1). | `object({...})` | `{}` | No |

Keys of `listeners` and `target_groups` match `^[a-z][a-z0-9_]{0,30}$`. `application` and `name`
match `^[a-zA-Z0-9][a-zA-Z0-9-]*[a-zA-Z0-9]$`.

**`network`**

| Field | Type | Default | Notes |
| --- | --- | --- | --- |
| `vpc_id` | `string` | `**Required**` | `vpc-` ID |
| `subnet_ids` | `list(string)` | `null` | Exactly one of `subnet_ids` or `subnet_mappings` |
| `subnet_mappings` | `map(object({ subnet_id, allocation_id, private_ipv4_address, ipv6_address }))` | `null` | Keyed by a stable label (for example the AZ letter) |
| `internet_facing` | `bool` | `false` | Sets `internal = !internet_facing` |
| `ip_address_type` | `string` | `"ipv4"` | `ipv4` or `dualstack` |
| `ipv6_source_nat_prefix` | `bool` | `false` | Needs `dualstack`; sent as `on` or `off` |
| `secondary_ips_per_subnet` | `number` | `0` | 0 to 7; decreasing it replaces the load balancer |

**`security_group`**

| Field | Type | Default | Notes |
| --- | --- | --- | --- |
| `enabled` | `bool` | `true` | `false` creates an NLB with no security group |
| `create` | `bool` | `null` (means `true` when enabled) | `false` attaches only `additional_ids` |
| `additional_ids` | `list(string)` | `[]` | Existing `sg-` IDs, not the VPC default group |
| `ingress`, `egress` | `map(object({ ip_protocol, from_port, to_port, cidr_ipv4, cidr_ipv6, prefix_list_id, referenced_security_group_id, description }))` | `{}` | Need the module group; exactly one source per rule |
| `enforce_inbound_rules_on_private_link_traffic` | `bool` | `null` (means `true` when enabled) | Sent as `on` or `off` |

**`ha`**

| Field | Type | Default | Notes |
| --- | --- | --- | --- |
| `multi_az` | `bool` | `true` | Needs at least 2 subnets |
| `cross_zone_enabled` | `bool` | `false` | Cross-zone on caps targets at 500 per load balancer |
| `zonal_shift_enabled` | `bool` | `false` | |
| `dns_client_routing_policy` | `string` | `"any_availability_zone"` | Also `availability_zone_affinity`, `partial_availability_zone_affinity` |

**`access_logs`**

| Field | Type | Default | Notes |
| --- | --- | --- | --- |
| `enabled` | `bool` | `true` | Needs `bucket` and a TLS listener |
| `bucket` | `string` | `null` | S3 bucket name in the load balancer's Region |
| `prefix` | `string` | `null` | Must not contain `AWSLogs` |

**`listeners[*]`**

| Field | Type | Default | Notes |
| --- | --- | --- | --- |
| `port` | `number` | `**Required**` | 1 to 65535 |
| `protocol` | `string` | `**Required**` | `TCP`, `TLS`, `UDP` or `TCP_UDP` |
| `ssl_policy` | `string` | `null` (TLS: `ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09`) | TLS only; allowlisted |
| `certificate_arn` | `string` | `null` | TLS only, required there; ACM ARN in the same Region |
| `additional_certificate_arns` | `map(string)` | `{}` | TLS only; keyed by a stable label |
| `alpn_policy` | `string` | `null` | TLS only: `HTTP1Only`, `HTTP2Only`, `HTTP2Optional`, `HTTP2Preferred`, `None` |
| `tcp_idle_timeout_seconds` | `number` | `null` (AWS 350) | TCP only, 60 to 6000 |
| `mutual_authentication` | `object({ trust_store_arn, advertise_trust_store_ca_names, ignore_client_certificate_expiry })` | `null` | TLS only; mode fixed to `verify`; `trust_store_arn` required |
| `default_action` | `object({ target_groups = map(object({ weight = optional(number, 1) })), stickiness = optional(object({ duration })) })` | `**Required**` | 1 to 5 target groups, weights 0 to 999, stickiness 1 to 604800 s (not on TLS) |
| `rules` | `map(object({ priority, ip_address_type, target_groups }))` | `{}` | Dualstack only; priority 1 to 50000, unique per listener; `ip_address_type` `ipv4` or `ipv6` |
| `tags` | `map(string)` | `{}` | Merged under the mandatory tags; with the module `tags` and the 4 mandatory tags, at most 46 distinct keys; keys 1 to 128 characters and not starting with `aws:`; values at most 256 characters |

**`target_groups[*]`**

| Field | Type | Default | Notes |
| --- | --- | --- | --- |
| `protocol` | `string` | `**Required**` | `TCP`, `TLS`, `UDP` or `TCP_UDP` |
| `port` | `number` | `**Required**` | 1 to 65535; for `alb`, the ALB listener port |
| `target_type` | `string` | `"instance"` | `instance`, `ip` or `alb` |
| `ip_address_type` | `string` | `"ipv4"` | `ipv6` needs a dualstack load balancer and `instance` or `ip` |
| `deregistration_delay` | `number` | `null` (300; not sent for `alb`) | 0 to 3600 |
| `connection_termination` | `bool` | `null` (AWS default) | |
| `preserve_client_ip` | `bool` | `null` (AWS default) | `false` rejected for UDP and TCP_UDP |
| `proxy_protocol_v2` | `bool` | `null` (`false`; not sent for `alb`) | |
| `stickiness` | `object({ enabled = optional(bool, true) })` | `null` | Type fixed to `source_ip`; not on TLS target groups |
| `cross_zone` | `string` | `null` | `use_load_balancer_configuration`, `true` or `false` |
| `health_check` | `object({ protocol, port, path, matcher, interval, timeout, healthy_threshold, unhealthy_threshold })` | `{}` (`TCP`, `traffic-port`, 30 s, 5 healthy, 2 unhealthy) | AWS API defaults, not provider defaults |
| `target_health_state` | `object({ enable_unhealthy_connection_termination, unhealthy_draining_interval })` | `null` | TCP or TLS only |
| `target_group_health` | `object({ dns_failover, unhealthy_state_routing })`, each `{ minimum_healthy_targets_count, minimum_healthy_targets_percentage }` | `null` | Unset fields use AWS defaults (count 1, percentage `off`) |
| `targets` | `map(object({ target_id, port, availability_zone }))` | `{}` | `alb` groups need exactly one target |

For `target_type = "alb"`, the attribute fields (`deregistration_delay`, `connection_termination`,
`preserve_client_ip`, `proxy_protocol_v2`, `stickiness`, `cross_zone`, `target_health_state`,
`target_group_health`) must stay unset: AWS always uses the defaults, and the provider drops them
silently.

**`alarms`** (exactly standard 03 section 3.1)

| Field | Type | Default |
| --- | --- | --- |
| `create` | `bool` | `false` |
| `sns_topic_arn` | `string` | `null` |
| `disabled` | `set(string)` | `[]` |
| `thresholds` | `map(number)` | `{}` |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the load balancer (its ARN). | No |
| `arn` | ARN of the load balancer. | No |
| `name` | Final load balancer name (truncated with a hash when longer than 32). | No |
| `dns_name` | DNS name of the load balancer. | No |
| `endpoint` | Equal to `dns_name`. | No |
| `zone_id` | Route 53 hosted zone ID for alias records. | No |
| `arn_suffix` | `net/<name>/<id>`, the CloudWatch `LoadBalancer` dimension. | No |
| `security_group_id` | Module-created security group. `null` when `enabled = false` or `create = false`. | No |
| `security_group_ids` | All security groups attached. `[]` when `enabled = false`. | No |
| `target_group_arns` | Map of target group key to ARN. `{}` when none. | No |
| `target_group_arn_suffixes` | Map of target group key to `targetgroup/<name>/<id>`. `{}` when none. | No |
| `listener_arns` | Map of listener key to ARN. `{}` when none. | No |
| `listener_rule_arns` | Map of `<listener>/<rule>` to ARN. `{}` when none. | No |
| `access_logs_bucket_policy_statement_json` | Bucket policy document with the log delivery statements. `null` when logs are off. | No |
| `access_logs_key_policy_statement_json` | Key policy document with the log delivery statement for a CMK bucket. `null` when logs are off. | No |
| `alarm_arns` | Map of alarm key to ARN. `{}` when alarms are off. | No |

There is no `kms_key_arn` output (the module takes no key) and no `role_arn` (no role is created).
No output exports a whole resource.

## Names and Tags

- Rendered name: `<application>-<environment>-<name>`.
- Load balancer: the rendered name; when longer than 32 characters, the first 27 characters, `-`
  and 4 MD5 characters of the full name (standard 12).
- Target groups: always `substr("<rendered>-<key>", 0, 27)` + `-` + 4 MD5 characters of key,
  protocol, port, target type, IP address type and VPC ID (spec O5; underscores in the key become
  hyphens). Every ForceNew attribute is in the hash, so a replacement gets a new name and
  `create_before_destroy` cannot collide with the old group.
- Security group: the rendered name (at most 255 characters, checked at plan).
- `application` must not make the rendered name start with `internal-` (load balancer) or `sg-`
  (security group); the check is case-insensitive.
- Tags: caller `tags` first, then `Application`, `Environment`, `Name`, `ManagedBy = "Terraform"`,
  which always win. Sub-resources override only `Name` (`<rendered>-<listener>`,
  `<rendered>-ingress-<key>`, the target group name, and so on). Listeners also merge their own
  `tags`. Attachments and listener certificates have no `tags` argument.

## Alarms

Off by default. `alarms.create = true` creates every key below through
`observability/cloudwatch/alarm` (alarm names `<rendered>-<key>`), `disabled` skips keys, and
`thresholds` overrides a key's threshold (values must be greater than 0). Unknown keys in
`thresholds` or `disabled` fail at plan. Namespace `AWS/NetworkELB`; missing data is
`notBreaching` because NLB reports metrics only while traffic flows. All thresholds are module
defaults, not AWS guidance (spec O16).

| Key | Metric | Dimensions | Statistic, period | Condition (default) | Created when |
| --- | --- | --- | --- | --- | --- |
| `unhealthy_hosts__<tg>` | `UnHealthyHostCount` | `LoadBalancer`, `TargetGroup` | Maximum, 60 s x 3 | >= 1 | Per `instance` or `ip` target group |
| `healthy_hosts__<tg>` | `HealthyHostCount` | `LoadBalancer`, `TargetGroup` | Maximum, 60 s x 3 | < 1 | Per `instance` or `ip` target group |
| `port_allocation_errors` | `PortAllocationErrorCount` | `LoadBalancer` | Sum, 300 s | >= 1 | Always |
| `tcp_elb_resets` | `TCP_ELB_Reset_Count` | `LoadBalancer` | Sum, 300 s | >= 100 | Always |
| `target_tls_negotiation_errors` | `TargetTLSNegotiationErrorCount` | `LoadBalancer` | Sum, 300 s | >= 10 | A TLS target group exists |

No host-count alarms for `alb` target groups: AWS host-count metrics do not include ALB targets.
Excluded on purpose: `ClientTLSNegotiationErrorCount` (scanner noise), `ConsumedLCUs` (cost),
`SecurityGroupBlockedFlowCount_*` (internet noise on public NLBs), `UnhealthyRoutingFlowCount`
(dimensions not confirmed). Listeners, rules, attachments, certificates and security group rules
have no metrics. Each alarm description says what to do when it fires.

## Access Logs: Caller-owned Statements

The module never creates or changes the bucket. Requirements (AWS enable-access-logs page): the
bucket is in the load balancer's Region (it may be in another account); it uses SSE-S3 or SSE-KMS
with a **customer managed key** (AWS managed keys are not supported); the bucket policy exists
before logging is enabled; `prefix` does not contain `AWSLogs`. Logs are delivered every 5 minutes,
and only for TLS listeners.

`access_logs_bucket_policy_statement_json` is a policy document to merge into the bucket policy
(for example with `source_policy_documents`):

| Sid | Principal | Action | Resource | Conditions |
| --- | --- | --- | --- | --- |
| `AWSLogDeliveryAclCheck` | `delivery.logs.amazonaws.com` | `s3:GetBucketAcl` | `arn:<partition>:s3:::<bucket>` | `aws:SourceAccount` = account; `aws:SourceArn` like `arn:<partition>:logs:<region>:<account>:*` |
| `AWSLogDeliveryWrite` | `delivery.logs.amazonaws.com` | `s3:PutObject` | `arn:<partition>:s3:::<bucket>/<prefix>/AWSLogs/<account>/*` | `s3:x-amz-acl = bucket-owner-full-control`, plus the same two |

`access_logs_key_policy_statement_json` is needed only for an SSE-KMS bucket. Key spec
`SYMMETRIC_DEFAULT`, key usage `ENCRYPT_DECRYPT` (S3 supports only symmetric keys). The statement
uses exact actions, no wildcards:

| Sid | Principal | Actions | Resource | Condition |
| --- | --- | --- | --- | --- |
| `AWSLogDeliveryUseKey` | `delivery.logs.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | `*` (key policy form: the key itself) | `aws:SourceAccount` = account; `aws:SourceArn` like `arn:<partition>:logs:<region>:<account>:*` (same as the bucket policy) |

With `security/kms`, do not paste the JSON: pass the same statement as a `service_principals`
entry. `security/kms` rejects wildcard actions (`kms:ReEncrypt*`, `kms:GenerateDataKey*`), so list
the seven exact actions:

```hcl
module "log_bucket_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  # application, environment, name, administrator_arns, ...
  key_spec  = "SYMMETRIC_DEFAULT"
  key_usage = "ENCRYPT_DECRYPT"

  service_principals = {
    nlb_access_logs = {
      service = "delivery.logs.amazonaws.com"
      actions = [
        "kms:Encrypt",
        "kms:Decrypt",
        "kms:ReEncryptFrom",
        "kms:ReEncryptTo",
        "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext",
        "kms:DescribeKey",
      ]
      source_accounts = ["111122223333"]                        # the load balancer's account
      source_arns     = ["arn:aws:logs:eu-west-1:111122223333:*"] # arn:<partition>:logs:<region>:<account>:*, the load balancer's Region
    }
  }
}
```

Conditions. The AWS page [Logs sent to Amazon S3](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/AWS-logs-infrastructure-S3.html)
shows the `delivery.logs.amazonaws.com` key statement with `aws:SourceAccount` (the accounts that
deliver logs) and `aws:SourceArn` (`arn:<partition>:logs:<source-region>:<source-account>:*`).
The module output carries both, with the same `aws:SourceArn` value as the bucket policy
(`arn:<partition>:logs:<region>:<account>:*`, the load balancer's partition, Region and account);
pass both `source_accounts` and `source_arns` as above so the `security/kms` statement matches.
The NLB enable-access-logs page shows the statement without conditions, so the sandbox run
`logs_cmk_bucket` still confirms that NLB log delivery passes these keys.

Two caveats from the same AWS page:

- **S3 Bucket Keys.** If the bucket has SSE-KMS with an S3 Bucket Key enabled, "the attached
  customer managed KMS key policy no longer works as expected for all requests". Leave the Bucket
  Key off on the log bucket, or check delivery in the sandbox first.
- **Full key ARN.** The bucket's default encryption must name the key by its full ARN
  (`arn:<partition>:kms:<region>:<account>:key/<id>`), not by key ID or alias, or delivery fails.

Why the exact actions are enough: `kms:ReEncrypt*` on the AWS page expands to `kms:ReEncryptFrom`
and `kms:ReEncryptTo`; `kms:GenerateDataKey*` also matches `kms:GenerateDataKeyPair` and
`kms:GenerateDataKeyPairWithoutPlaintext`, which create asymmetric data key pairs that S3
encryption does not use. Named wildcard case (standard 03 section 3.4): `Resource = "*"` in the
key statement is the key policy form (the key itself).

Make the module depend on the bucket policy at the call site, or the first apply fails with
`AccessDenied`:

```hcl
module "nlb" {
  # ...
  depends_on = [aws_s3_bucket_policy.logs]
}
```

## High Availability

- `ha.multi_az = true` (default) requires subnets in at least two Availability Zones; one subnet
  per AZ is always required. Subnets must be in Availability Zones (no Local Zones or Wavelength
  Zones; checked through `aws_availability_zone.zone_type`).
- Cross-zone load balancing is off by default (`ha.cross_zone_enabled`). With it off, each
  enabled AZ needs healthy targets. AWS says cross-zone "should be turned off" with AZ affinity
  DNS routing; the module does not enforce the pair (spec O8).
- Zonal shift is off by default (`ha.zonal_shift_enabled`).
- Health checks use the AWS API defaults (TCP, 30 seconds, 5 healthy, 2 unhealthy), not the
  provider defaults (HTTP, 3 and 3). Health checks cannot be disabled for instance, ip or alb
  targets.
- `target_group_health` sets DNS failover and unhealthy-state routing thresholds; unset fields
  take the AWS defaults (count 1, percentage `off`), not the provider's `off` count.

## Plan-time Validation

Every rule fails at plan with a message naming the values given (standard 08 section 8.9); each
has a negative run in `tests/unit.tftest.hcl`. Rules that need AWS data are postconditions on data
sources or a precondition on `aws_lb`, tested with `override_data`.

| Input | Rule |
| --- | --- |
| `application`, `name` | Pattern above; rendered name must not start with `internal-` or `sg-` |
| `environment` | `dev`, `staging` or `prod` |
| `tags` | At most 46 distinct keys counting the 4 mandatory tags; no `aws:` keys; keys 1 to 128 characters and values at most 256 characters; with a listener's `tags` and the mandatory tags, at most 46 distinct keys (a key repeated across the maps counts once) |
| `listeners[*].tags` | No `aws:` keys (any case); keys 1 to 128 characters and values at most 256 characters |
| `network` | `vpc_id` format; exactly one non-empty subnet input; unique `subnet-` IDs; `allocation_id`, private IPv4 and IPv6 formats; `allocation_id` only internet-facing; `private_ipv4_address` only internal; `ipv6_address` only dualstack; `ip_address_type` `ipv4` or `dualstack`; source NAT prefix needs dualstack; secondary IPs 0 to 7 |
| Subnets (data) | In `network.vpc_id`; at least 8 free IPs (except internal subnets whose private IP the caller sets); zone type `availability-zone`; one subnet per AZ |
| `ha` | DNS routing policy values; `multi_az` needs at least 2 subnets |
| `security_group` | `enabled` with `create = false` needs `additional_ids`; `enabled = false` forbids every other field; `additional_ids` unique `sg-` IDs; rules need the module group; exactly one source per rule; source formats; protocol and ports; `0.0.0.0/0` or `::/0` ingress needs `internet_facing`; rendered name at most 255 |
| Security groups (data) | Not the VPC default group; in `network.vpc_id` |
| `listeners` | Key pattern; at most 50; protocol `TCP`, `TLS`, `UDP`, `TCP_UDP` (QUIC rejected); port 1 to 65535; no repeated protocol and port; TLS needs `certificate_arn`; ACM ARNs only; allowlisted `ssl_policy`; TLS-only fields on TLS only; `alpn_policy` values; `tcp_idle_timeout_seconds` TCP only, 60 to 6000; mTLS TLS only, needs a trust store ARN, at most 2 |
| Forward actions | 1 to 5 target groups; weights 0 to 999; keys exist; listener and target group protocol and type per the AWS table; one protocol per TLS action; one IP address type per action; stickiness 1 to 604800 s, not on TLS listeners, required when a weighted action includes a sticky group |
| Dualstack | UDP and TCP_UDP listeners rejected (spec O6). This one rule also covers spec O18 (a UDP listener forwarding to an ipv4 group), which a separate rule could never catch on its own while O6 stands |
| Rules | Dualstack only; priority 1 to 50000, unique per listener; `ip_address_type` `ipv4` or `ipv6`; at most 100 |
| Certificates (data) | Region equals the load balancer's Region |
| `target_groups` | Key pattern; protocol (QUIC rejected); `target_type` `instance`, `ip`, `alb` (lambda rejected); port; `ip_address_type`; ipv6 needs dualstack and not `alb`; deregistration 0 to 3600; `alb` needs TCP, an HTTP or HTTPS health check, no attributes, exactly one target; health check protocol `TCP`, `HTTP`, `HTTPS`; path and matcher need HTTP or HTTPS; matcher 200 to 599; path starts with `/`, at most 1024; interval 5 to 300, timeout 2 to 120, thresholds 2 to 10; port `traffic-port` or 1 to 65535; `preserve_client_ip = false` not on UDP or TCP_UDP; `target_health_state` TCP or TLS only; draining interval 0 to 360000 only with termination off; group health values; DNS threshold at least the routing threshold; `cross_zone` values; no stickiness on TLS groups (spec O19) |
| Targets | `target_id` by type (instance ID, IP of the group's type, ALB ARN); `availability_zone` only for `ip`; port 1 to 65535 |
| `access_logs` | `enabled` needs `bucket`; S3 bucket name rules; no `AWSLogs` in `prefix`; `enabled` needs a TLS listener |
| `alarms` | SNS topic ARN; unknown `thresholds` or `disabled` keys; thresholds greater than 0 |

Rule protocol check (spec 3.1, "TCP, UDP, TCP_UDP or TLS"): every protocol the module accepts is
in that list, so the protocol allowlist covers it (`reject_rules_on_quic_listener`).

## Operations and Caveats

**Replacement triggers.** The load balancer is replaced, and its `dns_name` and `arn` change
(breaking DNS records and PrivateLink endpoint services), when any of these change: `name`
(`application`, `environment`, `name`), `network.internet_facing`, removing a subnet, adding
security groups to an NLB created without them, removing all security groups
(`security_group.enabled`), or decreasing `network.secondary_ips_per_subnet`. Target groups are
replaced on `name`, `port`, `protocol`, `vpc_id`, `target_type` or `ip_address_type` (new name,
created first). Plan output is the only place these are visible; review it.

**Deletion protection.** On by default. To destroy: set `load_balancer.deletion_protection = false`,
apply, then destroy.

**Security groups.** The module group has no rules: add ingress from clients and egress to the
targets on the traffic and health check ports. Targets must allow the load balancer
(`security_group_id`) on the same ports. The group is replaced only when its name or VPC changes,
which also replaces the load balancer.

**Failure modes.**

| What fails | Alarm | Operator action |
| --- | --- | --- |
| Targets fail health checks | `unhealthy_hosts__<tg>`, `healthy_hosts__<tg>` | Check target health reasons, security groups and the health check port |
| Source ports exhausted towards a target | `port_allocation_errors` | Add targets or spread connections |
| Many resets from the load balancer | `tcp_elb_resets` | Check idle timeouts, deregistrations, SG and NACL changes |
| TLS to targets fails | `target_tls_negotiation_errors` | Check target certificates and TLS settings |
| Access logging enable fails with `AccessDenied` | none | Add the bucket and key statements; `depends_on` the bucket policy |
| Certificate, trust store or quota errors at apply | none | Fix the input; quotas below |

**Recovery.** Re-apply the configuration. A replaced load balancer has a new DNS name; Route 53
alias records follow `dns_name` and `zone_id` on the next apply.

## Quotas and Limits

Source: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/load-balancer-limits.html>

| Limit | Default | Adjustable | Checked at plan |
| --- | --- | --- | --- |
| Listeners per NLB | 50 | No | Yes |
| Rules per NLB | 100 | No | Yes |
| Target groups per forward action | 5 | No | Yes |
| Listeners using mTLS verify mode per load balancer | 2 | No | Yes |
| Targets per target group (Application Load Balancers) | 1 | No | Yes |
| Certificates per NLB (excluding the default) | 25 | Yes | No |
| NLBs per Region | 50 | Yes | No |
| Targets per AZ per NLB | 500 (an ALB target counts 50, or 100 with cross-zone) | Yes | No |
| Targets per NLB | 3,000 (500 with cross-zone on) | Yes | No |
| Target groups per Region (shared with ALB) | 3,000 | Yes | No |
| Targets per target group (instances or IPs) | 1,000 | Yes | No |
| NLB ENIs per VPC | 1,200 | Yes | No |
| Trust stores per account | 20 | Yes | No |

## Design Decisions (spec open questions)

The spec's open questions had no owner answers; the recommended default applies to each.

| # | Decision applied |
| --- | --- |
| O1 | `security_group.enabled = true` by default. No ICMP path-MTU rule is added. |
| O2 | QUIC and TCP_QUIC listeners and target groups are rejected; `quic_server_id` is not exposed. |
| O3 | `access_logs.enabled = true` by default; `enabled = true` without a TLS listener fails. TCP-only or UDP-only load balancers set `enabled = false`. CloudWatch vended logs are out of scope. |
| O4 | No `access_logs.kms_key_arn` input and no inline key check (the module does not own the bucket). The key statement carries `aws:SourceAccount` and `aws:SourceArn` (like `arn:<partition>:logs:<region>:<account>:*`, the bucket policy value); the AWS Logs sent to Amazon S3 page documents both on this statement, and the sandbox run `logs_cmk_bucket` confirms them for NLB. |
| O5 | Target group names always carry a 4-character hash over key, protocol, port, target type, IP address type and VPC, with a 27-character prefix. |
| O6 | UDP and TCP_UDP listeners on a dualstack load balancer are rejected until sandbox-verified. |
| O7 | Internal dualstack is not validated; sandbox run `internal_dualstack`. |
| O8 | `ha` defaults: `multi_az = true`, `cross_zone_enabled = false`, `zonal_shift_enabled = false`, `any_availability_zone`. The cross-zone and AZ-affinity pair is not validated. |
| O9 | mTLS takes `trust_store_arn` only; no client certificate identity filters (no provider argument). |
| O10 | TLS policy allowlist of the NLB `ELBSecurityPolicy-TLS13-1-2-*` and `-1-3-*` names; default `ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09`; ACM certificates only. mTLS with a resumption policy is not validated; sandbox run `mtls_with_default_policy`. |
| O11 | Health checks default to the AWS API defaults (TCP, 30 s, 5 and 2). Interval versus timeout and equal thresholds are not validated. |
| O12 | Only repeated protocol and port pairs are rejected; sandbox run `same_port_tcp_and_udp`. |
| O13 | Rule priority 1 to 50000. |
| O14 | `minimum_load_balancer_capacity` is not exposed. |
| O15 | PrivateLink endpoint services are out of scope (separate module). |
| O16 | `Maximum` for both host-count alarms; missing data `notBreaching` for every alarm. |
| O17 | Only non-adjustable limits are validated (50 listeners, 100 rules, 5 target groups per action, 2 mTLS listeners, 1 ALB target); adjustable ones are listed above. |
| O18 | Only "IPv4 target group with a UDP listener on dualstack" is rejected, not "IPv6 target group required on dualstack". While O6 rejects every UDP listener on dualstack, the O6 rule covers this case; restore a separate O18 rule when O6 is lifted (comment in `variables.tf`). |
| O19 | `stickiness` is rejected on TLS target groups until verified. |
| O20 | `variables.tf` mirrors the AWS listener and target group table (`local.listener_target_protocols`) until standard 09 has an owner table. |
| O21 | Plan rows for `network/nlb`: not this module's decision. |
| O22 | Subnets must have `zone_type = "availability-zone"`. |
| O23 | The rendered security group name is length-checked at plan (255), not truncated. |

## Deviations from the Spec

| Spec item | Module behaviour | Why |
| --- | --- | --- |
| Section 2, `data.tf` lists `aws_iam_policy_document` for the log statements | The statements are built with `jsonencode` in `locals.tf` (standard 08 section 8.8 allows policy JSON in locals) | Under the mock provider `aws_iam_policy_document.json` is a random string, so tests could not assert the statements. The output is the same document shape |
| Section 3, `security_group.additional_ids` is `set(string)` | `list(string)` with a uniqueness check | A set with values unknown at plan has an unknown length, so the default-group lookup could not use `for_each` |
| Section 3, `additional_certificate_arns` (implied list) | `map(string)` keyed by a stable label | Stable `for_each` keys for `aws_lb_listener_certificate` even when the ARN comes from `security/acm` in the same apply (spec R8) |
| Section 3, `security_group.create` and `enforce_inbound_rules_on_private_link_traffic` default `true` | `null`, meaning `true` when `enabled` | "`enabled = false` forbids `create` and `enforce_...`" needs to tell an unset field from one set to `true` |
| Section 3, `deregistration_delay` default 300, `proxy_protocol_v2` default false | `null`, sent as 300 and `false` for instance and ip groups | The `alb` rule "attribute fields must be unset" needs to tell unset from default |
| Section 3.1, rules on bad protocols | Covered by the listener protocol allowlist | Every accepted protocol is allowed for rules |
| Section 3.1, extra checks | `aws:` tag keys rejected on `tags` and listener `tags`; tag key length 1 to 128 and value length at most 256 on both; listener tag count; existing security groups must be in `network.vpc_id`; SG rule source, protocol and port checks; rules need the module group; target port range | Standard 08 section 8.9: catch known-invalid input at plan |
| Section 3.1, case of the `internal-` and `sg-` checks | Case-insensitive | AWS does not say whether the checks are case-sensitive; the stricter form avoids an apply-time failure |
| Section 6, alarm periods | Host counts 60 s x 3; Sum metrics 300 s x 1 | The spec gives statistics and thresholds only |
| Section 5.2, key statement actions `kms:ReEncrypt*` and `kms:GenerateDataKey*` | The seven exact actions (`kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext` plus Encrypt, Decrypt, DescribeKey) | `security/kms` `service_principals` rejects wildcard actions; the dropped `GenerateDataKeyPair*` actions are not used by S3 encryption |
| O18 and section 10, a separate "UDP listener on dualstack to an ipv4 group" rule | Covered by the O6 rule; the separate rule was removed | It could never fail on its own while O6 rejects every UDP listener on dualstack |
| Section 10, "the alarm child receives the SNS topic" | Asserted through the child's outputs and the input, not the child's `alarm_actions` | `terraform test` cannot read a child module's resources; the alarm module's own tests cover `alarm_actions`. **Accepted gap:** `alarms_child_receives_sns_topic` does not prove the topic reaches `alarm_actions`, because `observability/cloudwatch/alarm` exposes no output with the actions. The run stays until the alarm child exposes them |
| Section 10, composition runs | Not written | See Open Items |
| Standard 07, minimal example with three to five inputs | Seven inputs | A working NLB needs a network, a listener, a target group and (with default-on logs) a bucket |

## Testing

- **Unit tests** (`tests/unit.tftest.hcl`): mock provider only, no AWS access, Terraform 1.17.3.
  148 runs: 16 positive, 7 baseline (name truncation and hash, tag precedence, environment
  label, alarms) and 125 negative (`expect_failures`; the environment label, wrong-service ARN
  and unknown alarm key baselines are among them). Rules that forbid several fields have one run
  per field: `security_group.enabled = false` (additional_ids, create, ingress, egress,
  enforce_inbound_rules_on_private_link_traffic) and the `alb` attribute rule (all eight
  fields), plus ipv6, NLB ARN and `availability_zone` runs for `alb` target groups. Each of
  these inputs passes every other rule, so the run fails only on the rule it names.
  `override_during = plan` makes mocked ARNs, suffixes and DNS names known at plan.
- **Accepted gap:** `alarms_child_receives_sns_topic` checks the input and the child's alarm
  names, not that the SNS topic reaches `alarm_actions`: the alarm child exposes no output with
  its actions. The run is kept until the alarm child exposes them.
- **Sandbox integration test** (`tests/sandbox/integration.tftest.hcl`): creates a real NLB; never
  runs in CI. Put the sandbox resources in `tests/sandbox/terraform.tfvars` (format in the file
  header), then from the module directory:

  ```bash
  terraform init -backend=false
  terraform test -test-directory=tests/sandbox
  ```

  It checks log delivery to an SSE-S3 bucket and to a CMK bucket (with the key statement), mTLS
  with the default policy (O10), same-port TCP and UDP listeners (O12), target group replacement
  with `create_before_destroy`, internal dualstack (O7), and the security-group-off and back-on
  replacements. UDP on dualstack (O6) is rejected by the module, so it needs a raw `aws_lb` in a
  scratch stack.

## Open Items

- Composition runs (spec section 10: `network/vpc` + NLB + ECS, and `security/acm` into
  `certificate_arn`) are not written.
- Example `.terraform.lock.hcl` files are not generated.
- Owner answers to spec O1 to O23, and confirmation that Terraform 1.17.3 (latest stable,
  standard 07) replaces the 1.16.0 the spec names.
- The minimal example has seven inputs, above the three to five of standard 07; it needs an
  owner waiver (see Deviations from the Spec).
- The SNS wiring test gap above, until `observability/cloudwatch/alarm` exposes its actions.
- `tflint`, `trivy` or `checkov`, and `terraform-docs` were not run (not installed locally).

## References

- Provider (v6.75.0): `website/docs/r/lb.html.markdown`, `lb_listener`, `lb_target_group`,
  `lb_target_group_attachment`, `lb_listener_certificate`, `lb_listener_rule`, `security_group`,
  `vpc_security_group_ingress_rule`, `vpc_security_group_egress_rule`; `internal/service/elbv2`.
- NLB user guide: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/introduction.html>
- Listeners: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/load-balancer-listeners.html>
- Security policies: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/describe-ssl-policies.html>
- Mutual TLS: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/mutual-authentication.html>
- Target groups: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/load-balancer-target-groups.html>
- Health checks: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/target-group-health-checks.html>
- ALB as a target: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/application-load-balancer-target.html>
- Security groups: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/load-balancer-security-groups.html>
- Availability Zones: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/availability-zones.html>
- Access logs: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/load-balancer-access-logs.html>, <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/enable-access-logs.html>
- CloudWatch metrics: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/load-balancer-cloudwatch-metrics.html>
- Zonal shift: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/zonal-shift.html>
- Quotas: <https://docs.aws.amazon.com/elasticloadbalancing/latest/network/load-balancer-limits.html>
- CreateTargetGroup API: <https://docs.aws.amazon.com/elasticloadbalancing/latest/APIReference/API_CreateTargetGroup.html>
- CreateSecurityGroup API: <https://docs.aws.amazon.com/AWSEC2/latest/APIReference/API_CreateSecurityGroup.html>
- S3 and KMS keys: <https://docs.aws.amazon.com/AmazonS3/latest/userguide/UsingKMSEncryption.html>
- Log delivery to S3 (key statement conditions, Bucket Key and full key ARN caveats): <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/AWS-logs-infrastructure-S3.html>
- Well-Architected reliability pillar: <https://docs.aws.amazon.com/wellarchitected/latest/reliability-pillar/welcome.html>
