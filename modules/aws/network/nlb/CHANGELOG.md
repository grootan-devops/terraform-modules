# Changelog

All notable changes to `modules/aws/network/nlb` are recorded here. Releases are tagged
`aws/network/nlb/v<version>` (standard 05).

## Unreleased (0.1.0)

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- New module: one Network Load Balancer with keyed target groups, static attachments, TCP, TLS,
  UDP and TCP_UDP listeners, additional listener certificates, source-IP listener rules
  (dualstack), an optional security group with separate ingress and egress rule resources, and
  alarms through `observability/cloudwatch/alarm` (off by default).
- Defaults: internal, security group on (no rules), deletion protection on, access logs on (a TLS
  listener and a caller-owned bucket are required, or `access_logs.enabled = false`), cross-zone
  and zonal shift off, TLS policy `ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09`, AWS API health
  check defaults (TCP, 30 s, 5 healthy, 2 unhealthy).
- Outputs `access_logs_bucket_policy_statement_json` and `access_logs_key_policy_statement_json`
  for the caller-owned log bucket and key.
- Plan-time validation of every rule in spec section 3.1, each with a negative unit test.
- Tag caps count the 4 mandatory tags: `tags` allows at most 46 distinct keys including
  `Application`, `Environment`, `Name` and `ManagedBy`, and so does each listener's tag set
  (`tags`, the listener's `tags` and the mandatory tags). Each cap has its own negative run.
- Tag key and value rules (as in `compute/ecr`): `tags` and `listeners[*].tags` keys must be 1 to
  128 characters and values at most 256 characters, and `listeners[*].tags` keys must not start
  with `aws:` (any case; `tags` already had this rule). Five negative runs: key too long and value
  too long on each input, and the `aws:` prefix on listener tags.
- Positive tag-cap runs: 42 caller tags (46 keys with the mandatory tags), 40 module tags plus 2
  listener tags, keys repeated across caller, listener and mandatory tags counted once, and a
  128-character key with a 256-character value.
- Unit tests: 148 runs (16 positive, 7 baseline, 125 negative), mock provider only.

### Replacement triggers (for every later release)

- Load balancer (new `dns_name` and `arn`): `application`, `environment` or `name`;
  `network.internet_facing`; removing a subnet; turning `security_group.enabled` on or off;
  decreasing `network.secondary_ips_per_subnet`.
- Target group (created before the old one is deleted): key, `protocol`, `port`, `target_type`,
  `ip_address_type` or `network.vpc_id`.
- Alarms: renaming an alarm key or a target group key recreates its alarms.
