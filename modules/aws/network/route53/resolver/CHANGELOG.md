# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

First release of `network/route53/resolver`, written to the AWS module standard and validated
against `hashicorp/aws` 6.75.0 with Terraform 1.16.0 (mock provider tests only).

### Added

- Optional inbound and outbound Route 53 Resolver endpoints (`inbound.create`, `outbound.create`),
  each with 2 to 10 IP addresses from caller subnets in at least two AZs, `IPV4`, `IPV6` or
  `DUALSTACK`, optional fixed addresses, and Do53 by default (DoH and, inbound only, DoH-FIPS
  opt-in).
- A module-owned security group per endpoint with default-deny rules: inbound admits only
  `inbound.allowed_cidr_blocks` on TCP and UDP 53 (and TCP 443 for DoH); outbound egresses only
  to FORWARD rule targets. Rules are separate `aws_vpc_security_group_*_rule` resources.
- `FORWARD` and `SYSTEM` rules (`rules`) associated with caller-listed VPCs, and association of
  rules another account shared through RAM (`shared_rules`), checked for `SHARED_WITH_ME`, the
  declared owner and the rule type.
- Query logging on by default for `network.vpc_id` and `logging.vpc_ids`, to a log group created
  through `observability/cloudwatch/log-group` (encrypted with `kms_key_arn`, 90-day retention,
  no log resource policy), to a caller S3, log group or Firehose destination, or through an
  existing query log config.
- Alarms per created endpoint through `observability/cloudwatch/alarm`, off by default:
  `<direction>_unhealthy_eni_count`, `<direction>_healthy_eni_count`,
  `<direction>_capacity_status`.
- The inline key check (standard 03 section 3.3), plus the key's Region and partition when the
  module creates the log group.
- Plan-time validations V1 to V16, data-source checks (subnet VPC, AZ spread, address family, fixed
  addresses inside their subnets, VPC tenancy, destination account and Region, shared rule status,
  owner and type) and two warning checks (`forwarding_loop`, `alarm_notifications`).

### Recreation risks

- Changing an endpoint's direction, security groups (`network.additional_security_group_ids`) or
  renaming the module (security group names) replaces the endpoint. AWS then assigns new IP
  addresses unless `ip_addresses` fixes them; update on-premises forwarders and firewalls from the
  `endpoint_ip_addresses` output.
- Renaming a `rules` key replaces the rule and its associations: DNS for that domain falls back to
  the VPC's default resolution until the new association exists.
- Changing `logging.destination_arn` or `existing_config_id` replaces the query log config or its
  associations, with a short gap in query logs.
- An inbound endpoint cannot move directly from Do53 only to DoH or DoH-FIPS only; add the new
  protocol first, apply, then remove Do53.
