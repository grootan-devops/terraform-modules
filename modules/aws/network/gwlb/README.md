# AWS Gateway Load Balancer Module

Creates one Gateway Load Balancer (GWLB) in the caller's VPC, its GENEVE target groups, its single
listener, optional static target registrations, and by default a VPC endpoint service so consumer
VPCs can send traffic to the appliances through Gateway Load Balancer endpoints. CloudWatch alarms
are optional. The module is the inspection side of a bump-in-the-wire design: appliances (firewalls,
IDS/IPS) sit behind the GWLB, and consumers route traffic to it through their own endpoints.

Validated against `hashicorp/aws` 6.75.0 (provider schema read with `terraform providers schema`
at that version).

### Architecture & Managed Resources

![network/gwlb architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

The diagram follows `docs/assets/architecture-template.svg` (standard 11). Traffic path: a
consumer VPC routes to its own Gateway Load Balancer endpoint (not managed), which connects to the
endpoint service this module creates; the GWLB (one ENI per subnet) forwards through its single
listener to a GENEVE target group, and the appliances (not managed) return the packets. The table
lists every resource and when it is created.

| Resource | Owned | Created when |
| --- | --- | --- |
| `aws_lb.this` (`load_balancer_type = "gateway"`) | Yes | Always |
| `aws_lb_target_group.this` | Yes | One per `target_groups` key (at least one) |
| `aws_lb_listener.this` | Yes | Always (AWS allows exactly one listener per GWLB) |
| `aws_lb_target_group_attachment.this` | Yes | One per `attachments` key (default none) |
| `aws_vpc_endpoint_service.this` | Yes | `endpoint_service.create` (default `true`) |
| `aws_vpc_endpoint_service_allowed_principal.this` | Yes | One per `endpoint_service.allowed_principals` entry |
| CloudWatch alarms (through the `observability/cloudwatch/alarm` module) | Yes | `alarms.create` (default `false`) |
| `data.aws_subnet.this`, `data.aws_caller_identity.current` | Read | Always, for the plan-time subnet checks |
| `data.aws_vpc.this` | Read | Always, for the plan-time `ip` target check (the VPC's IPv4 CIDR blocks) |

Out of scope (referenced or caller-owned): the VPC, subnets and route tables; appliance instances,
Auto Scaling groups, AMIs and security groups; consumer-side Gateway Load Balancer endpoints and
their routes; Transit Gateway network function attachments; endpoint connection notifications and
the connection accepter; flow logs. NLB, ALB and Classic ELB are not covered.

**Switches.** There is no top-level `create`. `endpoint_service.create` (default `true`) and
`alarms.create` (default `false`) are the per-object switches. The load balancer, its target
groups and its listener are always created.

**High availability.** `ha.multi_az` defaults to `true` and requires at least two subnets in two
Availability Zones (one subnet per zone). `ha.cross_zone_enabled` defaults to `false`, the AWS
default; with it off, each zone's GWLB node sends traffic only to that zone's targets, so every
target group needs at least one healthy target in every enabled zone. A GWLB is zonal by design,
so the HA control is the subnet spread plus healthy targets in each zone.

**Recovery.** The resources are stateless configuration. AWS Backup has no Elastic Load Balancing
or endpoint service resource type, so there is no backup plan or vault. Recovery is re-apply.

**Baseline items that do not apply:**

| Item | Why it does not apply |
| --- | --- |
| KMS (`kms_key_arn`, inline key check, `kms_key_arn` output) | None of `aws_lb`, `aws_lb_target_group`, `aws_lb_listener`, `aws_lb_target_group_attachment` or `aws_vpc_endpoint_service` has an encryption-at-rest argument. ELB encrypts only access-log files at rest, and a GWLB produces no access logs. There is therefore no key input, no key check and no key policy statement for the caller to add. |
| Backup | Stateless; AWS Backup does not support load balancers or endpoint services. |
| IAM role, `permissions_boundary_arn`, `role_arn` | The module creates no role. ELB creates the service-linked role `AWSServiceRoleForElasticLoadBalancing` itself on first use. |
| Logging (log group, access logs) | A GWLB "does not generate access logs since it is a transparent layer 3 load balancer". Use appliance logs and VPC Flow Logs (see Design decisions, O1). |
| TLS in transit | No TLS listener exists on a GWLB. Traffic is GENEVE-encapsulated layer 3 packets on UDP 6081. |

**Caller key policy statements:** none. **Allowed `key_spec` and `key_usage`:** not applicable.

### Security & Compliance Guardrails

- **No public exposure by default.** A GWLB has no scheme and no listener port reachable from the
  internet. It is reachable only through its endpoint service. `endpoint_service.acceptance_required`
  defaults to `true`, and the principal `"*"` is rejected at plan time, because `"*"` with
  auto-accept makes the service public.
- **Explicit principals.** `allowed_principals` takes only IAM account root, role or user ARNs
  (`^arn:aws[a-z-]*:iam::[0-9]{12}:(root|user/.+|role/.+)$`). Each principal is a separate
  `aws_vpc_endpoint_service_allowed_principal`, so removing one from the map removes it in AWS.
  Removing a principal does not drop connections that already exist.
- **Deletion protection** defaults to `true` (`load_balancer.deletion_protection_enabled`). It is a
  caller input; it does not depend on `environment`.
- **Health checks are explicit.** The provider defaults (HTTP on the traffic port 6081, interval
  30) fail against appliances, and with every target unhealthy the GWLB drops the traffic. The
  module always sends every health check field, defaulting to the AWS GENEVE defaults.
- **Plan-time subnet checks.** Every subnet must be in `network.vpc_id`, owned by the caller account
  (shared subnets are not supported), at most one per zone, and IPv6-enabled when
  `ip_address_type = "dualstack"`.
- **Secrets.** The module takes no secret. ARNs and IDs in state are not secret. Do not put secrets
  in tags.
- **Deployer permissions.** Besides the Elastic Load Balancing and EC2 endpoint-service actions
  for the resources above (and reading the VPC, its subnets and the caller identity), the deploying principal
  needs `iam:CreateServiceLinkedRole` for `elasticloadbalancing.amazonaws.com` the first time a
  load balancer or GWLB target group is created in the account.
- **Security best practices:** <https://docs.aws.amazon.com/elasticloadbalancing/latest/userguide/data-protection.html>
  and <https://docs.aws.amazon.com/vpc/latest/privatelink/configure-endpoint-service.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

No `provider` block and no provider aliases: the calling stack configures the AWS provider and its
Region. Child module: `observability/cloudwatch/alarm` (same repository).

## Usage Examples

Replace `<version>` with the release tag your stack pins.

### Minimal Working Example

```hcl
module "gwlb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/gwlb?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "inspect"

  network = {
    vpc_id     = "vpc-0123456789abcdef0"
    subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2"]
  }

  target_groups = {
    appliances = {}
  }

  listener = {
    target_group = "appliances"
  }
}
```

The endpoint service is created but accepts no consumer until `endpoint_service.allowed_principals`
lists one. Pass `module.gwlb.target_group_arns["appliances"]` to the appliance Auto Scaling group.

### Complete Production Example

```hcl
module "gwlb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/gwlb?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "inspect"

  tags = {
    DataClassification = "internal"
  }

  network = {
    vpc_id          = "vpc-0123456789abcdef0"
    subnet_ids      = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2", "subnet-0ccccccccccccccc3"]
    ip_address_type = "dualstack"
  }

  ha = {
    multi_az           = true
    cross_zone_enabled = true
  }

  load_balancer = {
    deletion_protection_enabled = true
  }

  target_groups = {
    firewall = {
      target_type          = "instance"
      deregistration_delay = 120
      target_failover      = "rebalance"
      stickiness           = { type = "source_ip_dest_ip_proto" }
      health_check = {
        protocol = "HTTPS"
        port     = 443
        path     = "/health"
        matcher  = "200"
        interval = 10
        timeout  = 5
      }
    }
    ids = {
      target_type = "ip"
    }
  }

  listener = {
    target_group = "firewall"
  }

  attachments = {
    firewall_a = { target_group = "firewall", target_id = "i-0123456789abcdef0" }
    firewall_b = { target_group = "firewall", target_id = "i-0fedcba9876543210" }
    ids_a      = { target_group = "ids", target_id = "10.0.1.20", availability_zone = "us-east-1a" }
  }

  endpoint_service = {
    create                     = true
    acceptance_required        = true
    supported_ip_address_types = ["ipv4", "ipv6"]
    allowed_principals = {
      spoke_dev  = "arn:aws:iam::444455556666:root"
      spoke_prod = "arn:aws:iam::777788889999:role/network-endpoint-admin"
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:network-alerts"
    disabled      = ["packets_dropped_invalid_flow_cookie"]
    thresholds = {
      rejected_flows = 5
    }
  }
}
```

Both examples are in `examples/minimal` and `examples/complete`, each with a lock file for
`hashicorp/aws` 6.75.0.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | Application name, first part of every rendered name. Letters, digits, hyphens; no leading or trailing hyphen; must not render a name starting `internal-`. | `string` | **Required** | Yes |
| `environment` | Label: `dev`, `staging` or `prod`. No default or check depends on it. | `string` | **Required** | Yes |
| `name` | Workload name, last part of every rendered name. Letters, digits, hyphens; no leading or trailing hyphen. | `string` | **Required** | Yes |
| `network` | `vpc_id`, `subnet_ids` (unique, one per zone, in `vpc_id`, owned by the caller), `ip_address_type` (`ipv4` or `dualstack`). | `object({...})` | **Required** | Yes |
| `target_groups` | GENEVE target groups keyed `^[a-z][a-z0-9_]{0,30}$`, at least one. Fields below. | `map(object({...}))` | **Required** | Yes |
| `listener` | `target_group` (a `target_groups` key), `tcp_idle_timeout_seconds` (60 to 6000, or `null`). | `object({...})` | **Required** | Yes |
| `tags` | Extra tags, at most 46; no key may start with `aws:` (any casing). Governance tags win. | `map(string)` | `{}` | No |
| `ha` | `multi_az` (default `true`), `cross_zone_enabled` (default `false`). | `object({...})` | `{}` | No |
| `load_balancer` | `deletion_protection_enabled` (default `true`). | `object({...})` | `{}` | No |
| `attachments` | Static registrations keyed `^[a-z][a-z0-9_]{0,63}$`: `target_group`, `target_id` (instance ID, or for ip groups an IPv4 address in the VPC or a private range), `availability_zone` (ip groups only). | `map(object({...}))` | `{}` | No |
| `endpoint_service` | `create` (default `true`), `acceptance_required` (default `true`), `allowed_principals` (`map(string)`, default `{}`), `supported_ip_address_types` (`set(string)`, default `null`). | `object({...})` | `{}` | No |
| `alarms` | `create` (default `false`), `sns_topic_arn` (default `null`), `disabled` (default `[]`), `thresholds` (default `{}`). | `object({...})` | `{}` | No |

**`network` fields**

| Field | Type | Default | Rule |
| --- | --- | --- | --- |
| `vpc_id` | `string` | **Required** | `^vpc-[0-9a-f]{8,17}$` |
| `subnet_ids` | `list(string)` | **Required** | At least one, unique, each `^subnet-[0-9a-f]{8,17}$`. Plan time: in `vpc_id`, owned by the caller account, at most one per zone, IPv6 CIDR on each with `dualstack`. Fewer than 8 free IPs warns. |
| `ip_address_type` | `string` | `"ipv4"` | `ipv4` or `dualstack` |

**`target_groups` fields** (protocol `GENEVE` and port `6081` are fixed)

| Field | Type | Default | Rule |
| --- | --- | --- | --- |
| `target_type` | `string` | `"instance"` | `instance` or `ip` |
| `deregistration_delay` | `number` | `300` | 0 to 3600 seconds |
| `target_failover` | `string` | `"no_rebalance"` | `rebalance` or `no_rebalance`; sets both `on_deregistration` and `on_unhealthy` |
| `stickiness` | `object({ type = string })` | `null` (5-tuple) | `source_ip_dest_ip` (2-tuple) or `source_ip_dest_ip_proto` (3-tuple) |
| `health_check.protocol` | `string` | `"TCP"` | `TCP`, `HTTP`, `HTTPS` |
| `health_check.port` | `number` | `80` | 1 to 65535 |
| `health_check.path` | `string` | `null`; sent as `"/"` with HTTP or HTTPS | HTTP or HTTPS only; starts with `/`, at most 1024 characters |
| `health_check.matcher` | `string` | `null`; sent as `"200-399"` with HTTP or HTTPS | HTTP or HTTPS only; codes or ranges inside 200-399, comma separated |
| `health_check.interval` | `number` | `10` | 5 to 300, and at least `timeout` |
| `health_check.timeout` | `number` | `5` | 2 to 120 |
| `health_check.healthy_threshold` | `number` | `5` | 2 to 10 |
| `health_check.unhealthy_threshold` | `number` | `2` | 2 to 10 |

**Cross-input rules** (each fails at plan with the values given and the values allowed):

| Rule | Input that fails |
| --- | --- |
| `ha.multi_az = true` needs at least 2 subnets | `ha` |
| One subnet per Availability Zone (with the `ha` rule, this is what makes `multi_az` mean at least 2 zones) | `aws_lb.this` precondition |
| Subnet in `network.vpc_id`; subnet owned by the caller; IPv6 CIDR on every subnet with `dualstack` | `data.aws_subnet.this` postconditions |
| `listener.target_group` exists in `target_groups` | `listener` |
| `listener.tcp_idle_timeout_seconds` must be `null` when the listener's target group sets `stickiness` | `listener` |
| `attachments[*].target_group` exists; `target_id` is `i-...` for instance groups and, for ip groups, an IPv4 address inside one of the VPC's associated IPv4 CIDR blocks (primary or secondary, read from `data.aws_vpc.this`) or a private range (10/8, 172.16/12, 192.168/16, 100.64/10); `availability_zone` only on ip groups | `attachments` |
| `allowed_principals`: no `"*"` (its own rule and message), IAM root, role or user ARNs only, empty when `endpoint_service.create = false` | `endpoint_service` |
| `supported_ip_address_types` is a non-empty subset of `ipv4`, `ipv6`; `ipv6` needs `network.ip_address_type = "dualstack"` | `endpoint_service` |
| `alarms.thresholds` and `alarms.disabled` keys exist; thresholds are 0 or more; `sns_topic_arn` is an SNS topic ARN | `alarms` |
| Fewer than 8 free IPs in a subnet | `check.subnet_free_ips` (warning) |
| `alarms.create = true` with `sns_topic_arn = null` | `check.alarms_sns_topic` (warning) |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | ID of the GWLB (the provider ID is the ARN). | No |
| `arn` | ARN of the GWLB. | No |
| `name` | GWLB name, truncated with a hash when the rendered name exceeds 32 characters. | No |
| `arn_suffix` | `gwy/<name>/<id>`, the CloudWatch `LoadBalancer` dimension. | No |
| `dns_name` | GWLB DNS name, for diagnostics only. | No |
| `target_group_arns` | Map of target group key to ARN (`{}` never null). | No |
| `target_group_arn_suffixes` | Map of target group key to ARN suffix, the CloudWatch `TargetGroup` dimension. | No |
| `listener_arn` | ARN of the listener. | No |
| `endpoint_service_id` | Endpoint service ID; `null` when `endpoint_service.create = false`. | No |
| `endpoint_service_arn` | Endpoint service ARN; `null` when not created. | No |
| `endpoint_service_name` | Endpoint service name for consumers' `aws_vpc_endpoint` `service_name`; `null` when not created. | No |
| `endpoint_service_availability_zones` | Set of zones the endpoint service is available in; `null` when not created. | No |
| `alarm_arns` | Map of alarm key to ARN; `{}` when alarms are off. | No |

Not exported: `kms_key_arn` (no key, see Baseline items), `role_arn` (no role), `backup_plan_arn`
(no plan), `endpoint` and `zone_id` (see Design decisions, O10). No output is a whole resource.

## Names and tags

- Rendered name: `<application>-<environment>-<name>`.
- Load balancer name: the rendered name, or when it exceeds 32 characters the first 27 characters,
  `-`, and the first 4 characters of its MD5 (standard 12).
- Target group names: **always** the first 27 characters of `<rendered_name>-<key>` (underscores
  in the key become hyphens), `-`, and 4 characters of the MD5 of the rendered name, key,
  `target_type` and `vpc_id`. This is an exception to standard 12; see below and Design
  decisions, O5.
- Alarm names: `<rendered_name>-<alarm key>` (set by the alarm module).
- Tags: `Application`, `Environment`, `Name`, `ManagedBy = "Terraform"` on the load balancer,
  target groups, listener and endpoint service; caller `tags` merge first and lose on a collision.
  Each target group's `Name` is its own name. The attachment and allowed-principal resources take
  no tags.

### Exception to standard 12: target group names always hashed

Standard 12 hashes an `aws_lb_target_group` name only when the rendered name exceeds 32
characters. This module hashes every target group name, and the hash covers the inputs that
replace the group (`target_type` and `network.vpc_id`) as well as the rendered name and key.

Reason: target groups use `create_before_destroy`, and a target group name must be unique per
account and Region. With a name that does not change on replacement, `create_before_destroy` would
collide on the name, because the old group still holds it when the new one is created. Without
`create_before_destroy`, the old group could not be destroyed while the listener uses it. A
replacement therefore needs a new name, which the always-present hash gives.

The standard owner should record this exception in standard 12 (`docs/module-standard/`). This
module does not change the standard.

## Alarms

Off by default. `alarms.create = true` creates every key below; `alarms.disabled` skips single
keys; `alarms.thresholds` overrides a threshold by key. Namespace `AWS/GatewayELB`,
`treat_missing_data = notBreaching` (ELB publishes only while traffic flows). `LoadBalancer` is
`arn_suffix`; `TargetGroup` is the target group's ARN suffix. Thresholds, periods and datapoint
counts are module defaults, not AWS guidance.

| Key | Metric | Dimensions | Statistic | Fires when | Period x datapoints |
| --- | --- | --- | --- | --- | --- |
| `unhealthy_hosts__<tg key>` | `UnHealthyHostCount` | `LoadBalancer`, `TargetGroup` | Maximum | >= 1 | 60 s, 3 of 3 |
| `healthy_hosts__<tg key>` | `HealthyHostCount` | `LoadBalancer`, `TargetGroup` | Minimum | < 1 | 60 s, 3 of 3 |
| `rejected_flows` | `RejectedFlowCount` | `LoadBalancer` | Maximum | >= 1 | 60 s, 3 of 3 |
| `packets_dropped_invalid_geneve_tunnel` | `PacketsDroppedCount_InvalidGeneveTunnel` | `LoadBalancer` | Sum | >= 1 | 300 s, 1 of 1 |
| `packets_dropped_invalid_endpoint_id` | `PacketsDroppedCount_InvalidGwlbEndpointId` | `LoadBalancer` | Sum | >= 1 | 300 s, 1 of 1 |
| `packets_dropped_invalid_flow_cookie` | `PacketsDroppedCount_InvalidGwlbFlowCookie` | `LoadBalancer` | Sum | >= 1 | 300 s, 1 of 1 |

Not alarmed: `PacketsDroppedCount_MissingFlowEntry` (normal flow timeouts), `ConsumedLCUs` (cost),
the listener, endpoint service and attachments (no metrics). Each alarm description says what to
do. A `check` warns when alarms are on with no SNS topic. Renaming a target group key renames
(recreates) its alarms.

## Operations, quotas and failure modes

**Quotas** (<https://docs.aws.amazon.com/elasticloadbalancing/latest/gateway/quotas-limits.html>,
<https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-limits-endpoints.html>):

| Quota | Value |
| --- | --- |
| Gateway Load Balancers per Region, and per VPC | 100 |
| GWLB ENIs per VPC (one per zone) | 300 |
| Listeners per GWLB | 1 (not adjustable) |
| GENEVE target groups per Region | 100 |
| Targets per Availability Zone per target group, and per GWLB | 300 (not adjustable) |
| Interface plus Gateway Load Balancer endpoints per consumer VPC | 50 |

**Traffic facts:**

- MTU: a GWLB supports packets up to 8,500 bytes. GENEVE adds 68 bytes, so appliances need an
  MTU of at least 8,568. There is no fragmentation and no path MTU discovery.
- Idle timeout: TCP defaults to 350 seconds (`listener.tcp_idle_timeout_seconds`, 60 to 6000);
  UDP is fixed at 120 seconds. Above 350, set each target ENI's `TcpEstablishedTimeout` to at
  least the same value. `tcp_idle_timeout_seconds` is Optional+Computed in the provider: setting
  it back to `null` does not reset AWS; set `350` explicitly to return to the default.
- Endpoint service IP types: `endpoint_service.supported_ip_address_types` is Optional+Computed in
  the provider: setting it back to `null` does not reset AWS, and the service keeps the types it
  has. Set `["ipv4"]` explicitly to return to the AWS default.
- Stickiness: 2-tuple and 3-tuple stickiness keep the default idle timeout (so the module rejects
  `tcp_idle_timeout_seconds` with them) and are not supported with Transit Gateway appliance mode.
- Each GWLB subnet needs at least 8 free IP addresses when the load balancer is created
  (`check.subnet_free_ips` warns; it is not a hard failure because the GWLB uses addresses itself).

**Failure modes:**

| What fails | What the module alarms on | What the operator does |
| --- | --- | --- |
| A target fails health checks | `unhealthy_hosts__<tg>` | Existing flows keep going to it unless `target_failover = "rebalance"`. Fix the appliance or its health check port. |
| Every target in a group is unhealthy | `healthy_hosts__<tg>` | The GWLB picks a target at random and the traffic is dropped. Restore a healthy target in every enabled zone. |
| New flows are rejected | `rejected_flows` | Check target health and capacity, then the quotas above. |
| Appliances return malformed GENEVE | `packets_dropped_*` | Check the appliance GENEVE handling (options returned unchanged) and its MTU. |

**Replacement triggers** (each changes the ARN, and for the load balancer the DNS name):

- Load balancer: the rendered name (`application`, `environment`, `name`). A load balancer
  cannot be disassociated from an endpoint service that has connected endpoints, so replacing it
  behind a live service can fail or cut inspection for every consumer VPC. Deletion protection must
  be turned off first. Plan the replacement with the consumers.
- Target group: its key, `target_type`, `network.vpc_id` or the rendered name. Target groups use
  `create_before_destroy` and always-hashed names, so the new group exists before the listener
  switches to it.
- Alarms: renaming an alarm or target group key recreates the alarm.

**Removing a subnet** (spec O4). AWS does not allow subnets to be removed from a GWLB. The provider
plans a removal as an in-place update, and the apply fails. To remove a subnet, plan a replacement
with the consumers, set `load_balancer.deletion_protection_enabled = false`, and run
`terraform apply -replace=module.<name>.aws_lb.this` with the new subnet list.

**Consumer contract.** A consumer account listed in `allowed_principals` creates an
`aws_vpc_endpoint` with `vpc_endpoint_type = "GatewayLoadBalancer"` and
`service_name = endpoint_service_name`, accepts or waits for acceptance (with
`acceptance_required = true` the service owner accepts the connection outside this module), and
routes traffic to the endpoint. Appliance security groups must allow UDP 6081 and the health check
port from the GWLB subnets.

## Design decisions (spec open questions)

The spec's open questions were resolved with their recommended defaults:

| # | Question | Decision applied |
| --- | --- | --- |
| O1 | Optional access logs were requested. | Not built: a GWLB produces no access logs. Use appliance logs and VPC Flow Logs. Flow logs are one per GWLB ENI (the ENI description contains the load balancer name); enable them at subnet level in `network/vpc`. |
| O2 | Who owns the endpoint service? | This module, behind `endpoint_service.create` (default `true`). The GWLB text in the ELB family spec needs a pointer to this module (not changed here). |
| O3 | Should the ELB family spec keep its GWLB text? | Out of this module's scope; recorded for the owner. |
| O4 | Subnet removal fails at apply. | Documented above; no automatic `replace_triggered_by`. |
| O5 | Target group names always hashed. | Always `substr(..., 0, 27)`, `-`, 4-character MD5 over name, key, `target_type` and `vpc_id`. This is an exception to standard 12 (which hashes only names over 32 characters): `create_before_destroy` would otherwise collide on the name, and the old group could not be destroyed while the listener uses it. See "Exception to standard 12" under Names and tags. The standard owner should record it in standard 12. |
| O6 | Free-IP rule. | Warning `check`, tested with `expect_failures`. |
| O7 | `subnet_ids` list or map. | List. Subnet data sources use `count`, so IDs unknown at plan still work. |
| O8 | Provider gaps. | Not exposed; see Known gaps. |
| O9 | Target group `ip_address_type`. | Not exposed (provider default IPv4). |
| O10 | `endpoint` output. | Not exported; `dns_name` is exported for diagnostics; no `zone_id`. |
| O11 | `supported_regions`. | Not exposed. |
| O12 | Private DNS names. | Not used: not supported for Gateway Load Balancer endpoints. |
| O13 | Alarm thresholds and `healthy_hosts__<tg>`. | Included; all thresholds are module defaults, to confirm. |
| O14 | Health check port range. | 1 to 65535 (AWS). |
| O15 | Disabled stickiness block accepted for GENEVE? | Always rendered, with `enabled = false` and type `source_ip_dest_ip_proto` for 5-tuple. Sandbox test covers it. |
| O16 | Replacing the GWLB behind a connected service. | Unknown; mitigated by deletion protection and this README. Manual check, not in the sandbox test file (see Tests). |
| O17 | Connection notifications and accepter. | Not owned; the caller uses `aws_vpc_endpoint_connection_notification` or `aws_vpc_endpoint_connection_accepter`. |
| O18 | Static `attachments`. | Kept, default `{}`. |
| O19 | `acceptance_required` default. | `true`, no `environment` dependency. |
| O20 | TGW network function attachment, `ip` targets outside the VPC. | Not designed. `availability_zone = "all"` is accepted by the input but not tested. |
| O21 | Standard 09 has no GWLB combination table. | The rules are in this README's cross-input table; standard 09 is not changed here. |
| O22 | `count` or `for_each` for the endpoint service singleton. | `count` (0 or 1). |

Implementation notes beyond the spec:

- `health_check.path` and `health_check.matcher` default to `null` in the input and are sent as
  `"/"` and `"200-399"` only with HTTP or HTTPS. With a non-null input default every TCP check
  would break the path-and-matcher rule.
- Extra plan-time checks: whole numbers for ranges, `health_check.path` starts with `/` (at most
  1024 characters), `supported_ip_address_types` must not be empty, and `network.subnet_ids` must
  not be empty.
- The `ip` target check accepts an IPv4 address that is inside the VPC or in a private range: one
  of the VPC's IPv4 CIDR blocks (the primary block and every secondary association in state
  `associated`, read with `data.aws_vpc.this`), or RFC 1918 or RFC 6598. A VPC with a public CIDR
  range can register those addresses. The check does not cover peered-VPC addresses outside these
  ranges. When `network.vpc_id` is unknown at plan, the VPC read and this check wait until apply.

## Known gaps

Provider `hashicorp/aws` 6.75.0 has no argument for these documented AWS features, so the module
does not expose them. Re-check on each provider bump.

- GWLB listener attribute `send_tcp_reset.on_idle_timeout.enabled`.
- Target group attributes `send_tcp_reset.on_unhealthy.enabled` and
  `send_tcp_reset.on_deregistration.enabled` (the console's "No rebalance and send TCP reset").
- LCU reservation (`minimum_load_balancer_capacity` is application and network only).
- `aws_vpc_endpoint_service_allowed_principal` has no permission type, so a cross-account Transit
  Gateway owner cannot be granted the `transit-gateway-attachment` permission.

Provider behaviour to know: the provider tags GENEVE target groups and gateway listeners after
create, so a failed post-create tag call shows as tag-only drift on the next plan.

## Sources

- Standard: `docs/module-standard/` files 01 to 12.
- Spec: `docs/superpowers/specs/aws/network-gwlb.md`.
- Provider 6.75.0: `website/docs/r/lb`, `lb_target_group`, `lb_listener`,
  `lb_target_group_attachment`, `vpc_endpoint_service`, `vpc_endpoint_service_allowed_principal`;
  `website/docs/d/subnet`; `terraform providers schema -json`.
- AWS: GWLB user guide (`elasticloadbalancing/latest/gateway/`: `introduction`, `gateway-load-balancers`,
  `target-groups`, `health-checks`, `gateway-listeners`, `update-idle-timeout`, `monitoring`,
  `cloudwatch-metrics`, `quotas-limits`, `getting-started`); ELB API `CreateLoadBalancer`,
  `SetSubnets`, `CreateTargetGroup`; ELB user guide `elb-service-linked-roles`, `data-protection`;
  PrivateLink `vpce-gateway-load-balancer`, `create-gateway-load-balancer-endpoint-service`,
  `configure-endpoint-service`, `manage-dns-names`, `vpc-limits-endpoints`; AWS Backup
  `backup-feature-availability`.

## Tests

- `tests/unit.tftest.hcl`: `terraform test` with a mock provider (80 runs: positive, baseline and
  one negative run per plan-time rule).
- `tests/sandbox/integration.tftest.hcl`: real account, not in the unit gate. Run with
  `TF_VAR_network=... terraform test -test-directory=tests/sandbox`. It covers create, stickiness
  off, on and off again (O15), tag-after-create, and that a subnet removal plans in place (O4,
  plan only). It has no run for O16.

Two checks are manual. Neither is in the sandbox test file:

| Check | Why it is manual | How to run it |
| --- | --- | --- |
| O4: applying a subnet removal fails | AWS rejects the change at apply. `terraform test` can expect only plan-time rule failures (validations, conditions, `check` blocks), not a provider API error, so an apply run would fail the test file. The sandbox file checks only that the removal plans in place. | In a sandbox stack that calls the module, remove one subnet from `network.subnet_ids` and apply. Expect an Elastic Load Balancing error and no change to the load balancer. |
| O16: replacing the GWLB behind a connected endpoint | It needs a consumer VPC with a Gateway Load Balancer endpoint connected to the service and the connection accepted. The module does not own consumer endpoints (see Out of scope), and the sandbox file has no consumer fixture, so it contains no O16 check. | In a sandbox stack, connect a consumer endpoint, set `load_balancer.deletion_protection_enabled = false`, then run `terraform apply -replace=module.<name>.aws_lb.this`. Record whether the apply fails or the service drops the endpoint connection. |
