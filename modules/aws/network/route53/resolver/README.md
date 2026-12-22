# AWS Route 53 Resolver Module

Creates Route 53 Resolver endpoints for hybrid DNS in one VPC: an optional inbound endpoint (your
network or other VPCs query this VPC's Resolver) and an optional outbound endpoint (this VPC's
Resolver forwards to your DNS servers), each with a module-owned default-deny security group and
IP addresses in at least two Availability Zones. It creates `FORWARD` and `SYSTEM` rules and
associates them with the VPCs you list, associates rules another account shared with this one,
and turns on query logging (to a KMS-encrypted log group it creates, to your destination, or
through an existing query log config) with optional CloudWatch alarms. It is the DNS hub that
`security/ram` shares rules from and that spoke accounts consume through `shared_rules`.

### Architecture & Managed Resources

This table stands in for the architecture diagram from the standard 11 template.

| Resource | File | Created when |
| --- | --- | --- |
| `aws_route53_resolver_endpoint.this["inbound"]` | `endpoint.tf` | `inbound.create = true` |
| `aws_route53_resolver_endpoint.this["outbound"]` | `endpoint.tf` | `outbound.create = true` |
| `aws_security_group.this["<direction>"]` | `security_group.tf` | One per created endpoint |
| `aws_vpc_security_group_ingress_rule.inbound["<protocol>-<port>-<cidr>"]` | `security_group.tf` | Inbound: each `allowed_cidr_blocks` entry on TCP and UDP 53 (Do53) and TCP 443 (DoH, DoH-FIPS) |
| `aws_vpc_security_group_egress_rule.outbound["<protocol>-<port>-<address>"]` | `security_group.tf` | Outbound: each FORWARD target on TCP and UDP (Do53) or TCP (DoH) at its port |
| `aws_route53_resolver_rule.this["<key>"]` | `rule.tf` | One per `rules` entry |
| `aws_route53_resolver_rule_association.this["<rule key>/<vpc key>"]` | `rule.tf` | One per VPC in `rules[*].vpc_ids` and `shared_rules[*].vpc_ids` |
| `check.forwarding_loop` (warning) | `rule.tf` | Always evaluated |
| `module.query_log_group` (`observability/cloudwatch/log-group`) | `log_group.tf` | `logging.create = true` (default) with no `destination_arn` and no `existing_config_id` |
| `aws_route53_resolver_query_log_config.this` | `query_log.tf` | `logging.create = true` and no `existing_config_id` |
| `aws_route53_resolver_query_log_config_association.this["network" or <key>]` | `query_log.tf` | `logging.create = true`: `network.vpc_id` (key `network`) plus each `logging.vpc_ids` entry |
| `module.alarms` (`observability/cloudwatch/alarm`), `check.alarm_notifications` | `alarms.tf` | `alarms.create = true` |
| `data.aws_caller_identity.current`, `data.aws_partition.current`, `data.aws_region.current`, `data.aws_kms_key.this` | `data.tf` | Always (inline key check, destination check) |
| `data.aws_vpc.this` | `data.tf` | An endpoint is created (tenancy check) |
| `data.aws_subnet.this["<direction>-<index>"]` | `data.tf` | One per endpoint subnet (VPC, family and fixed-address checks) |
| `data.aws_route53_resolver_rule.shared["<key>"]` | `data.tf` | One per `shared_rules` entry |
| `data.aws_route53_resolver_query_log_config.existing` | `data.tf` | `logging.existing_config_id` is set |

**Switches.** There is no top-level `create`. `inbound.create` and `outbound.create` (both `false`),
`logging.create` (`true`) and `alarms.create` (`false`) are per-object switches; `rules` and
`shared_rules` are maps. At least one endpoint or one shared rule is required (V4): a module that
only logs is rejected. A spoke account that only consumes hub rules sets `shared_rules`.

**Owned and referenced resources.** Owned: everything above. Referenced (inputs, never created):
the VPC and subnets (`network`), extra security groups, the KMS key, the alarm SNS topic, rules
shared through RAM, a caller query log destination and an existing query log config. Out of scope:
KMS keys and key policies, RAM shares (`security/ram` shares `rule_arns`), CloudWatch log resource
policies, DNSSEC validation (`aws_route53_resolver_dnssec_config` changes validation on a VPC the
module does not own and can cause an outage; it belongs in `network/vpc` as an opt-in), DNS
Firewall (a separate resource family, a sibling module later), Resolver on Outposts, DNS64, IPv6
internet access, `INBOUND_DELEGATION` endpoints and `DELEGATE` rules (no provider argument in
6.75.0), and SNI on DoH targets. The module manages no account-wide or Region-wide singleton.

**Design decisions** (standard 08):

- **Resources (8.1).** The endpoint, rule, association and query log resources are the current
  provider resources. Security group rules are separate `aws_vpc_security_group_ingress_rule` and
  `aws_vpc_security_group_egress_rule` resources, as the provider recommends.
- **High availability (8.4).** There is no `ha` object. Each endpoint needs 2 to 10 subnets (V5,
  V3) in at least two distinct AZs (endpoint precondition), following the AWS recommendation of IP
  addresses in at least two AZs. Each address is one ENI; add subnets to add capacity.
- **Backup and recovery (3.2, 8.5).** Exempt: Resolver resources are not on the AWS Backup
  feature-availability list and hold no data. Recovery is re-applying the configuration; fix
  inbound addresses with `ip_addresses` so a recreated endpoint keeps them.
- **IP addresses.** Auto-assigned by default. AWS keeps them for the endpoint's life, but a
  replacement changes them, so `endpoint_ip_addresses` exposes them and `ip_addresses` can pin
  them.
- **Logging (3.7, 8.3).** On by default to `/aws/route53resolver/<application>-<environment>-<name>/query-logs`,
  90 days (security-relevant DNS logs; the child's default is 7). `network.vpc_id` is always
  logged.
- **Resilience (8.6).** Failure modes:

| Failure | Alarm | Operator action |
| --- | --- | --- |
| An endpoint ENI is auto-recovering | `<direction>_unhealthy_eni_count` | Wait for recovery; if it persists check the subnet, security group and ENI limits, then open an AWS case. |
| Fewer ENIs operational than configured | `<direction>_healthy_eni_count` | Replace the failed address or subnet if AWS does not recover it. |
| An ENI above 50% or 75% of its query capacity | `<direction>_capacity_status` | Add subnets (addresses), spread clients, avoid connection tracking. |
| Target DNS servers unreachable | none (no per-target metric alarmed) | Check routes, NACLs and the on-premises firewall for the outbound addresses; `target_name_server_metrics` adds per-target metrics. |
| Forwarding loop | `check.forwarding_loop` warning at plan | Make sure the targets do not forward the domain back to the inbound endpoint. |
| Disabled or deleted KMS key | none (key check fails the next plan) | Query log delivery to the module log group stops; re-enable the key. |

### Security & Compliance Guardrails

- **Encryption at rest.** The endpoint, rule, association and query log config schemas have no
  encryption argument. The only resource with encryption at rest is the query log group, which is
  encrypted with `kms_key_arn`. `kms_key_arn` is required even when logging is off or goes to a
  caller destination, and is echoed in the `kms_key_arn` output. CloudWatch Logs takes the key ARN
  only, so the input accepts `arn:<partition>:kms:<region>:<account>:key/<36-character key ID>` or
  `key/mrk-<32 hex>`. The module never creates a key, key policy, alias or grant.
- **Inline key check** (`data.tf`, standard 03 section 3.3). Postconditions on `data.aws_kms_key.this`:
  enabled; `key_manager = CUSTOMER`; `key_spec` in `["SYMMETRIC_DEFAULT"]` (CloudWatch Logs supports
  only symmetric keys); `key_usage = ENCRYPT_DECRYPT`; key in the caller's account. Specific to this
  module: when it creates the log group, the key's partition and Region equal the provider's,
  because the logs service principal is regional. No data source returns a key policy, so the
  module cannot verify the statements below. The `log-group` child repeats the check.
- **Encryption in transit (8.3), deliberate deviation.** Endpoints default to `["Do53"]`, not an
  encrypted protocol. DNS inside a VPC and over Direct Connect or VPN does not need DoH, AWS documents
  a known issue with the source IP that query logs record for DoH and DoH-FIPS inbound endpoints,
  and many on-premises servers do not serve DoH. DoH is opt-in on both endpoints, and DoH-FIPS on
  inbound only. AWS does not allow an inbound endpoint to switch directly from Do53 only to DoH or
  DoH-FIPS only: add the new protocol, apply, then remove Do53.
- **Default-deny security groups.** Each endpoint gets its own group. Terraform removes AWS's
  default allow-all egress rule. The inbound group admits only `inbound.allowed_cidr_blocks` (required,
  no open default) on the DNS ports of its protocols and has no egress. The outbound group has no
  ingress and egresses only to the FORWARD targets (`/32` or `/128`) on their ports. Connection
  tracking applies to these rules; AWS notes it can lower an inbound address to about 1,500 queries
  per second, which the capacity alarm watches. `network.additional_security_group_ids` adds the
  caller's groups to both endpoints.
- **Blast radius.** A rule with domain `"."` or a wrong target breaks DNS for every VPC it is
  associated with. Rules are associated only with the VPCs listed in `vpc_ids`; `{}` creates the
  rule unassociated (to share through RAM). The `forwarding_loop` warning flags FORWARD rules
  associated with the VPC that hosts the inbound endpoint (AWS warns these can loop; the module
  cannot see whether the targets forward back).
- **Cross-account.** Sharing rules is `security/ram`'s job; the module has no principal input. A
  shared rule is checked at plan: `share_status = SHARED_WITH_ME`, owner equal to
  `owner_account_id`, type `FORWARD` or `SYSTEM`. `logging.existing_config_id` consumes a central
  query log config shared through RAM. An S3 destination in another account needs the bucket
  owner's bucket policy for `delivery.logs.amazonaws.com` with `aws:SourceAccount`; the module
  cannot check it.
- **Log delivery permissions.** Resolver delivers query logs as `delivery.logs.amazonaws.com`. The
  module creates no CloudWatch Logs resource policy (the log group child gets no producers).
  CloudWatch Logs adds the delivery permission when the query log config is created, which needs
  `logs:CreateLogDelivery`, `logs:PutResourcePolicy`, `logs:DescribeResourcePolicies` and
  `logs:DescribeLogGroups` on the role that runs Terraform.
- **IAM.** The module creates no role and no policy. `permissions_boundary_arn` does not apply.
  No guardrails (SCP, RCP or deny statements) are added.
- **Secrets.** The module takes no secrets. Query logs hold query names, source addresses and
  responses; they are encrypted and kept 90 days by default.
- **Plan-time validation** (standard 8.9). Each rule fails at plan with a message naming the values
  given, and each has an `expect_failures` test:
  V1 `application` and `name` use `[0-9A-Za-z_-]`, `application` does not start with `sg-`, `name`
  is not all digits, `environment` is `dev`, `staging` or `prod`, and the rendered name plus its
  longest suffix (`-query-logs` or `-<rule key>`) is at most 64 characters; V2 `kms_key_arn` is a
  key ARN; V3 VPC and subnet ID patterns, no duplicate subnets, at most 10 subnets, VPC IDs in
  every `vpc_ids` map; V4 at least one of `inbound.create`, `outbound.create` or `shared_rules`;
  V5 an endpoint has at least 2 subnets; V6 `ip_type` is `IPV4`, `IPV6` or `DUALSTACK`,
  `ip_addresses` is empty or one entry per subnet, each address valid and of a family the
  `ip_type` allows; V7 inbound protocols are one or two of `Do53`, `DoH`, `DoH-FIPS` and never
  `DoH` with `DoH-FIPS`, outbound protocols are `Do53`, `DoH` or both; V8 an inbound endpoint has
  a non-empty `allowed_cidr_blocks` of valid CIDRs of its family; V9 rule type `FORWARD` or
  `SYSTEM`; V10 FORWARD rules need `outbound.create = true`; V11 FORWARD has 1 to 6 targets and
  SYSTEM none, each target sets exactly one of `ip` or `ipv6`, one family per rule, port 1 to
  65535, protocol `Do53` or `DoH`, and a DoH target has an explicit port and `DoH` in
  `outbound.protocols`; V12 rule keys match `^[a-z0-9]([a-z0-9-]{0,18}[a-z0-9])?$` and domains are
  1 to 256 characters; V13 `shared_rules` keys (not reused by `rules`), `rule_id`
  `^rslvr-rr-[0-9a-f]+$`, 12-digit `owner_account_id`, at least one VPC; V14 `destination_arn` and
  `existing_config_id` are mutually exclusive and need `logging.create`, the destination is an S3
  bucket, log group or Firehose ARN, `existing_config_id` matches `^rqlc-[0-9a-f]+$`, retention is a
  CloudWatch Logs value, `logging.vpc_ids` does not use the key `network` or repeat
  `network.vpc_id`; V15 alarm keys in `thresholds` and `disabled` belong to created endpoints; V16
  extra security group IDs match `^sg-`.
  Data-source checks (pre and postconditions): the inline key check; VPC not dedicated tenancy;
  each subnet in `network.vpc_id`; subnet family fits `ip_type` (IPv4 for `IPV4` and
  `DUALSTACK`, an IPv6 CIDR for `IPV6` and `DUALSTACK`); fixed addresses inside their subnet; at
  least two distinct AZs per endpoint; a log group or Firehose destination in the caller's account,
  Region and partition; a shared rule `SHARED_WITH_ME`, owned by `owner_account_id`, of type
  `FORWARD` or `SYSTEM`. Warnings: `forwarding_loop` and `alarm_notifications`. Values known only
  after apply (for example subnets from a VPC created in the same apply) defer these checks to
  apply.
- **AWS references.** Resolver overview
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver.html>; inbound endpoint values
  (security group ports, protocols, DoH logging issue, protocol change rule, two AZs)
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-forwarding-inbound-queries-values.html>;
  outbound endpoint values
  <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-forwarding-outbound-queries-endpoint-values.html>;
  VPC requirements <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-choose-vpc.html>;
  rules <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-rules-managing.html>;
  query logs <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-query-logs.html>;
  monitoring <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/monitoring-resolver-with-cloudwatch.html>;
  quotas <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/DNSLimitations.html>;
  CloudWatch Logs KMS encryption
  <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/encrypt-log-data-kms.html>; vended logs
  permissions <https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/AWS-logs-and-resource-policy.html>;
  Route 53 security <https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/security.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` (`rni_enhanced_metrics_enabled`, `target_name_server_metrics_enabled`) |

Validated against `hashicorp/aws` **6.75.0** with Terraform 1.16.0 (mock provider tests only). The
module declares no `provider` block and no `region` input; the calling stack's provider sets the
Region. Child modules: `observability/cloudwatch/log-group` and `observability/cloudwatch/alarm`
(same repository and release).

## Usage Examples

### Minimal Working Example

```hcl
module "resolver" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/resolver?ref=<version>"

  application = "dns"
  environment = "dev"
  name        = "hub"
  kms_key_arn = module.kms.arn

  network  = { vpc_id = module.vpc.id, subnet_ids = module.vpc.subnet_ids["private"] }
  outbound = { create = true }

  rules = {
    corp = {
      domain_name = "corp.example.com"
      target_ips  = [{ ip = "192.0.2.10" }, { ip = "192.0.2.11" }]
      vpc_ids     = { hub = module.vpc.id }
    }
  }
}
```

The minimal example takes seven inputs, two more than the standard's three to five: an endpoint
needs its network, and an outbound endpoint does nothing without a rule.

### Complete Production Example

```hcl
module "resolver" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/resolver?ref=<version>"

  application = "dns"
  environment = "prod"
  name        = "hub"
  kms_key_arn = module.kms.arn

  tags = { CostCentre = "platform" }

  network = {
    vpc_id                        = module.vpc.id
    subnet_ids                    = module.vpc.subnet_ids["private"]
    additional_security_group_ids = [var.network_security_group_id]
  }

  inbound = {
    create              = true
    protocols           = ["Do53", "DoH"]
    allowed_cidr_blocks = ["192.168.0.0/16"]
    ip_addresses        = [{ ip = "10.20.16.53" }, { ip = "10.20.32.53" }, { ip = "10.20.48.53" }]
  }

  outbound = { create = true, target_name_server_metrics = true }

  rules = {
    corp = {
      domain_name = "corp.example.com"
      target_ips  = [{ ip = "192.168.10.10" }, { ip = "192.168.20.10", port = 5353 }]
      vpc_ids     = var.spoke_vpc_ids
    }
    corp-aws = {
      domain_name = "aws.corp.example.com"
      type        = "SYSTEM"
      vpc_ids     = var.spoke_vpc_ids
    }
  }

  logging = { retention_in_days = 365, vpc_ids = var.spoke_vpc_ids }
  alarms  = { create = true, sns_topic_arn = var.alarm_topic_arn, thresholds = { outbound_capacity_status = 2 } }
}
```

A spoke account consumes the hub's rules after the hub shares them through `security/ram`:

```hcl
module "resolver" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/resolver?ref=<version>"

  application = "dns"
  environment = "prod"
  name        = "spoke"
  kms_key_arn = module.kms.arn
  network     = { vpc_id = module.vpc.id }

  shared_rules = {
    corp = { rule_id = var.corp_rule_id, owner_account_id = var.network_account_id, vpc_ids = { app = module.vpc.id } }
  }

  logging = { existing_config_id = var.central_query_log_config_id }
}
```

Runnable copies, including the `security/kms` key with statement S1, live in `examples/minimal`
and `examples/complete`. Replace `<version>` with the release tag your stack pins.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the rendered name and the `Application` tag. `[0-9A-Za-z_-]`; must not start with `sg-`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; last part of the rendered name. `[0-9A-Za-z_-]`, not all digits. Rendered name plus longest suffix at most 64 characters. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric KMS key ARN (ARN only) in the caller's account (and Region, when the module creates the log group). Encrypts the query log group. Required even with logging off. | `string` | **Required** | Yes |
| `network` | `vpc_id` (required; hosts the endpoints, always logged), `subnet_ids` (`[]`; endpoint subnets when a direction sets none; at most 10, distinct), `additional_security_group_ids` (`[]`; attached to every endpoint). | `object({...})` | **Required** | Yes |
| `tags` | Additional tags. At most 46; keys 1 to 128 characters, not `aws:`; values at most 256. Governance tags win. | `map(string)` | `{}` | No |
| `inbound` | `create` (`false`), `subnet_ids` (null: `network.subnet_ids`), `ip_type` (`IPV4`, `IPV6`, `DUALSTACK`), `protocols` (`["Do53"]`; one or two of `Do53`, `DoH`, `DoH-FIPS`, not `DoH` with `DoH-FIPS`), `allowed_cidr_blocks` (`[]`; required when created), `ip_addresses` (`[]`; one `{ ip, ipv6 }` per subnet), `rni_enhanced_metrics` (`false`). | `object({...})` | `{}` | No |
| `outbound` | `create` (`false`), `subnet_ids`, `ip_type`, `protocols` (`["Do53"]`; `Do53`, `DoH` or both), `ip_addresses`, `rni_enhanced_metrics` (`false`), `target_name_server_metrics` (`false`). | `object({...})` | `{}` | No |
| `rules` | Map of key (`^[a-z0-9]([a-z0-9-]{0,18}[a-z0-9])?$`) to `{ domain_name, type ("FORWARD" or "SYSTEM"), target_ips (list of { ip, ipv6, port, protocol ("Do53") }; 1 to 6 for FORWARD, none for SYSTEM), vpc_ids (map of key to VPC ID; {}) }`. | `map(object({...}))` | `{}` | No |
| `shared_rules` | Map of key to `{ rule_id (rslvr-rr-...), owner_account_id (12 digits), vpc_ids (map of key to VPC ID; at least one) }`. Keys not reused by `rules`. | `map(object({...}))` | `{}` | No |
| `logging` | `create` (`true`), `destination_arn` (null; S3, log group or Firehose ARN), `existing_config_id` (null; `rqlc-...`), `retention_in_days` (`90`; CloudWatch Logs values or 0), `vpc_ids` (`{}`; extra VPCs; key `network` reserved). | `object({...})` | `{}` | No |
| `alarms` | `create` (`false`), `sns_topic_arn` (null), `disabled` (set of keys), `thresholds` (key to number). Keys in the Alarms section. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Outbound endpoint ID, else inbound; null without endpoints. | No |
| `arn` | Outbound endpoint ARN, else inbound; null without endpoints. | No |
| `name` | Rendered name `<application>-<environment>-<name>`. | No |
| `kms_key_arn` | The caller's key, read back by the inline key check. Never null. | No |
| `endpoint_ids` | Endpoint IDs keyed `inbound`, `outbound` (created ones only). | No |
| `endpoint_arns` | Endpoint ARNs keyed `inbound`, `outbound`. | No |
| `endpoint_ip_addresses` | IPv4 addresses per endpoint, keyed by direction. | No |
| `endpoint_ipv6_addresses` | IPv6 addresses per endpoint, keyed by direction. | No |
| `security_group_ids` | Module-owned security group ID per endpoint, keyed by direction. | No |
| `rule_ids` | Rule IDs keyed by `rules` key. | No |
| `rule_arns` | Rule ARNs keyed by `rules` key; feeds `security/ram`. | No |
| `rule_association_ids` | Association IDs keyed `<rule key>/<vpc key>` (rules and shared rules). | No |
| `query_log_config_id` | Module or existing query log config ID; null when logging is off. | No |
| `query_log_config_arn` | Module or existing query log config ARN; null when logging is off. | No |
| `log_group_name` | Module query log group name; null unless the module created it. | No |
| `log_group_arn` | Module query log group ARN without `:*`; null unless the module created it. | No |
| `alarm_arns` | Alarm key to ARN; `{}` when alarms are off. | No |

There is no `endpoint` output (a Resolver endpoint has no URL; the addresses are in
`endpoint_ip_addresses`), no `role_arn` (no role) and no `backup_plan_arn` (exempt). `id` and `arn`
follow the outbound endpoint first because the outbound endpoint carries the rules (spec open
question 1). The service matrix names a single `security_group_id`; this module has one group per
endpoint, so it exports the `security_group_ids` map.

## Alarms

Off by default (`alarms.create = false`). Namespace `AWS/Route53Resolver`, dimension `EndpointId`,
period 300 seconds. Keys exist only for created endpoints; `<direction>` is `inbound` or `outbound`.

| Key | Metric (statistic) | Default threshold | Evaluation | Missing data |
| --- | --- | --- | --- | --- |
| `<direction>_unhealthy_eni_count` | `EndpointUnhealthyENICount` (Maximum) | `>= 1` | 2 of 2 | `notBreaching` |
| `<direction>_healthy_eni_count` | `EndpointHealthyENICount` (Minimum) | `<` the endpoint's IP address count | 2 of 2 | `missing` |
| `<direction>_capacity_status` | `ResolverEndpointCapacityStatus` (Maximum; 1 = over 50%, 2 = over 75%) | `>= 1` | 3 of 3 | `ignore` (AWS maintenance gaps) |

Query volume is not alarmed (it has no universal threshold). Rules, associations and query log
configs publish no metrics. Enhanced and target name server metrics (`rni_enhanced_metrics`,
`target_name_server_metrics`) are published when turned on but not alarmed. Set
`alarms.sns_topic_arn`, or the `alarm_notifications` check warns that nobody is notified.

## Caller key policy statements

The module never changes the key policy. Add these when you create the key with `security/kms`.
`<region>` is the endpoints' Region (the key must be in it when the module creates the log group),
`<account>` the account ID and `<rendered>` the rendered name.

| # | Principal | Actions | Conditions | `security/kms` input |
| --- | --- | --- | --- | --- |
| S1 | `logs.<region>.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | `ArnEquals kms:EncryptionContext:aws:logs:arn` = `arn:<partition>:logs:<region>:<account>:log-group:/aws/route53resolver/<rendered>/query-logs` (no `:*`) | `service_principals` entry with `encryption_context` |
| S2 | The role that runs Terraform (creates the log group with a key) | `kms:DescribeKey` | none | `key_user_arns`, or the role's IAM policy |
| S3 | `delivery.logs.amazonaws.com` | `kms:GenerateDataKey`, `kms:Decrypt` | `StringEquals aws:SourceAccount` = `<account>`; `ArnLike aws:SourceArn` = `arn:<partition>:logs:<region>:<account>:*` | `service_principals`. Only for an S3 `destination_arn` whose bucket is encrypted with this same key |
| S4 | Roles that read the query logs | `kms:Decrypt` | `kms:ViaService = logs.<region>.amazonaws.com` | `decrypt_only_arns` or `key_user_arns` |

Statement S1 is enough for vended-log delivery to the CMK-encrypted group according to the
CloudWatch Logs documentation; the sandbox test confirms it (spec open question 10). The key
policy change takes effect after IAM propagation (standard 05); if the first apply fails to
associate the key with the log group, re-run `terraform apply`.

## Integration

- **Consumes** `network/vpc` (`id`, `subnet_ids["private"]`; the VPC needs DNS support and two or
  more AZs), `security/kms` (`arn`), optionally `integration/sns` (`arn` for `alarms.sns_topic_arn`),
  rules shared through RAM and a central query log config.
- **Produces** `rule_arns` for `security/ram` (the hub shares rules; spokes consume them with
  `shared_rules`), and `endpoint_ip_addresses` for on-premises conditional forwarders and
  firewalls.
- Do not attach extra rules to the module's security groups from outside the module: add a group
  through `network.additional_security_group_ids` instead.
- Do not associate the module's rules with VPCs elsewhere, and do not create another query log
  association of the same destination type for a logged VPC: AWS allows one per destination type
  per VPC, which the module cannot see at plan.

## Known caveats and recreation risks

- **Endpoint replacement.** `direction` and the security groups (`additional_security_group_ids`,
  or a rename that renames the module group) force a new endpoint, and AWS assigns new addresses
  unless `ip_addresses` fixes them. Read them from `endpoint_ip_addresses` and update on-premises
  forwarders. `ip_addresses` and subnets can change in place.
- **Protocol change.** Do53 only to DoH or DoH-FIPS only is rejected by AWS. Go through both.
- **Rule keys.** Renaming a `rules` key replaces the rule and its associations; resolution for the
  domain falls back to the VPC default until the new association exists.
- **Duplicate domains.** Two rules for the same domain on one VPC are not validated (not documented
  in what was read; sandbox open question 13); AWS rejects or resolves them at apply.
- **IPv6 targets.** Whether IPv6 targets need an `IPV6` or `DUALSTACK` outbound endpoint is not
  documented in what was read and is not validated (spec open question 16).
- **Shared rule owner.** The provider documents `owner_id` ambiguously. The module compares it with
  `owner_account_id`; the sandbox test confirms the semantics (spec open question 5). If AWS reports
  the consuming account there, this check must be dropped.
- **Firehose destination.** The Resolver documentation lists Firehose, but the CloudWatch vended
  logs table lists only CloudWatch Logs and S3 for Resolver; the sandbox test confirms Firehose
  (spec open question 7).
- **Fixed addresses.** A fixed address must be inside its subnet (checked) and not one of the five
  addresses AWS reserves in each subnet (not checked).
- **API throttling.** Resolver allows five API requests per second per account per Region. Large
  configurations can hit `Throttling: Rate exceeded`; run `terraform apply -parallelism=4` or lower.
- **Destroy order.** Associations, then rules, then endpoints, then security groups, through
  resource references.
- **IAM eventual consistency.** A key policy written in the same apply may not be effective yet
  (standard 05); re-run the apply.

## Cost

Each endpoint address is an ENI billed per hour (two addresses per endpoint at least), plus a
charge per million queries through the endpoints. Query logs to CloudWatch Logs are billed per GB
ingested and stored. Enhanced and target name server metrics are billed as custom metrics.
Defaults: no endpoints until enabled, query logs kept 90 days, alarms off.

## Quotas and limits

Not checked at plan except where noted; see
<https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/DNSLimitations.html>.

| Quota | Default |
| --- | --- |
| Endpoints per Region | 4 per account (raisable) |
| IP addresses per endpoint | 6 (raisable; the provider accepts 2 to 10, checked at plan) |
| IP addresses per rule | 6 (checked at plan) |
| Rules per Region | 1,000 per account (raisable) |
| Rule to VPC associations per Region | 2,000 per account (raisable) |
| UDP queries per second per endpoint address | 10,000; as low as 1,500 for an inbound address with connection tracking |
| Query log configurations per Region | 20 (raisable) |
| Query log VPC associations per Region | 100 (raisable) |
| Resolver API requests | 5 per second per account per Region |
| Rules per security group | 60 inbound and 60 outbound (each inbound CIDR takes two or three rules) |
