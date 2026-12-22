# AWS VPC Module

Creates one VPC (IPv4, with opt-in IPv6) with up to three subnet tiers (`public`, `private`,
`intra`) spread one subnet per tier per Availability Zone, per-tier route tables (one private route
table per AZ), an internet gateway when needed, NAT (`regional`, `per_az`, `single_az` or `none`),
per-tier network ACLs with least-privilege defaults, and VPC flow logs to a KMS-encrypted CloudWatch
log group. It adopts and empties the VPC's default security group, main route table and default
network ACL. Optional pieces: IPv6 (an Amazon-provided /56, a /64 per subnet and an egress-only
internet gateway for outbound-only IPv6), a DHCP options set, S3 and DynamoDB gateway endpoints,
interface endpoints in a module-owned security group, VPC Encryption Controls and CloudWatch alarms. It is the network
foundation other modules attach to through `id` and `subnet_ids`.

### Architecture & Managed Resources

![network/vpc architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

The diagram follows `docs/assets/architecture-template.svg` (standard 11). The table lists every
resource and when it is created.

| Resource | File | Created when |
| --- | --- | --- |
| `aws_vpc.this` (DNS support and hostnames per `dns`, Network Address Usage metrics on, Amazon-provided IPv6 /56 when `ipv6.enabled`) | `vpc.tf` | Always |
| `check.docker_bridge_overlap` (warning) | `vpc.tf` | Always evaluated |
| `aws_internet_gateway.this` | `internet_gateway.tf` | A `public` tier exists or `nat.mode` is not `none` |
| `aws_egress_only_internet_gateway.this` | `egress_only_internet_gateway.tf` | `ipv6.enabled = true` (`ipv6.egress_tiers` is then non-empty) |
| `aws_subnet.this["<tier>-<az_index>"]` (a /64 each when `ipv6.enabled`) | `subnet.tf` | One per tier per AZ |
| `aws_default_route_table.this` (no routes) | `route_table.tf` | Always |
| `aws_route_table.this` (`public`, `private-<az_index>`, `intra`) | `route_table.tf` | One per defined tier; one per AZ for `private` |
| `aws_route_table_association.this` | `route_table.tf` | One per subnet |
| `aws_route.internet` (public `0.0.0.0/0` to the internet gateway) | `route_table.tf` | A `public` tier exists |
| `aws_route.nat` (private `0.0.0.0/0` to NAT) | `route_table.tf` | `nat.mode` is not `none`; one per private route table |
| `aws_route.ipv6_egress` (`::/0` to the egress-only internet gateway) | `route_table.tf` | `ipv6.enabled = true`; one per route table of each `ipv6.egress_tiers` tier |
| `aws_route.custom["<route_table_key>:<route_key>"]` | `route_table.tf` | One per `routes` entry (private entries per private route table) |
| `aws_nat_gateway.this` (`regional` or `<az_index>`) | `nat.tf` | `nat.mode` is not `none` |
| `aws_eip.nat["<az_index>"]` | `nat.tf` | Zonal NAT, or regional `manual`, for each AZ without an entry in `nat.eip_allocation_ids` |
| `aws_default_network_acl.this` (no rules: deny all) | `nacl.tf` | Always |
| `aws_network_acl.this[<tier>]`, `aws_network_acl_association.this` | `nacl.tf` | One per defined tier; every subnet associated |
| `aws_network_acl_rule.default`, `aws_network_acl_rule.custom` | `nacl.tf` | Module defaults per tier (IPv6 defaults too when `ipv6.enabled`); one per `nacl` entry |
| `aws_default_security_group.this` (no rules) | `security_group.tf` | Always |
| `aws_security_group.endpoints`, `aws_vpc_security_group_ingress_rule.endpoints_https` | `security_group.tf` | `endpoints.interface.services` is non-empty |
| `aws_vpc_dhcp_options.this`, `aws_vpc_dhcp_options_association.this` | `dhcp.tf` | `dhcp_options.create = true` |
| `aws_vpc_endpoint.gateway[<s3 or dynamodb>]` | `vpc_endpoint.tf` | One per `endpoints.gateway` key |
| `aws_vpc_endpoint.interface[<service>]` | `vpc_endpoint.tf` | One per `endpoints.interface.services` key |
| `module.flow_log_group` (`observability/cloudwatch/log-group`) | `log_group.tf` | `logging.create = true` (default) |
| `module.flow_log_role` (`security/iam/role`) | `iam.tf` | `logging.create = true` (default) |
| `aws_flow_log.this` | `flow_log.tf` | `logging.create = true` (default) |
| `aws_vpc_encryption_control.this` | `encryption_control.tf` | `encryption_control.create = true` |
| `module.alarms` (`observability/cloudwatch/alarm`), `check.alarm_notifications` | `alarms.tf` | `alarms.create = true` |
| `data.aws_caller_identity.current`, `data.aws_partition.current`, `data.aws_region.current`, `data.aws_kms_key.this` | `data.tf` | Always (inline key check, ARNs) |
| `data.aws_availability_zones.this` | `data.tf` | Always (opted-in AZs only) |
| `data.aws_vpc_endpoint_service.this` (`gateway:<key>`, `interface:<service>`) | `data.tf` | One per endpoint |

There is no top-level `create`. Each optional part has its own switch (`ipv6.enabled`,
`dhcp_options.create`, `logging.create`, `encryption_control.create`, `alarms.create`) or is an
empty map. The VPC, its
default resources and the tier ACLs and route tables are always created.

**Owned and referenced resources.** Owned: everything above. Referenced (inputs, never created):
the KMS key (`kms_key_arn`), the permissions boundary, the alarm SNS topic, EIP allocations in
`nat.eip_allocation_ids`, S3 buckets in `bucket_arns`, and route targets (transit gateways, peering
connections, virtual private gateways, network interfaces, endpoints, core networks). Out of scope:
public IPv6 (an internet gateway `::/0` route, IPv6 address auto-assignment), BYOIP and IPAM IPv6
pools, IPv6-only subnets, DNS64 and NAT64, IPv6 destinations in `routes` and IPv6 caller `nacl`
rules, secondary CIDRs, IPAM, Outposts, Local Zones, Wavelength, private NAT, VPC Block Public
Access, peering, transit gateway, VPN, Direct Connect, Network Firewall, Route 53 zones and
resolver endpoints, consumer security groups, and flow log destinations other than CloudWatch
Logs.

**Names.** `local.rendered_name = "<application>-<environment>-<name>"`, at most 200 characters, so
every sub-resource name stays inside AWS limits. The VPC's `Name` tag is the rendered name.
Sub-resources override only `Name`:

| Resource | Name |
| --- | --- |
| Subnet | `<rendered>-<tier>-<az name>` |
| Route table | `<rendered>-public`, `<rendered>-private-<az name>`, `<rendered>-intra` |
| Network ACL | `<rendered>-<tier>` |
| Default security group, route table, network ACL | `<rendered>-default` |
| Internet gateway | `<rendered>-igw` |
| Egress-only internet gateway | `<rendered>-eigw` |
| NAT gateway, EIP | `<rendered>-nat-regional`, `<rendered>-nat-<az name>` |
| Endpoint security group (immutable `name`) | `<rendered>-endpoints` |
| Endpoint | `<rendered>-<key or service>` |
| DHCP options | `<rendered>-dhcp` |
| Flow log | `<rendered>-flow-logs` |
| Flow log group | `/aws/vpc/<rendered>/flow-logs` (fixed by the module, not the rendered name) |
| Flow log role | `<rendered>-flow-logs` (the `iam/role` child truncates above 64 characters) |
| Encryption control | `<rendered>-encryption-control` |
| Alarms | `<rendered>-<alarm key>` |

`application` must not start with `sg-` because AWS rejects security group names that start with
it.

**Tags.** `local.tags = merge(var.tags, governance_tags)`: caller tags first, then `Application`,
`Environment`, `Name` and `ManagedBy = "Terraform"`, which cannot be overridden. Subnets also carry
their tier's `subnets.<tier>.tags` (for example `kubernetes.io/role/elb`), under the governance
tags. `tags` plus the 4 governance tags hold at most 46 distinct keys, and so do `tags`, a tier's
tags and the governance tags together on a subnet, leaving room for the stack's `default_tags`.
The children receive `tags` and apply the same governance.

**Defaults** (the same in every environment; `environment` is a label only):

| Setting | Default | Notes |
| --- | --- | --- |
| `ha.multi_az` | `true` | 3 AZs (`ha.az_count = null`). `multi_az = false` gives 1 AZ. |
| AZ selection | First `az_count` of the sorted, opted-in AZ names | `ha.availability_zone_names` pins them in the given order. |
| `nat.mode` | `regional` | One regional NAT gateway that spans the AZs. |
| `nat.address_mode` | `auto` | AWS manages EIPs and expands to new AZs (up to 60 minutes per AZ). |
| `dns.enable_dns_support`, `dns.enable_dns_hostnames` | `true`, `true` | Needed for interface endpoint private DNS and Route 53 private zones. |
| Network Address Usage metrics | On (fixed) | Feeds the `network_address_usage` alarm. |
| `map_public_ip_on_launch` | `false` (fixed) | No subnet assigns public IPs. |
| `ipv6.enabled` | `false` | No IPv6 block, no egress-only internet gateway. |
| `ipv6.egress_tiers` | `["private"]` | Used only when `ipv6.enabled = true`. |
| `assign_ipv6_address_on_creation` | `false` (fixed, IPv6 on) | No subnet auto-assigns IPv6 addresses. |
| Network ACL defaults | See below | Caller rules use 1 to 32699. |
| `dhcp_options.create` | `false` | With `create = true`, `domain_name_servers` defaults to `["AmazonProvidedDNS"]`. |
| `endpoints` | none | Gateway endpoints default to the `private` route tables. |
| `logging.create` | `true` | Flow logs on. |
| `logging.retention_in_days` | `90` | |
| `logging.traffic_type` | `ALL` | |
| `logging.max_aggregation_interval` | `600` | |
| `encryption_control.create` | `false` | `mode` defaults to `monitor`. |
| `alarms.create` | `false` | |

**Route tables.** `public` gets `0.0.0.0/0` to the internet gateway. Each `private-<az_index>`
table gets `0.0.0.0/0` to its NAT: the regional gateway, the zonal gateway in the same AZ
(`per_az`) or the one in AZ index 0 (`single_az`). `intra` has only the local route. `routes`
adds caller routes; a `private` entry is added to every private table. `0.0.0.0/0` is rejected on
`public` and, while NAT is on, on `private` (set `nat.mode = "none"` to own the private default
route, for example through a transit gateway). A regional NAT gateway in auto mode also creates
its own AWS-managed route table with an internet gateway route; that table is not in this module.
With `ipv6.enabled = true`, every route table of each `ipv6.egress_tiers` tier (each
`private-<az_index>` table for `private`) gets `::/0` to the egress-only internet gateway. `public`
gets no IPv6 default route.

**Network ACL defaults.** Rule numbers 32700 to 32766 are reserved for these; caller rules (1 to
32699) are evaluated first, so a caller `deny` takes precedence.

| Tier | Direction | Rule | Allows |
| --- | --- | --- | --- |
| `public`, `private` | Ingress | 32700 | All protocols from `cidr_block` |
| `public`, `private` | Ingress | 32710 | TCP 1024-65535 from `0.0.0.0/0` (return traffic for outbound connections and NAT) |
| `public`, `private` | Ingress | 32720 | UDP 1024-65535 from `0.0.0.0/0` (return traffic) |
| `public`, `private` | Egress | 32700 | All protocols to `0.0.0.0/0` |
| `intra` | Ingress | 32700 | All protocols from `cidr_block` |
| `intra` | Egress | 32700 | All protocols to `cidr_block` |

With `ipv6.enabled = true` the module adds IPv6 rules, each one number above its IPv4 twin:

| Tier | Direction | Rule | Allows |
| --- | --- | --- | --- |
| `public`, `private`; `intra` when in `ipv6.egress_tiers` | Ingress | 32701 | All protocols from the VPC IPv6 /56 |
| `public`, `private`; `intra` when in `ipv6.egress_tiers` | Ingress | 32711 | TCP 1024-65535 from `::/0` (return traffic) |
| `public`, `private`; `intra` when in `ipv6.egress_tiers` | Ingress | 32721 | UDP 1024-65535 from `::/0` (return traffic) |
| `public`, `private`; `intra` when in `ipv6.egress_tiers` | Egress | 32701 | All protocols to `::/0` |
| `intra` not in `ipv6.egress_tiers` | Ingress | 32701 | All protocols from the VPC IPv6 /56 |
| `intra` not in `ipv6.egress_tiers` | Egress | 32701 | All protocols to the VPC IPv6 /56 |

Rule numbers 32701, 32711 and 32721 are inside the reserved range 32700 to 32766, so they cannot
collide with caller rules. `public` and `private` mirror their IPv4 defaults whether or not they
are egress tiers; `public` has no IPv6 route, so its IPv6 rules carry only traffic inside the VPC.

The old defaults that opened SSH, HTTP, HTTPS and DNS from `0.0.0.0/0` are gone: add those as
`nacl.public` rules if a public workload needs them. The `intra` ACL does not allow service
CIDRs, so gateway endpoints default to the `private` route tables only.

**IPv6** (off by default; `ipv6.enabled = true`).

- The VPC gets an Amazon-provided IPv6 /56 (`assign_generated_ipv6_cidr_block`). AWS picks the
  block; it is known only after apply and exported as `ipv6_cidr_block`. A postcondition on the VPC
  checks that the block is a /56.
- Every subnet gets a /64: `cidrsubnet(<VPC /56>, 8, <tier offset> + <AZ index>)`, with offsets
  `public` 0, `private` 64 and `intra` 128 (192 to 255 unused). For a VPC block
  `2001:db8:1234:1a00::/56`: `public-0` is `2001:db8:1234:1a00::/64`, `private-1` is
  `2001:db8:1234:1a41::/64`, `intra-2` is `2001:db8:1234:1a82::/64`. The index depends only on the
  tier and the AZ index, so adding or removing a tier does not renumber the others.
- `assign_ipv6_address_on_creation = false` on every subnet: workloads get IPv6 addresses only when
  they ask for them.
- An egress-only internet gateway (`<rendered>-eigw`) and a `::/0` route in each route table of
  `ipv6.egress_tiers` (default `["private"]`; `private` and `intra` allowed). It is outbound-only:
  the internet cannot open IPv6 connections to the subnets.
- `public` is not allowed in `ipv6.egress_tiers` and gets no IPv6 default route: public IPv6
  through the internet gateway is out of scope. Public workloads stay IPv4.
- Network ACLs get the IPv6 defaults listed above. Caller `nacl` rules and `routes` stay IPv4 only.
- The endpoint security group stays IPv4 only (TCP 443 from `cidr_block`); interface endpoints are
  reached over IPv4. `dns` is unchanged.
- With `ipv6.enabled = false` the module plans exactly as without the input: no IPv6 attributes
  are set and no IPv6 resources exist.

**Alarms** (off by default; built with `observability/cloudwatch/alarm`). Keys follow the AZ index
(`<n>`, 0-based). There are no NAT alarms when `nat.mode = "none"`; `single_az` has only index 0.
Interface endpoint alarms are not defined. Unknown keys in `alarms.thresholds` or `alarms.disabled`
fail at plan. Periods and the metric-math threshold are an inference (spec OQ13).

| Key | Namespace and metric | Dimensions | Statistic, period, evaluation | Default threshold | Missing data |
| --- | --- | --- | --- | --- | --- |
| `network_address_usage` | `AWS/EC2` `NetworkAddressUsage` | `Per-VPC Metrics` = VPC ID | Maximum, 86,400 s, 1 of 1 | `> 50000` (quota 64,000) | not breaching |
| `nat_error_port_allocation_<n>` | `AWS/NATGateway` `ErrorPortAllocation` | `NatGatewayId`; regional also `AvailabilityZone` | Maximum, 300 s, 3 of 3 | `> 0` | not breaching |
| `nat_packets_drop_<n>` | `PacketsDropCount / (PacketsInFromSource + PacketsInFromDestination) * 100` | as above | Sum per metric, 300 s, 3 of 3 | `> 0.01` (percent) | not breaching |

A `check` warns when `alarms.create = true` and `alarms.sns_topic_arn` is null.

**Backup and recovery.** No backup vault: a VPC is configuration, and AWS Backup does not list VPC
resources among its supported types (standard 3.2 exemption). Recovery is re-applying this module.
Flow log data is kept in the log group for `logging.retention_in_days` (default 90).

**High availability.** `ha.multi_az = true` (default) spreads every tier over 3 AZs. The regional
NAT gateway serves every AZ; `per_az` gives each AZ its own zonal NAT gateway; `single_az` is a
single point of failure for egress and suits only non-critical stacks. `route53/resolver` and most
multi-AZ services need at least two AZs.

**Failure modes.**

| What fails | Alarm | What to do |
| --- | --- | --- |
| NAT port exhaustion to a single destination | `nat_error_port_allocation_<n>` | Spread destinations or add EIPs (regional `manual` mode or more addresses). |
| NAT drops packets | `nat_packets_drop_<n>` | Check the AWS Health Dashboard; open a support case if it persists. |
| Address space close to the NAU quota | `network_address_usage` | Free unused ENIs and endpoints or split workloads. |
| AZ outage with `single_az` NAT | none | Private subnets lose egress until the AZ recovers; use `regional` or `per_az`. |
| Disabled or deleted KMS key | none (key check fails the next plan) | Flow log delivery stops. Re-enable the key; key association can take up to five minutes. |
| Flow log role not yet propagated (first apply) | none | Re-run `terraform apply` (IAM eventual consistency). |

### Security & Compliance Guardrails

- **Encryption at rest.** The flow log group, the module's only resource with encryption at rest,
  is encrypted with `kms_key_arn`, which is required even when `logging.create = false`. There is
  no AWS owned or AWS managed key fallback. CloudWatch Logs takes the key ARN only, so the input
  accepts `arn:<partition>:kms:<region>:<account>:key/<36-character key ID>` or
  `key/mrk-<32 hex>`; key IDs and aliases fail at plan. The module never creates a key, key
  policy, alias or grant.
- **Inline key check** (`data.tf`, standard 3.3). Postconditions on `data.aws_kms_key.this`:
  enabled; `key_manager = CUSTOMER`; `key_spec` in `["SYMMETRIC_DEFAULT"]` (CloudWatch Logs
  supports only symmetric keys); `key_usage = ENCRYPT_DECRYPT`; key in the caller's account; and,
  specific to this module, the key's partition and Region equal the provider's, because the logs
  service principal must be in the key's Region. The check runs on every plan, also with logging
  off. No data source returns a key policy, so the module cannot verify the statements below. The
  `log-group` child repeats the same check.
- **Default resources locked down.** The default security group is adopted with no rules, the main
  route table with no routes and the default network ACL with no rules (deny all). Every module
  subnet is associated with its tier route table and ACL. Adopting the default security group in
  an existing VPC removes its rules.
- **Public exposure is opt-in.** No subnet maps public IPs on launch or auto-assigns IPv6
  addresses. The public ACL opens only the VPC CIDR and ephemeral return ports; inbound service
  ports from the internet are caller `nacl` rules. IPv6 egress goes through an egress-only internet
  gateway, which does not accept inbound connections, and `public` never gets an IPv6 default
  route. Security groups for workloads are the consumers' own.
- **Endpoints.** Interface endpoints get a module-owned security group with one TCP 443 ingress rule
  from `cidr_block` and no egress rule (Terraform removes AWS's default allow-all egress rule).
  `bucket_arns` on the S3 gateway endpoint renders a policy limited to those buckets; without it
  the AWS full-access default policy stays. A restricted S3 policy breaks ECR image pulls unless
  the ECR layer bucket (`arn:aws:s3:::prod-<region>-starport-layer-bucket`) is listed. Endpoint
  policies are checked at plan for JSON form, a `Principal` in every statement and the 20,480
  character limit, and at plan time against the service's policy support.
- **IAM.** The flow log role (through `security/iam/role`) trusts `vpc-flow-logs.amazonaws.com`
  only, with `StringEquals aws:SourceAccount = <account>` and `ArnLike aws:SourceArn =
  arn:<partition>:ec2:<region>:<account>:vpc-flow-log/*`. Its inline policy grants
  `logs:CreateLogGroup` and `logs:DescribeLogStreams` on the log group ARN, and
  `logs:CreateLogStream` and `logs:PutLogEvents` on `<log group ARN>:log-stream:*`.
  **`*` case:** `logs:DescribeLogGroups` is granted on `*` because the API does not support
  resource-level permissions. `permissions_boundary_arn` is passed to the role. No guardrails
  (SCP, RCP or deny statements) are added.
- **Secrets.** The module takes no secrets. Flow logs hold traffic metadata (addresses, ports,
  actions); they are encrypted and kept 90 days by default.
- **Plan-time validation** (standard 8.9). Each rule fails at plan with a message naming the values
  given, and each has an `expect_failures` test:
  V1 `cidr_block` valid IPv4 network form, /16 to /28; V2 not overlapping 0.0.0.0/8, 127.0.0.0/8,
  169.254.0.0/16 or 224.0.0.0/4 (the ranges the AWS VPC CIDR blocks page lists as not allowed);
  V3 warning (check) for 172.17.0.0/16; V4 multi-AZ needs 2+ AZs, single AZ exactly 1; V5 pinned AZ names unique and
  matching `az_count`; V6 AZ count not above the Region's available AZs and pinned names available
  (data postconditions); V7 at least one tier; V8 one CIDR per AZ per tier, each /16 to /28 in
  network form; V9 every subnet inside `cidr_block` and no overlaps; V10 tag counts (at most 46
  distinct keys counting the 4 governance tags, per resource and per subnet tier) and key rules;
  V11 NAT mode and address mode values; V12 `per_az` and `single_az` need a public tier and
  any NAT needs a private tier; V13 no `eip_allocation_ids` with regional auto, IDs match
  `^eipalloc-`; V14 EIP keys are AZs that get a NAT EIP (precondition); V15 one destination and one
  target per route, target ID formats, unique destinations, defined tiers only; V16 no
  `0.0.0.0/0` on public, or on private while NAT is on; V17 `gateway_id` is a `vgw-`; V18 rule
  numbers 1 to 32766, not 32700 to 32766, unique per tier and direction; V19 action and
  `cidr_block`; V20 protocol and its ports or ICMP fields; V21 at most 40 rules per tier and
  direction including the IPv4 and (with `ipv6.enabled`) IPv6 defaults; V22 DHCP options; V23
  gateway keys and tiers; V24 `bucket_arns` rules and partition (precondition); V25 policy JSON, `Principal`, length; V26
  interface tier, service keys, at most 50; V27 private DNS needs both DNS attributes; V28 policy
  support (data postcondition); V29 retention, traffic type, aggregation interval; V30
  `log_format` at most 8,192 characters (unverified limit, spec OQ14); V31 encryption control
  mode, exclusions only with `enforce`, `enforce` with a module internet gateway, NAT gateway or
  egress-only internet gateway needs the matching exclusion (inference, spec OQ9); V32
  `ipv6.egress_tiers` non-empty when IPv6 is on; V33 `ipv6.egress_tiers` holds only `private` and
  `intra` (`public` rejected); V34 `ipv6.egress_tiers` names defined tiers when IPv6 is on. Late
  checks (data postconditions): endpoint service available in every VPC AZ for interface endpoints
  and a private DNS name when private DNS is on. Apply-time check (resource postcondition): the
  VPC's IPv6 block is a /56 when IPv6 is on.
  The endpoint service lookup itself fails when a service is not offered with that type.
- **AWS references.** VPC security best practices
  <https://docs.aws.amazon.com/vpc/latest/userguide/vpc-security-best-practices.html>; network ACLs
  <https://docs.aws.amazon.com/vpc/latest/userguide/vpc-network-acls.html>; NAT gateways
  <https://docs.aws.amazon.com/vpc/latest/userguide/vpc-nat-gateway.html>; flow logs to CloudWatch
  Logs <https://docs.aws.amazon.com/vpc/latest/userguide/flow-logs-cwl.html>; CloudWatch Logs KMS
  encryption <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/encrypt-log-data-kms.html>;
  VPC quotas <https://docs.aws.amazon.com/vpc/latest/userguide/amazon-vpc-limits.html>;
  egress-only internet gateways
  <https://docs.aws.amazon.com/vpc/latest/userguide/egress-only-internet-gateway.html>; VPC CIDR
  blocks <https://docs.aws.amazon.com/vpc/latest/userguide/vpc-cidr-blocks.html>; adding IPv6 to a
  VPC <https://docs.aws.amazon.com/vpc/latest/userguide/vpc-migrate-ipv6.html>. The pages
  for regional NAT gateways, Network Address Usage and VPC Encryption Controls are in the same
  VPC user guide; their exact URLs were not re-checked in this pass.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` (`aws_nat_gateway.availability_mode`, `aws_vpc_encryption_control`) |

Validated against `hashicorp/aws` **6.75.0** with Terraform 1.17.3. The unit tests use run
`state_key` and so need Terraform 1.11 or later; the module itself needs 1.9. The module declares no
`provider` block and no `region` input; the calling stack's provider sets the Region. Child
modules: `observability/cloudwatch/log-group`, `security/iam/role`,
`observability/cloudwatch/alarm` (same repository and release).

## Usage Examples

### Minimal Working Example

```hcl
module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "core"
  kms_key_arn = module.kms.arn
  cidr_block  = "10.0.0.0/16"

  subnets = {
    public  = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"] }
    private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
  }
}
```

The minimal example takes six inputs, one more than the standard's three to five: subnet CIDRs
are explicit by design (no IPAM).

### Complete Production Example

```hcl
module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application              = "orders"
  environment              = "prod"
  name                     = "core"
  kms_key_arn              = module.kms.arn
  permissions_boundary_arn = var.permissions_boundary_arn
  cidr_block               = "10.20.0.0/16"

  tags = { CostCentre = "platform" }

  ha = { multi_az = true, az_count = 3 }

  subnets = {
    public  = { cidrs = ["10.20.0.0/24", "10.20.1.0/24", "10.20.2.0/24"], tags = { "kubernetes.io/role/elb" = "1" } }
    private = { cidrs = ["10.20.16.0/20", "10.20.32.0/20", "10.20.48.0/20"], tags = { "kubernetes.io/role/internal-elb" = "1" } }
    intra   = { cidrs = ["10.20.64.0/24", "10.20.65.0/24", "10.20.66.0/24"] }
  }

  nat  = { mode = "per_az" }
  ipv6 = { enabled = true, egress_tiers = ["private"] }

  routes = {
    private = { onprem = { destination_cidr_block = "192.168.0.0/16", transit_gateway_id = var.transit_gateway_id } }
    intra   = { onprem = { destination_cidr_block = "192.168.0.0/16", transit_gateway_id = var.transit_gateway_id } }
  }

  nacl = {
    public = {
      https = { rule_number = 100, protocol = "tcp", rule_action = "allow", cidr_block = "0.0.0.0/0", from_port = 443, to_port = 443 }
      http  = { rule_number = 110, protocol = "tcp", rule_action = "allow", cidr_block = "0.0.0.0/0", from_port = 80, to_port = 80 }
    }
  }

  dhcp_options = { create = true, domain_name = "ec2.internal" }

  endpoints = {
    gateway = {
      s3       = {}
      dynamodb = { route_table_tiers = ["private", "intra"] }
    }
    interface = {
      services = { ssm = {}, ssmmessages = {}, ec2messages = {}, logs = {}, "ecr.api" = {}, "ecr.dkr" = {} }
    }
  }

  logging            = { retention_in_days = 365 }
  encryption_control = { create = true, mode = "monitor" }
  alarms             = { create = true, sns_topic_arn = var.alarm_topic_arn }
}
```

Runnable copies, including the `security/kms` key with statement KP1, live in `examples/minimal`
and `examples/complete`. Replace `<version>` with the release tag your stack pins.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the rendered name and the `Application` tag. Letters, digits, `. _ -`; must not start with `sg-`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; last part of the rendered name. Letters, digits, `. _ -`. Rendered name at most 200 characters. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric KMS key ARN (ARN only) in the caller's account, Region and partition. Encrypts the flow log group. Required even with logging off. | `string` | **Required** | Yes |
| `cidr_block` | VPC IPv4 CIDR in network form, /16 to /28, not in 0.0.0.0/8, 127.0.0.0/8, 169.254.0.0/16, 224.0.0.0/4. ForceNew. | `string` | **Required** | Yes |
| `subnets` | `public`, `private`, `intra`, each null or `{ cidrs, tags }`: one CIDR per AZ in AZ order, /16 to /28, inside `cidr_block`, no overlaps; `tags` extra tags for that tier's subnets. At least one tier. | `object({...})` | **Required** | Yes |
| `tags` | Additional tags. At most 46 distinct keys counting the 4 governance tags (with a tier's tags on subnets); keys 1 to 128 characters, not `aws:`; values at most 256. Governance tags win. | `map(string)` | `{}` | No |
| `permissions_boundary_arn` | IAM policy ARN set as the flow log role's permissions boundary. | `string` | `null` | No |
| `ha` | `multi_az` (default `true`), `az_count` (null: 3 when multi-AZ, 1 otherwise), `availability_zone_names` (null; pins AZs in order). | `object({...})` | `{}` | No |
| `ipv6` | `enabled` (`false`), `egress_tiers` (`["private"]`; non-empty set of defined tiers from `private` and `intra` when enabled). See the IPv6 section. | `object({...})` | `{}` | No |
| `nat` | `mode` (`regional` default, `per_az`, `single_az`, `none`), `address_mode` (`auto` default or `manual`; regional only), `eip_allocation_ids` (AZ name to `eipalloc-...`; not with regional auto). | `object({...})` | `{}` | No |
| `routes` | `public`, `private`, `intra`: maps of key (`^[a-z0-9][a-z0-9_-]{0,63}$`) to a route with exactly one of `destination_cidr_block`, `destination_prefix_list_id` and exactly one of `nat_gateway_id`, `transit_gateway_id`, `vpc_peering_connection_id`, `gateway_id` (`vgw-`), `network_interface_id`, `vpc_endpoint_id`, `core_network_arn`. Defined tiers only. | `object({...})` | `{}` | No |
| `nacl` | `public`, `private`, `intra`: maps of key to `{ rule_number (1 to 32699), egress (false), protocol (-1, tcp, udp, icmp or 0 to 255), rule_action (allow or deny), cidr_block (required), from_port, to_port, icmp_type, icmp_code }`. At most 40 rules per direction including defaults. | `object({...})` | `{}` | No |
| `dns` | `enable_dns_support`, `enable_dns_hostnames`; both default `true`. | `object({...})` | `{}` | No |
| `dhcp_options` | `create` (`false`), `domain_name`, `domain_name_servers` (`["AmazonProvidedDNS"]`, at most 4), `ntp_servers` (at most 4), `netbios_name_servers` (at most 4), `netbios_node_type` (`"1"`, `"2"`, `"4"`, `"8"` or null). | `object({...})` | `{}` | No |
| `endpoints` | `gateway`: map keyed `s3` or `dynamodb` of `{ route_table_tiers (["private"]), bucket_arns (s3 only, not with policy), policy }`. `interface`: `{ subnet_tier ("private"), private_dns_enabled (true), services (map keyed by service name such as `ecr.api`, at most 50, each `{ policy }`) }`. Policies: JSON with a `Principal` in every statement, at most 20,480 characters. | `object({...})` | `{}` | No |
| `logging` | `create` (`true`), `retention_in_days` (`90`; CloudWatch Logs values or 0), `traffic_type` (`ALL`, `ACCEPT`, `REJECT`), `max_aggregation_interval` (`600` or `60`), `log_format` (null; at most 8,192 characters). | `object({...})` | `{}` | No |
| `encryption_control` | `create` (`false`), `mode` (`monitor` or `enforce`), and eight booleans (`false`): `internet_gateway_exclusion`, `egress_only_internet_gateway_exclusion`, `nat_gateway_exclusion`, `virtual_private_gateway_exclusion`, `vpc_peering_exclusion`, `lambda_exclusion`, `elastic_file_system_exclusion`, `vpc_lattice_exclusion`. Exclusions only with `enforce`. | `object({...})` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (null), `disabled` (set of keys), `thresholds` (key to number). Keys in the Alarms table. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | VPC ID. | No |
| `arn` | VPC ARN. | No |
| `name` | Rendered name `<application>-<environment>-<name>`. | No |
| `cidr_block` | VPC IPv4 CIDR. | No |
| `ipv6_cidr_block` | Amazon-provided IPv6 /56 (known after apply); null when `ipv6.enabled = false`. | No |
| `kms_key_arn` | The caller's key, read back by the inline key check. Never null. | No |
| `availability_zone_names` | AZ names in index order. | No |
| `subnet_ids` | `map(list(string))` keyed `public`, `private`, `intra` (all present; empty list when unused), IDs in AZ order. | No |
| `route_table_ids` | Same shape; `private` has one per AZ, `public` and `intra` one each. | No |
| `default_security_group_id` | Adopted default security group. | No |
| `internet_gateway_id` | Null without an internet gateway. | No |
| `egress_only_internet_gateway_id` | Null when `ipv6.enabled = false`. | No |
| `nat_gateway_ids` | Keyed `regional` or AZ index; `{}` when `nat.mode = "none"`. | No |
| `nat_public_ips` | Keyed like `nat_gateway_ids`; list of public IPs (regional: per AZ, known after apply). | No |
| `vpc_endpoint_ids` | Keyed `gateway:<key>` and `interface:<service>`; `{}` when none. | No |
| `endpoint_security_group_id` | Null without interface endpoints. | No |
| `dhcp_options_id` | Null when `dhcp_options.create = false`. | No |
| `flow_log_id` | Null when `logging.create = false`. | No |
| `flow_log_group_arn` | Log group ARN without `:*`; null when logging is off. | No |
| `role_arn` | Flow log role ARN; null when logging is off. | No |
| `alarm_arns` | Alarm key to ARN; `{}` when alarms are off. | No |

There is no `endpoint` (a VPC has none) and no `backup_plan_arn` (exempt).

## Caller key policy statements

The module never changes the key policy. Add these when you create the key with `security/kms`.
`<region>` is the VPC's Region (the key must be in it), `<account>` the account ID and `<rendered>`
the rendered name.

| # | Principal | Actions | Conditions | `security/kms` input |
| --- | --- | --- | --- | --- |
| KP1 | `logs.<region>.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | `kms:EncryptionContext:aws:logs:arn` = `arn:<partition>:logs:<region>:<account>:log-group:/aws/vpc/<rendered>/flow-logs` (no `:*`) | `service_principals` entry with `encryption_context` |
| KP2 | The role that runs Terraform (creates the log group with a key) | `kms:DescribeKey` | AWS adds `kms:ViaService = logs.<region>.amazonaws.com` | `key_user_arns`, or the role's IAM policy |
| KP3 | The flow log role (`role_arn` output) | Key-user actions | none | `key_user_arns`. Unconfirmed whether needed (spec OQ10; the sandbox test checks delivery without it) |
| KP4 | Roles that read the flow logs | `kms:Decrypt` | `kms:ViaService = logs.<region>.amazonaws.com` | `decrypt_only_arns` or `key_user_arns` |

Do not put the flow log role in the key policy in the same apply that creates it: the role ARN
must exist first (standard 5, IAM eventual consistency). Apply the VPC, then add KP3 in a second
apply if needed.

## Integration

- VPC-attached modules take `id` and `subnet_ids["private"]` or `subnet_ids["intra"]`, and create
  their own security groups. `route53/zone` (private zones) needs both DNS attributes `true`;
  `route53/resolver` needs two or more AZs.
- Do not add `aws_vpc_endpoint_route_table_association`, `aws_vpc_endpoint_subnet_association` or
  `aws_vpc_endpoint_security_group_association` for this module's endpoints, and do not manage
  rules of the module's route tables, ACLs or security groups elsewhere: inline and standalone
  forms overwrite each other.

## Known caveats and recreation risks

- **AZ list (R1).** Subnets are keyed by AZ index. Changing `ha.az_count`, the pinned names or
  their order, or a new AZ appearing first in the sorted list when names are not pinned, replaces
  subnets and everything in them. Pin `ha.availability_zone_names` in production.
- **`cidr_block` (R2)** is ForceNew: a change recreates the whole network.
- **Regional NAT (R3).** Switching between `auto` and `manual`, or between NAT modes, replaces the
  NAT gateway (egress outage during the switch). Moving an EIP allocation between AZs is not
  supported in one apply; remove it, apply, then add it to the new AZ. Auto mode can take up to 60
  minutes to expand to a new AZ.
- **Default network ACL (R4).** It has no rules, so a subnet created outside the module and left on
  it has no traffic. Removing an `aws_default_*` resource from the module does not restore the AWS
  defaults (R10).
- **Default security group (R5).** Adopting it in an existing VPC removes its rules.
- **Flow logs (R6).** Any change to `logging` other than `retention_in_days` replaces the flow log
  and leaves a short gap in logging.
- **KMS (R7).** A disabled key stops log delivery; the next plan fails the key check. Associating a
  key with a log group can take up to five minutes.
- **ACL and route changes (R9)** apply to every workload in the tier. Deleting a subnet with ENIs in
  it can take up to 20 minutes or fail until the ENIs are gone.
- **Endpoint security group name (R14)** is immutable; renaming the module recreates it.
- **IPv6.** Turning `ipv6.enabled` on in an existing VPC updates the VPC and subnets in place
  (provider 6.75.0 associates the blocks; subnets are not replaced because
  `assign_ipv6_address_on_creation` stays `false`). Turning it off disassociates the VPC block while
  subnets may still hold their /64s; whether this succeeds in one apply is not verified (sandbox).
  If AWS ever assigns a new /56 (off and on again), every subnet /64 changes and the IPv6 network
  ACL rules that name the VPC block are replaced.
- **First apply** can fail while the flow log role propagates; re-run `terraform apply`.

## Cost

NAT gateways are billed per hour and per GB, per AZ for `per_az` (a regional gateway is billed for
each AZ it serves). Interface endpoints are billed per AZ per hour and per GB. Flow logs are billed
per GB ingested and stored. The egress-only internet gateway has no charge; IPv6 data transfer is
billed as EC2 data transfer. Defaults: one regional NAT gateway over three AZs, no interface
endpoints, flow logs `ALL` traffic kept 90 days.

## Quotas and limits

Not checked at plan except where noted; see
<https://docs.aws.amazon.com/vpc/latest/userguide/amazon-vpc-limits.html>.

| Quota | Default |
| --- | --- |
| VPCs per Region | 5 |
| Subnets per VPC | 200 |
| Route tables per VPC | 200 |
| Routes per route table | 500 |
| Network ACLs per VPC | 200 |
| Rules per network ACL per direction | 20, raisable to 40 (40 checked at plan; the module counts IPv4 and IPv6 rules together) |
| Internet gateways per Region | 5 |
| Egress-only internet gateways per Region | 5 (one per VPC) |
| IPv6 CIDR blocks per VPC | 5 (the module uses one) |
| Elastic IP addresses per Region | 5 |
| NAT gateways per AZ | 5 |
| Interface endpoints per VPC | 50 (checked at plan) |
| Gateway endpoints per Region | 20 |
| Endpoint policy size | 20,480 characters (checked at plan) |
| Security groups per Region | 2,500 |
| Rules per security group | 60 |
| Network Address Usage per VPC | 64,000 |
