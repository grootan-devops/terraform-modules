# AWS Traffic Mirroring Module

Copies the packets of network interfaces and sends them to a monitoring or security tool, with AWS VPC Traffic
Mirroring. Nothing runs on the source instance.

It has three parts, each optional:

- **targets**: where the copies go: a network interface, a Network Load Balancer or a Gateway Load Balancer endpoint.
- **filters**: which packets are copied.
- **sessions**: which network interface is copied, through which filter, to which target.

With only the required inputs it creates nothing.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `network` |
| Create it | Only while you look for a problem, or for a security tool that reads packets |
| Price while idle | Each mirrored network interface by the hour |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `targets[*].network_load_balancer_arn` | `network/load-balancer` `arn` | The tool, behind a load balancer |
| `targets[*].gateway_load_balancer_endpoint_id` | `network/vpc-endpoint` `ids` | The tool in another VPC or account |
| `sessions[*].target_id` | `network/traffic-mirror` `target_ids` | A target of another call or account |
| `sessions[*].filter_id` | `network/traffic-mirror` `filter_ids` | A filter of another call or account |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

| Output | Goes to |
| --- | --- |
| `filter_ids` | `network/traffic-mirror` `sessions[*].filter_id` |
| `target_ids` | `network/traffic-mirror` `sessions[*].target_id` |

## Values by environment

It costs the same in every environment, so remove the sessions when you are done. `packet_length` keeps only the headers.

## Architecture & Managed Resources

```mermaid
flowchart LR
  targets[targets] --> target["aws_ec2_traffic_mirror_target.this[key]"]
  filters[filters] --> filter["aws_ec2_traffic_mirror_filter.this[key]"]
  filters --> rule["aws_ec2_traffic_mirror_filter_rule.this[filter/direction/rule]"]
  filter -->|traffic_mirror_filter_id| rule
  sessions[sessions] --> session["aws_ec2_traffic_mirror_session.this[key]"]
  target -->|traffic_mirror_target_id| session
  filter -->|traffic_mirror_filter_id| session
  outside[target_id, filter_id] --> session
  target -->|target_arns| ram[security/ram]
  alarms[alarms] --> alarm[observability/cloudwatch/alarm]
  alarm --> topic[Your SNS topic]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_ec2_traffic_mirror_target.this["<key>"]` | One per entry | `targets` |
| `aws_ec2_traffic_mirror_filter.this["<key>"]` | One per entry | `filters` |
| `aws_ec2_traffic_mirror_filter_rule.this["<filter>/<direction>/<rule>"]` | One per rule | `filters[*].ingress_rules`, `.egress_rules` |
| `aws_ec2_traffic_mirror_session.this["<key>"]` | One per entry | `sessions` |
| `terraform_data.session_target["<key>"]` | One per entry | Replaces the session when its target is replaced |
| Alarms, through `observability/cloudwatch/alarm` | Two per session with `source_instance` | `alarms` |

AWS gives these resources no name, so the `Name` tag is `<application>-<environment>-<name>-<key>`.

### Choosing inputs

| You need | Use |
| --- | --- |
| A tool on one instance | `targets` with `network_interface_id` |
| A fleet of tools, the choice for production | `network_load_balancer_arn` or `gateway_load_balancer_endpoint_id` |
| A tool owned by the security team | A call with `targets` in its account, shared with `security/ram`; `target_id` in the sessions |
| One filter for many calls in one account | A call with `filters` only; `filter_id` in the sessions |
| DNS queries to the AWS resolver | `network_services = ["amazon-dns"]` |
| Only the headers | `packet_length` |
| Two tools on one interface | Two sessions with different `session_number` |

**No rule means that nothing is copied.** A filter without rules and without `network_services` mirrors no packet, and
a filter without `egress_rules` mirrors no outgoing packet. To copy everything, add one `accept` rule for `0.0.0.0/0` in
each direction, and one for `::/0` if you use IPv6.

Rules:

- The lowest `rule_number` that matches decides. At most 10 rules in a filter.
- `source_cidr_block` and `destination_cidr_block` are IPv4 or IPv6, both of the same family.
- Ports need `protocol` 6 (TCP) or 17 (UDP).
- Each packet is copied once. With several sessions, the first `session_number` whose filter matches wins.

### Which instances can be a source

The source is a network interface of type `interface`: of an EC2 instance, or of an Amazon RDS or ElastiCache resource.
The instance type decides:

| Instance | Source |
| --- | --- |
| Virtualized types of the [supported families](https://docs.aws.amazon.com/vpc/latest/mirroring/what-is-traffic-mirroring.html): Nitro v2, v3 and v4 families such as `t3`, `t4g`, `m5`, `m6i`, `m7i`, `c5`, `c6i`, `c7g`, `r5`, `r6i`, `r7g`, and `m4`, `c4`, `r4` | Yes |
| **Nitro v5**, such as `m8g`, `c8g`, `r8g`, `c7gn`, `i8g` | **No** |
| **Nitro v6**, such as `m8i`, `c8i`, `r8i`, `m8a`, `c8a` | **No** |
| `t2` and other families that are not in the list | No |
| Bare metal | Only Nitro v2 |

Check the list before you pick an instance type, and before you change the type of a source: the session stays, copies
nothing and is billed.

A target instance can be of any type that can run your tool.

### What the target needs

| Target | Needs |
| --- | --- |
| All | A tool that reads VXLAN. A security group that allows **UDP 4789** from the source. A route from the source to the target |
| Network Load Balancer | A **UDP listener on port 4789**. Without it, mirroring fails with no error. A target group health check on a TCP port. Cross-zone load balancing is recommended |
| Gateway Load Balancer endpoint | A Gateway Load Balancer with healthy appliances. It takes at most 8500 byte packets |
| Network interface | It cannot be a source at the same time. Out of order packets are less likely than with a load balancer |

### MTU

VXLAN adds 54 bytes (IPv4) or 74 bytes (IPv6). A packet that is then larger than the MTU of the path is cut. Set the MTU
of the source that much below the MTU of the target: at most 8947 bytes with IPv4. With `packet_length`, use at least 35
(IPv4) or 55 (IPv6).

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | **Targets** only. The tool account creates the target and shares its ARN with `security/ram`. The source account creates the filter and the session with `target_id`. Sharing with accounts, not with users or roles |
| Create it in another Region | `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not supported by AWS: source and target are in one Region. One call for each Region |

Across accounts or VPCs you also need the network path: VPC peering in the same Region, a transit gateway, or a Gateway
Load Balancer endpoint. The complete example uses `network/vpc-peering`. In a shared VPC, the owner and the participant
each manage only their own sessions and targets. A filter cannot be shared.

### Alarms

Off by default. AWS has no metric for a session. The metrics of mirroring belong to the **source instance**, so a session
needs `source_instance = { id = ... }` to get alarms. They count for all interfaces of that instance. Two sessions of
one instance give two equal alarms: set `source_instance` on one of them.

| Key | Metric (`AWS/EC2`) | Fires when | Default threshold |
| --- | --- | --- | --- |
| `<session>_skipped_in` | `NetworkSkipMirrorIn` | More bytes than the threshold were not copied in 5 minutes, because other traffic came first | 0 |
| `<session>_skipped_out` | `NetworkSkipMirrorOut` | The same for outgoing packets | 0 |

For the health of the tool, use the alarms of `network/load-balancer`.

### What this module cannot set

None known. Checked with provider 6.75.0 on 2026-12-23.

### What Terraform does not show

- A deleted source interface: AWS deletes the session, and the next plan creates it again or fails.
- A deleted load balancer or instance behind a target: AWS stops the mirroring of its sessions.

### Cost

- AWS bills **each mirrored interface for each hour** while a session exists, also when the source is stopped or its
  type is changed to an unsupported one. The pricing page counts interfaces and the user guide counts sessions. In the
  pricing example of AWS one mirrored interface costs USD 0.015 an hour (us-east-2, read on 2026-12-23).
- Data transfer between zones, and the processing of the load balancer or endpoint.
- The tool instances.

Prices: <https://aws.amazon.com/vpc/pricing/>

## Security & Compliance Guardrails

- **Mirrored packets are the real data**, with everything that is not encrypted by the application. Limit who can create
  sessions and who can reach the target.
- **VXLAN does not encrypt.** Keep the path private: the same VPC, peering, a transit gateway or an endpoint.
- Open UDP 4789 on the target only to the source ranges.

### Baseline features

| Point | Behaviour |
| --- | --- |
| Deletion protection | Not supported by Traffic Mirroring, and it holds no data |
| Backup and recovery | Nothing to back up: apply again |
| KMS encryption | Not applicable: nothing is stored |
| Encryption in transit | Not supported: VXLAN is not encrypted. Use private paths only |
| Logs | Not applicable: the tool that gets the packets is the record |
| Alarms and alerts | Dropped mirrored traffic of the source instance, off by default. No events to alert on |
| IAM | No role is created |
| Public access | None |
| High availability | Use a load balancer target with tools in two zones |
| Secrets | None |
| Cost | Hourly while sessions exist. Nothing grows |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23
Traffic Mirroring was on none of the AWS maintenance, sunset or shutdown lists.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

1. The security account builds a tool instance, a Network Load Balancer with a UDP 4789 listener, a Gateway Load
   Balancer with its endpoint, and three targets. It shares them with the workload account.
2. The two VPCs are peered.
3. The workload account builds the source instance, its own local tool, a shared DNS filter, a topic for alarms, and the
   sessions.

All IDs are placeholders, also the AMI. It expects sharing in the organization to be on (`security/ram`,
`enable_organization_sharing`). The appliances behind the Gateway Load Balancer are not part of it.

Not in one example together: a target takes one of its three fields, and a session takes `target` or `target_id`, and
`filter` or `filter_id`. The example shows each of them.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `targets` | Key to `{ network_interface_id, network_load_balancer_arn, gateway_load_balancer_endpoint_id, description }`, exactly one of the first three. | `map(object({...}))` | `{}` | No |
| `filters` | Key to `{ description, network_services = [], ingress_rules = {}, egress_rules = {} }`. A rule is `{ rule_number, rule_action, source_cidr_block, destination_cidr_block, protocol, source_port_range, destination_port_range, description }`, a port range `{ from_port, to_port }`. | `map(object({...}))` | `{}` | No |
| `sessions` | Key to `{ network_interface_id, session_number, target or target_id, filter or filter_id, packet_length, virtual_network_id, description, source_instance = { id } }`. | `map(object({...}))` | `{}` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |

The keys of `targets`, `filters` and `sessions` start with a letter, then lower case letters, digits and hyphens.

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `target_ids` | Key to target ID. For `sessions[*].target_id`, also in another account. | No |
| `target_arns` | Key to target ARN. For `resource_arns` of `security/ram`. | No |
| `filter_ids` | Key to filter ID. For `sessions[*].filter_id` of another call. | No |
| `session_ids` | Key to session ID. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm. | No |

There is no single `id` or `arn`: the module has no one main resource.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| Any field of a target | **Replaces the target and its sessions.** AWS allows a load balancer or interface in only one target, so the old one goes first. Mirroring stops for a moment |
| `description` of a filter | **Replaces the filter and its rules.** The new ones are created first, then the sessions move to them |
| Rules, `network_services` | In place |
| Renaming a rule key and keeping its `rule_number` | Can fail while both rules exist. Apply again |
| `network_interface_id` of a session | **Replaces the session** |
| `target` of a session | **Replaces the session** |
| Filter, number or description of a session, and `target_id` | In place |
| Removing `packet_length` or `virtual_network_id` | No change: AWS keeps the last value. To reset it, remove the session and add it in a second apply |
| Renaming a key | Replaces that resource |
| `application`, `environment`, `name`, `tags` | Tags only |

### Traps

- **Targets:** as many as you like, up to 10,000 per account, of all three kinds that AWS knows. A session has one target. To
  send the same traffic to more, give the interface up to three sessions.
- **Mirrored traffic counts against the bandwidth of the source instance** and is dropped first. A small instance with
  much traffic loses copies.
- Inbound packets that the security group or network ACL of the source drops are not copied.
- ARP, DHCP, instance metadata, NTP and Windows activation are never copied. IPv6-only subnets are not supported.
- A filter is replaced with `create_before_destroy`. Terraform then also creates the things that it is built
  from before it deletes the old ones. A resource with a fixed name then fails: give it a new name.
- Instances of an Auto Scaling group get no session by themselves: sessions name one interface.
- A target that another account uses cannot be deleted while its sessions exist. Ask that account to move them first.

### Quotas

| Quota | Value |
| --- | --- |
| Sessions for each source interface | 3, fixed |
| Rules in a filter | 10, fixed |
| Sources for each interface target | 10, or 100 on the largest instance types |
| Targets, filters and sessions for each account | 10,000 each |

<https://docs.aws.amazon.com/vpc/latest/mirroring/traffic-mirroring-quotas.html>

### Sandbox test

`tests/sandbox` creates a VPC, two `m6i.large` instances and an NLB, then both targets, a filter with IPv4 and IPv6
rules, two sessions and the alarms. A second run replaces targets and filter while the sessions use them. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Set `-var sandbox_region=<Region>`, the Region of your provider. The zones `a` and `b` are used.
- It costs money while it runs.
- It does not cover another account or a Gateway Load Balancer endpoint.

## AWS References

- Supported instance types: <https://docs.aws.amazon.com/vpc/latest/mirroring/what-is-traffic-mirroring.html>
- Nitro versions: <https://docs.aws.amazon.com/ec2/latest/instancetypes/ec2-nitro-instances.html>
- Targets: <https://docs.aws.amazon.com/vpc/latest/mirroring/traffic-mirroring-targets.html>
- Filters: <https://docs.aws.amazon.com/vpc/latest/mirroring/traffic-mirroring-filters.html>
- Limitations: <https://docs.aws.amazon.com/vpc/latest/mirroring/traffic-mirroring-network-limitations.html>
- Metrics: <https://docs.aws.amazon.com/vpc/latest/mirroring/traffic-mirror-cloudwatch.html>
