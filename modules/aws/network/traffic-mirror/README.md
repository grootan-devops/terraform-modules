# AWS Traffic Mirror Module

Creates VPC Traffic Mirroring: mirror targets (a Network Load Balancer, an ENI or a Gateway Load Balancer endpoint), filters with keyed ingress and egress rules, and sessions that copy packets from source ENIs to a target through a filter.

### Architecture & Managed Resources

| Resource | Key | Notes |
| --- | --- | --- |
| `aws_ec2_traffic_mirror_target` | `targets` key | Exactly one target type per entry. |
| `aws_ec2_traffic_mirror_filter` | `filters` key | Default action is reject (AWS default). |
| `aws_ec2_traffic_mirror_filter_rule` | `<filter>:<ingress or egress>:<rule key>` | `inbound_rules` map to ingress, `outbound_rules` to egress. |
| `aws_ec2_traffic_mirror_session` | `sessions` key | Source ENI, target key, filter key, session number. |

Referenced, not owned: the source ENIs, the NLB, the ENI target, and the GWLB endpoint. The sensors behind an NLB, and the inspection VPC, belong to other stacks.

Ownership boundary: the module owns the mirror configuration only. Ensure the target's own resources exist and their security groups allow VXLAN (UDP 4789) from the sources (see the target design below).

### Security & Compliance Guardrails

- **No allow-all default.** The AWS default action is reject, so a packet is mirrored only when an accept rule matches it. Every filter must define at least one rule (plan-time check), and the module creates no allow-all filter.
- **Rules are keyed and numbered.** Rule numbers are unique per direction within a filter (plan-time check). Rule keys are stable names, so reordering the map does not renumber rules.
- **Target and filter references are checked.** A session names a target and a filter by key; a missing key fails with the list of valid keys.
- **Source CIDRs and ENI IDs are validated** at plan time as IPv4 CIDRs and ENI IDs.
- **Mirrored traffic is not encrypted by the module.** Mirrored packets travel in VXLAN (UDP 4789) to the target. Keep the target inside the same VPC or a peered VPC over private addressing, and restrict its security group to the sources. Do not send mirrored traffic over the internet. The stated target design is: NLB or GWLB endpoint in the inspection VPC, private subnets only, security group allowing UDP 4789 from the source VPC CIDRs.
- **No KMS.** Traffic mirroring has no encryption-at-rest key. The module takes no `kms_key_arn`.
- **No IAM roles.**

Official sources: [VPC Traffic Mirroring](https://docs.aws.amazon.com/vpc/latest/mirroring/what-is-traffic-mirroring.html), [filter rules](https://docs.aws.amazon.com/vpc/latest/mirroring/traffic-mirroring-considerations.html), [targets](https://docs.aws.amazon.com/vpc/latest/mirroring/traffic-mirroring-targets.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

## Usage Examples

The examples reference the module at `?ref=<version>`; replace it with the release tag the stack pins.

### Minimal Working Example

See [`examples/minimal`](examples/minimal/main.tf): one NLB target, one filter, one session.

### Complete Production Example

See [`examples/complete`](examples/complete/main.tf): two targets, two filters with explicit reject rules, sessions from three ENIs.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. Rendered name `<application>-<environment>-<name>`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Name within the application and environment. | `string` | **Required** | Yes |
| `tags` | Caller tags. Governance tags win on collision. | `map(string)` | `{}` | No |
| `targets` | Keyed targets: exactly one of `network_load_balancer_arn`, `network_interface_id`, `gateway_load_balancer_endpoint_id`; `description`. | `map(object({...}))` | `{}` | No |
| `filters` | Keyed filters: `description`, `network_services`, `inbound_rules` and `outbound_rules` (keyed rules with `rule_number`, `rule_action`, `protocol`, CIDRs, port ranges). Each filter needs at least one rule. | `map(object({...}))` | `{}` | No |
| `sessions` | Keyed sessions: `network_interface_id`, `target` (key), `filter` (key), `session_number`, `packet_length`, `virtual_network_id`, `description`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `filter_ids` | Filter IDs keyed by `filters` key. | No |
| `target_ids` | Target IDs keyed by `targets` key. | No |
| `session_ids` | Session IDs keyed by `sessions` key. | No |

No `id` or `arn` baseline output: the module has no single primary resource. No `kms_key_arn` output: the module takes no key.

## Known caveats and recreation risks

- **Keys are identity.** Renaming a key in `filters`, `targets` or `sessions` recreates that resource and stops mirroring for that session until apply completes.
- **Changing a rule's number or action** replaces that rule.
- **Session numbers are unique per source ENI.** Two sessions on one ENI must differ in `session_number`; this is checked at plan.
- **Source is an ENI in v1.** Subnet-wide sources are deferred; list the ENIs.
- **Quotas.** Sessions per ENI, filter rules per filter and targets per account are AWS quotas; see the [Traffic Mirroring quotas](https://docs.aws.amazon.com/vpc/latest/mirroring/traffic-mirroring-limits.html) page. Not checked at plan.

## Cost

Traffic mirroring is billed per session per ENI-hour and per GB mirrored. See the [VPC pricing](https://aws.amazon.com/vpc/pricing/) page.
