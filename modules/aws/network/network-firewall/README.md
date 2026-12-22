# AWS Network Firewall Module

Creates a VPC-attached AWS Network Firewall: the firewall with one endpoint per mapped subnet
(Availability Zone), its firewall policy, the stateless and stateful rule groups the policy uses,
the logging configuration and, for CloudWatch Logs destinations, the log groups. Every resource that
supports encryption at rest uses the caller's customer managed KMS key. The module returns the
endpoint ID per AZ so the stack can route each AZ's traffic through its own endpoint.

### Architecture & Managed Resources

![Architecture](architecture.svg)

**Scope.** One resource family: `aws_networkfirewall_*` for a firewall attached to a VPC. Primary
resource: `aws_networkfirewall_firewall`.

| Resource | Owned or referenced | Created when |
| --- | --- | --- |
| `aws_networkfirewall_firewall` | Owned | Always |
| `aws_networkfirewall_firewall_policy` | Owned | Always (a firewall needs exactly one policy) |
| `aws_networkfirewall_rule_group` | Owned, `for_each` over `rule_groups` | One per `rule_groups` entry |
| `aws_networkfirewall_logging_configuration` | Owned | `logging.create` (default `true`) |
| `aws_cloudwatch_log_group` | Owned, `for_each` over log types | `logging.create` and the log type's destination is `CloudWatchLogs` (the default) |
| `aws_cloudwatch_metric_alarm` | Owned, `for_each` over alarm keys | `alarms.create` (default `false`) |
| `data.aws_kms_key`, `data.aws_caller_identity` | Inline key check (standard 03 section 3.3) | Always |
| `data.aws_subnet` | Contract check on each mapped subnet | Always |
| KMS key | Referenced: `kms_key_arn` | Caller creates it with `security/kms` |
| VPC and firewall subnets | Referenced: `firewall.vpc_id`, `firewall.subnet_mappings` | Caller (`network/vpc`) |
| Shared or AWS managed rule groups | Referenced: `policy.stateful_rule_group_references`, `policy.stateless_rule_group_references` | Caller |
| TLS inspection configuration | Referenced: `policy.tls_inspection_configuration_arn` | Caller |
| S3 bucket, Firehose delivery stream | Referenced by name in `logging.destinations` | Caller (encrypted with its own customer managed key) |
| Route tables and routes to the endpoints | Not managed | Caller, using the `endpoint_ids` output |

Out of scope: transit gateway-attached firewalls (`transit_gateway_id`, `availability_zone_mapping`),
VPC endpoint associations, creating TLS inspection configurations, Route 53 resolved IP validation,
IP set references to managed prefix lists, stateless custom actions (publish-metric actions), Next
Generation policies and TLS session holding. Domain lists accept `TLS_SNI` and `HTTP_HOST` targets
only; `AWS_ROUTE_53_RESOLVED_DOMAIN` needs resolved IP validation, which the module does not set.

**Rendered names** (standard 12). Inputs are length-bounded so every name fits the 128-character
Network Firewall limit (`^[a-zA-Z0-9-]+$`) without truncation.

| Resource | Name | Max length |
| --- | --- | --- |
| Firewall | `<application>-<environment>-<name>` | 73 |
| Firewall policy | `<rendered>-policy` | 80 |
| Rule group | `<rendered>-<key>-<6-char MD5 of type and capacity>` | 121 |
| Log group | `/aws/network-firewall/<rendered>/<alert\|flow\|tls>` | 101 |
| Alarm | `<rendered>-<alarm key>` | 105 |

Rule group `type` and `capacity` force replacement. Their hash is part of the name and rule groups use
`create_before_destroy`, so a replacement group is created and attached to the policy before the old
one is deleted (a rule group in use cannot be deleted).

**Defaults and switches** (the same in every environment; `environment` is a label only).

| Setting | Default | Why |
| --- | --- | --- |
| `firewall.delete_protection` | `true` | Prevents deleting a firewall that carries traffic. Set `false` and apply before a destroy. |
| `firewall.subnet_change_protection` | `true` | Prevents accidental endpoint removal. Set `false` in the same apply that changes `subnet_mappings`. |
| `firewall.firewall_policy_change_protection` | `false` | The module owns the policy; a policy rename (new `name`) must be able to re-associate. |
| `ha.min_availability_zones` | `2` | Multi-AZ by default. |
| `policy.stateful_rule_order` | `STRICT_ORDER` | AWS recommended; rules evaluate in the order written. |
| `policy.stateful_default_actions` | `aws:drop_established`, `aws:alert_established` | Default deny for traffic no rule passes, with an alert log; established-flow actions let domain lists see the TLS SNI or HTTP host. |
| `policy.stateless_default_action`, `stateless_fragment_default_action` | `aws:forward_to_sfe` | Every packet the stateless rules do not decide reaches the stateful engine. |
| `policy.stream_exception_policy` | `DROP` | AWS default. |
| `policy.tcp_idle_timeout_seconds` | `350` | AWS default. |
| `logging.create` | `true` | Logging on by default (standard 08 section 8.3). |
| `logging.destinations` | `ALERT` and `FLOW` to CloudWatch Logs | Module-owned log groups, encrypted with `kms_key_arn`. |
| `logging.retention_in_days` | `365` | Retention of module-owned log groups. |
| `alarms.create` | `false` | Standard 03 section 3.1. |

**Alarms.** Each alarm runs a CloudWatch Metrics Insights query,
`SELECT SUM(<metric>) FROM "AWS/NetworkFirewall" WHERE FirewallName = '<rendered>'`, over 5-minute
periods, so one alarm covers every endpoint and engine of the firewall. Missing data is not breaching.

| Key | Metric | Default threshold (per 5 min) | Periods | Action when it fires |
| --- | --- | --- | --- | --- |
| `other_dropped_packets` | `OtherDroppedPackets` | `> 0` | 1 | Throttling or other non-rule drops. Check traffic per AZ against the 100 Gbps per-AZ endpoint limit, spread load across AZs, open an AWS Support case if it continues. |
| `invalid_dropped_packets` | `InvalidDroppedPackets` | `> 100` | 3 | Packets failed validation. Check for asymmetric routing (each AZ must route both directions through its own endpoint) and the sending client. |
| `stream_exception_policy_packets` | `StreamExceptionPolicyPackets` | `> 100` | 3 | Midstream traffic. Check asymmetric routing, endpoint or AZ failover, and idle TCP flows above `policy.tcp_idle_timeout_seconds`. |

**High availability.** Network Firewall creates one endpoint in each mapped subnet; each subnet must be
in a different AZ (checked at plan time from `data.aws_subnet`). The module requires at least
`ha.min_availability_zones` (default 2) mappings. Route each AZ's traffic to the endpoint in the same AZ
(`endpoint_ids[az]`): an endpoint failure then affects only its own AZ, and cross-AZ routing does not
add asymmetric paths.

**Backup and recovery.** Exempt (standard 03 section 3.2): AWS Backup does not support Network
Firewall resources, and the firewall holds no data. The whole configuration is code; recovery is a
re-apply of the same module version. Logs are retained by `logging.retention_in_days` (CloudWatch Logs)
or by the caller's bucket or stream settings.

**Failure modes.**

| What fails | Effect | Alarm | Operator action |
| --- | --- | --- | --- |
| Caller's KMS key disabled, deleted or its grant revoked | AWS: endpoints encrypted with the key drop all packets | None from this module; monitor key state in the KMS stack | Re-enable the key; a deleted key requires recreating the firewall, policy and rule groups |
| Endpoint throughput above 100 Gbps in one AZ | Excess traffic dropped | `other_dropped_packets` | Spread traffic across AZs |
| Asymmetric or cross-AZ routing | Packets dropped as invalid or midstream | `invalid_dropped_packets`, `stream_exception_policy_packets` | Fix routes so each AZ uses its own endpoint both ways |
| Rule group capacity too small | Update rejected by AWS | Plan-time check for 5-tuple and stateless groups | Raise `capacity` (the group is replaced before the old one is deleted) |
| Destroy with `delete_protection = true` | Destroy fails | None | Set `delete_protection = false`, apply, then destroy |
| Logging destination missing or not writable | Logging configuration apply fails | None | Create the bucket or stream first and allow log delivery (see Security) |

**Quotas** ([AWS Network Firewall quotas](https://docs.aws.amazon.com/network-firewall/latest/developerguide/quotas.html)).
Fixed quotas the module checks at plan time: rule group capacity 1 to 30,000; at most 20 stateful and
20 stateless rule groups per policy; at most 30,000 capacity units of each type reserved by the module's
groups in one policy; a Suricata rule of at most 8,192 characters and a rules string of at most
2,000,000 bytes. Account quotas the module cannot check (standard 08 section 8.9): 5 firewalls,
20 firewall policies, 50 stateful and 50 stateless rule groups per account per Region (adjustable);
50 VPC endpoint associations per firewall per AZ; 100 Gbps per AZ per firewall.

**Sources** (standard 08 section 8.7). Provider argument references for
`aws_networkfirewall_firewall`, `aws_networkfirewall_firewall_policy`, `aws_networkfirewall_rule_group`
and `aws_networkfirewall_logging_configuration` (hashicorp/aws v6.75.0, `website/docs/r/`), checked
against `terraform providers schema -json` for 6.75.0. AWS Network Firewall Developer Guide:
[quotas](https://docs.aws.amazon.com/network-firewall/latest/developerguide/quotas.html),
[rule group capacity](https://docs.aws.amazon.com/network-firewall/latest/developerguide/nwfw-rule-group-capacity.html),
[strict rule evaluation order](https://docs.aws.amazon.com/network-firewall/latest/developerguide/suricata-rule-evaluation-order.html),
[domain list rule groups](https://docs.aws.amazon.com/network-firewall/latest/developerguide/stateful-rule-groups-domain-names.html),
[encryption at rest](https://docs.aws.amazon.com/network-firewall/latest/developerguide/kms-encryption-at-rest.html),
[logging to CloudWatch Logs](https://docs.aws.amazon.com/network-firewall/latest/developerguide/logging-cw-logs.html),
[S3](https://docs.aws.amazon.com/network-firewall/latest/developerguide/logging-s3.html) and
[Firehose](https://docs.aws.amazon.com/network-firewall/latest/developerguide/logging-kinesis.html),
[CloudWatch metrics](https://docs.aws.amazon.com/network-firewall/latest/developerguide/monitoring-cloudwatch.html).
Security: [Security in AWS Network Firewall](https://docs.aws.amazon.com/network-firewall/latest/developerguide/security.html) and the [AWS Network Firewall best practices guide](https://aws.github.io/aws-security-services-best-practices/guides/network-firewall/).

### Security & Compliance Guardrails

- **Encryption at rest is mandatory.** `kms_key_arn` is required, non-null, and checked inline: enabled,
  customer managed, key spec `SYMMETRIC_DEFAULT` (Network Firewall supports symmetric keys only),
  key usage `ENCRYPT_DECRYPT`, and in the caller's account. The firewall, the policy and every rule group
  use `encryption_configuration { type = "CUSTOMER_KMS" }` with the key ARN; module-owned log groups use
  `kms_key_id`. The module creates no key, alias, key policy or grant; there is no AWS owned key fallback.
- **Key policy statements the caller adds** (through `security/kms` when it creates the key):
  1. The principal that applies this module (key user), so Network Firewall can create its grant and
     validate the key: `kms:DescribeKey`, `kms:GenerateDataKey`, `kms:Decrypt`; and
     `kms:CreateGrant`, `kms:ListGrants`, `kms:RevokeGrant` with condition
     `Bool kms:GrantIsForAWSResource = true`. Network Firewall's grant goes to
     `network-firewall.<region>.amazonaws.com` for `Decrypt`, `GenerateDataKey` and `RetireGrant`,
     constrained to the encryption context `aws:network-firewall:resource-id`.
  2. CloudWatch Logs, when any destination is `CloudWatchLogs`: service principal
     `logs.<region>.amazonaws.com`, actions `kms:Encrypt*`, `kms:Decrypt*`, `kms:ReEncrypt*`,
     `kms:GenerateDataKey*`, `kms:Describe*`, with condition `ArnLike
     kms:EncryptionContext:aws:logs:arn = arn:<partition>:logs:<region>:<account>:log-group:/aws/network-firewall/<rendered>/*`.
  3. S3 or Firehose destinations are encrypted with the caller's own key on the bucket or stream (the
     module cannot verify it). For an SSE-KMS bucket, that key's policy allows
     `delivery.logs.amazonaws.com` `kms:GenerateDataKey*` and `kms:Decrypt` with `aws:SourceAccount` = the
     account and `aws:SourceArn` = `arn:<partition>:logs:<region>:<account>:*`. Network Firewall does not
     support AWS managed keys on the bucket.
- **Default deny.** Strict rule order with `aws:drop_established` drops any established flow no rule
  passes; stateless traffic is forwarded to the stateful engine by default.
- **Logging on by default** (ALERT and FLOW) to encrypted, retained log groups.
- **No IAM role** is created, so `permissions_boundary_arn` does not apply. The principal that applies
  the module needs `logs:CreateLogDelivery`, `logs:GetLogDelivery`, `logs:UpdateLogDelivery`,
  `logs:DeleteLogDelivery`, `logs:ListLogDeliveries` on `*` (AWS requires `*` for these), plus
  `logs:PutResourcePolicy`, `logs:DescribeResourcePolicies`, `logs:DescribeLogGroups` for CloudWatch
  Logs; S3 `GetBucketPolicy`/`PutBucketPolicy` on the bucket (or a pre-set bucket policy); or
  `iam:CreateServiceLinkedRole` and `firehose:TagDeliveryStream` for Firehose (AWS logging pages above).
- **Contracts checked at plan time** (standard 08 sections 8.2 and 8.9): VPC, subnet and ARN formats;
  every mapped subnet is in `firewall.vpc_id`, in a distinct AZ, and has IPv6 when `DUALSTACK` is asked;
  referenced rule groups must be stateful or stateless rule group ARNs of the right type.
- **No public exposure**: the module creates no internet-facing resource. No secrets are taken or stored.
- **Tags**: the four mandatory tags (`Application`, `Environment`, `Name`, `ManagedBy`) are merged last on
  every taggable resource; `tags` plus those four must total 46 keys or fewer.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws (`hashicorp/aws`) | >= 6.75.0 |

Validated against Terraform 1.17.3 and `hashicorp/aws` 6.75.0. The module has no `provider` block and
no `region` input; the calling stack's provider sets the Region.

## Usage Examples

### Minimal Working Example

```hcl
module "network_firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/network-firewall?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "egress"
  kms_key_arn = module.kms.arn

  firewall = {
    vpc_id = "vpc-0123456789abcdef0"
    subnet_mappings = {
      a = { subnet_id = "subnet-0123456789abcdef0" }
      b = { subnet_id = "subnet-0123456789abcdef1" }
    }
  }
}
```

### Complete Production Example

```hcl
module "network_firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/network-firewall?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "egress"
  kms_key_arn = module.kms.arn

  firewall = {
    vpc_id = "vpc-0123456789abcdef0"
    subnet_mappings = {
      a = { subnet_id = "subnet-0123456789abcdef0" }
      b = { subnet_id = "subnet-0123456789abcdef1" }
      c = { subnet_id = "subnet-0123456789abcdef2" }
    }
    firewall_policy_change_protection = true
    enabled_analysis_types            = ["TLS_SNI", "HTTP_HOST"]
  }

  ha = { min_availability_zones = 3 }

  policy = {
    stream_exception_policy = "REJECT"
    home_net_cidrs          = ["10.0.0.0/16"]
    stateful_rule_group_references = {
      botnet = {
        arn      = "arn:aws:network-firewall:eu-west-1:aws-managed:stateful-rulegroup/ThreatSignaturesBotnetStrictOrder"
        priority = 1
      }
    }
  }

  rule_groups = {
    block-ssh-in = {
      type     = "STATELESS"
      capacity = 10
      priority = 10
      stateless_rules = [{
        priority          = 1
        action            = "aws:drop"
        protocols         = [6]
        sources           = ["0.0.0.0/0"]
        destination_ports = [{ from_port = 22, to_port = 22 }]
      }]
    }
    allowed-domains = {
      type     = "STATEFUL"
      capacity = 100
      priority = 20
      domain_list = {
        generated_rules_type = "ALLOWLIST"
        target_types         = ["TLS_SNI", "HTTP_HOST"]
        targets              = [".amazonaws.com", "api.example.com"]
      }
      ip_sets = { HOME_NET = ["10.0.0.0/16"] }
    }
    ntp-out = {
      type     = "STATEFUL"
      capacity = 10
      priority = 30
      stateful_rules = [{
        action           = "PASS"
        protocol         = "NTP"
        source           = "$HOME_NET"
        destination_port = "123"
        sid              = 1000
      }]
    }
    suricata = {
      type         = "STATEFUL"
      capacity     = 50
      priority     = 40
      rules_string = file("${path.module}/rules/egress.rules")
      port_sets    = { WEB_PORTS = ["443", "8443"] }
    }
  }

  logging = {
    retention_in_days = 400
    destinations = {
      ALERT = {}
      FLOW  = { type = "S3", bucket_name = "shop-prod-nfw-flow-logs", prefix = "flow" }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:shop-prod-ops"
  }
}

resource "aws_route" "protected_to_firewall" {
  for_each = {
    "eu-west-1a" = "rtb-0123456789abcdef0"
    "eu-west-1b" = "rtb-0123456789abcdef1"
    "eu-west-1c" = "rtb-0123456789abcdef2"
  }

  route_table_id         = each.value
  destination_cidr_block = "0.0.0.0/0"
  vpc_endpoint_id        = module.network_firewall.endpoint_ids[each.key]
}
```

Runnable copies are in `examples/minimal` and `examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | Application name; 1 to 32 lowercase letters, digits or hyphens. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Firewall name within the application; 1 to 32 lowercase letters, digits or hyphens. | `string` | **Required** | Yes |
| `kms_key_arn` | ARN or key ID of the customer managed symmetric key for the firewall, policy, rule groups and log groups. | `string` | **Required** | Yes |
| `firewall` | `vpc_id`, `subnet_mappings` (map of `{ subnet_id, ip_address_type = "IPV4" }`, one per AZ, at least one), `description`, `delete_protection` (`true`), `subnet_change_protection` (`true`), `firewall_policy_change_protection` (`false`), `enabled_analysis_types` (`TLS_SNI`, `HTTP_HOST`; default none). | `object({...})` | **Required** | Yes |
| `ha` | `min_availability_zones` (default `2`): the fewest subnet mappings accepted. | `object({...})` | `{}` | No |
| `policy` | `stateless_default_action` and `stateless_fragment_default_action` (`aws:forward_to_sfe`), `stateful_rule_order` (`STRICT_ORDER`), `stateful_default_actions` (`aws:drop_established`, `aws:alert_established`; STRICT_ORDER only), `stream_exception_policy` (`DROP`), `tcp_idle_timeout_seconds` (`350`, 60 to 6000), `home_net_cidrs`, `tls_inspection_configuration_arn`, `stateful_rule_group_references` (map of `{ arn, priority, override_action }`), `stateless_rule_group_references` (map of `{ arn, priority }`), `description`. | `object({...})` | `{}` | No |
| `rule_groups` | Map keyed by a 1 to 40 character label. Each: `type` (`STATEFUL`/`STATELESS`), `capacity` (1 to 30000), `priority`, `description`, exactly one of `rules_string`, `domain_list` (`{ generated_rules_type, target_types, targets }`), `stateful_rules` (list of `{ action, protocol, source, source_port, direction, destination, destination_port, sid, rule_options }`) or `stateless_rules` (list of `{ priority, action, protocols, sources, destinations, source_ports, destination_ports, tcp_flags }`); `ip_sets` and `port_sets` (stateful only). | `map(object({...}))` | `{}` | No |
| `logging` | `create` (`true`), `retention_in_days` (`365`), `enable_monitoring_dashboard` (`false`), `destinations`: map keyed by `ALERT`, `FLOW`, `TLS` of `{ type = "CloudWatchLogs" \| "S3" \| "KinesisDataFirehose", bucket_name, prefix, delivery_stream_name }`. | `object({...})` | `{ destinations = { ALERT = {}, FLOW = {} } }` | No |
| `alarms` | `create` (`false`), `sns_topic_arn`, `disabled` (alarm keys), `thresholds` (map of alarm key to number). | `object({...})` | `{}` | No |
| `tags` | Additional tags; the four mandatory tags win on conflict. 42 keys or fewer. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the firewall (its ARN). | No |
| `arn` | ARN of the firewall. | No |
| `name` | Firewall name; the `FirewallName` metric dimension. | No |
| `kms_key_arn` | ARN of the caller's KMS key, read back from KMS. Never null. | No |
| `endpoint_ids` | Map of AZ name to firewall endpoint ID, from `firewall_status.sync_states`. Use as `vpc_endpoint_id` in each AZ's routes. Known after apply. Module-specific. | No |
| `policy_arn` | ARN of the firewall policy. Module-specific. | No |
| `rule_group_arns` | Map of `rule_groups` key to rule group ARN. Module-specific. | No |
| `log_group_arns` | Map of log type to module-owned log group ARN. Module-specific. | No |
| `alarm_arns` | Map of alarm key to alarm ARN; empty when alarms are off. | No |

## Known caveats

- `endpoint_ids` is known only after apply. Routes that use it are planned with unknown targets on the
  first apply; key them by AZ name as in the example so `for_each` keys stay known.
- `capacity` and `type` of a rule group cannot change in place; a change replaces the group (new name
  hash) and updates the policy. `name` changes replace the firewall, policy and rule groups.
- AWS accepts a TLS inspection configuration only when the policy is created and does not allow removing
  it, so set `policy.tls_inspection_configuration_arn` on the first apply.
- Rule group capacity is checked against the rules for 5-tuple and stateless groups. Suricata strings
  and domain lists are checked by AWS at apply; size their capacity for growth.
