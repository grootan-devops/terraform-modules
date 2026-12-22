# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

Breaking rewrite of `network/vpc` to the AWS module standard. No `moved` or `removed` blocks are
provided: plan for recreation of the resources listed below before upgrading an existing VPC.

### Breaking changes

- Provider floor `hashicorp/aws >= 6.75.0`, no upper bound (was `>= 6.0.0, < 7.0.0`).
- `name` is required and the rendered name is always `<application>-<environment>-<name>` (the
  optional-name branch is gone). `environment` accepts only `dev`, `staging` or `prod`.
- Governance tags (`Application`, `Environment`, `Name`, `ManagedBy = "Terraform"`) now win over
  caller tags; `ManagedBy` is new. The subnet `Tier` tag is gone; use `subnets.<tier>.tags`.
  `tags` plus the 4 governance tags hold at most 46 distinct keys (so at most 42 caller keys that
  are not governance keys), and `tags`, a tier's tags and the governance tags together hold at
  most 46 on a subnet, leaving room for the stack's `default_tags`.
- `kms_key_arn` is a required key ARN checked inline (enabled, customer managed, symmetric,
  `ENCRYPT_DECRYPT`, same account, same Region and partition). The `cloudwatch_logs` object and
  its `kms_key_arn` override are removed.
- `cloudwatch_logs` is replaced by `logging` (`create`, `retention_in_days`, `traffic_type`,
  `max_aggregation_interval`, `log_format`).
- `aws_availability_zone_names`, `public_subnet_cidrs`, `private_subnet_cidrs` and
  `intra_subnet_cidrs` are replaced by `ha` (`multi_az`, `az_count`, `availability_zone_names`;
  AZs from the data source by default) and `subnets` (`public`, `private`, `intra`, each
  `{ cidrs, tags }` or absent).
- `private_subnet_internet_gateway` and `intra_subnet_internet_gateway` are removed; only the
  public tier routes to the internet gateway.
- `nat.enabled` is removed; `nat.mode = "none"` turns NAT off. The default is now a regional NAT
  gateway in `auto` mode (AWS-managed EIPs); `nat.address_mode = "manual"` gives the old
  one-EIP-per-AZ regional behaviour.
- `additional_routes` (untyped lists) is replaced by typed `routes` maps keyed by a stable key.
- `nacl` changes from untyped lists merged over defaults to typed maps with checks. Default rules
  no longer open SSH, HTTP, HTTPS or DNS from `0.0.0.0/0`; they allow the VPC CIDR and TCP and UDP
  ephemeral return ports only. Default rules use numbers 32700 to 32766.
- `dhcp_options.enabled` becomes `dhcp_options.create`; `netbios_node_type` is a string.
- `vpc_endpoints` is replaced by `endpoints` (`gateway` keyed `s3` or `dynamodb`, `interface` with
  `services`). Gateway endpoints default to the private route tables only (were all tiers). The S3
  endpoint is created whenever the `s3` key is set; `bucket_arns` (ARNs, not names) restricts its
  policy. `subnet_indices` is removed.
- Outputs `vpc_id`, `public_subnets`, `private_subnets` and `intra_subnets` are replaced by `id` and
  `subnet_ids` (`map(list(string))`), plus the outputs listed in the README.

### Added

- Opt-in IPv6 (`ipv6`, off by default; with `enabled = false` the plan is unchanged). With
  `ipv6.enabled = true`: an Amazon-provided /56 on the VPC (output `ipv6_cidr_block`); a /64 per
  subnet at `cidrsubnet(<VPC /56>, 8, <tier offset> + <AZ index>)` with offsets `public` 0,
  `private` 64, `intra` 128, and `assign_ipv6_address_on_creation = false`; an egress-only
  internet gateway `<rendered>-eigw` (output `egress_only_internet_gateway_id`) with a `::/0`
  route in every route table of `ipv6.egress_tiers` (default `["private"]`; `private` and `intra`
  allowed, `public` rejected and given no IPv6 default route); IPv6 network ACL defaults at rule
  numbers 32701, 32711 and 32721. New checks V32 to V34; V21 counts the IPv6 default rules; V31
  needs `egress_only_internet_gateway_exclusion` in `enforce` mode when the egress-only gateway
  exists; a VPC postcondition checks the IPv6 block is a /56. The unit tests now use run
  `state_key` (Terraform 1.11 or later).
- Internet gateway only when a public tier exists or NAT is on.
- Network Address Usage metrics on; alarms (`network_address_usage`,
  `nat_error_port_allocation_<n>`, `nat_packets_drop_<n>`) through
  `observability/cloudwatch/alarm`, off by default.
- Flow log group through `observability/cloudwatch/log-group` and flow log role through
  `security/iam/role` with confused-deputy trust conditions and `permissions_boundary_arn`.
- Optional VPC Encryption Controls (`encryption_control`, off by default).
- Plan-time validation of every input (V1 to V34 in the README) and the inline key check.
- `ignore_changes = [subnet_ids]` on the default network ACL.

### Recreation on upgrade

- Every subnet (`aws_subnet.public[*]`, `private[*]`, `intra[*]` become `aws_subnet.this["<tier>-<n>"]`),
  route table, route, route table association, network ACL, ACL rule and ACL association is
  replaced, which interrupts traffic in the VPC. The VPC itself moves from `aws_vpc.main` to
  `aws_vpc.this` and is replaced too, so in practice the whole network is recreated: migrate
  workloads to a new VPC instead of upgrading in place, or use `terraform state mv` at your own
  risk.
- NAT gateways and their EIPs are replaced (new public IPs). Allow-lists that use the old NAT
  addresses must be updated.
- The flow log, its log group and its role are replaced; the old log group and its data are
  deleted on destroy, and logging has a gap during the switch.
- Endpoints and the endpoint security group are replaced; the security group name becomes
  `<rendered>-endpoints`.
- Known recreation triggers after upgrade: changing `cidr_block`; changing the AZ list, count or
  order; switching NAT mode or address mode; any `logging` change other than
  `retention_in_days`; renaming the module (endpoint security group name).

### Design notes

- The single optional objects (`aws_internet_gateway.this`, `aws_egress_only_internet_gateway.this`,
  `aws_flow_log.this`, `module.flow_log_group`, `module.flow_log_role` and `module.alarms`) use
  `count = <switch> ? 1 : 0`, so their addresses end in `[0]`. Standard 05 requires `for_each`
  for collections keyed by stable strings; these are not collections, and the alarms themselves
  use `for_each` over their keys inside `observability/cloudwatch/alarm` (standard 03). Moving
  them to `for_each` over `["this"]` would only change addresses, so they stay on `count`.
- V2 (`cidr_block` must not overlap 0.0.0.0/8, 127.0.0.0/8, 169.254.0.0/16 or 224.0.0.0/4)
  matches the list of CIDR blocks the AWS VPC CIDR blocks page says cannot be used for a VPC
  (<https://docs.aws.amazon.com/vpc/latest/userguide/vpc-cidr-blocks.html>); the README no longer
  marks it unverified.
