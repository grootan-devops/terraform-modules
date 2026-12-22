# AWS CloudWatch Network Monitor Module

Creates one Amazon CloudWatch Network Monitor monitor with an explicit list of network probes. Each
probe runs from a subnet to an IP destination over TCP or ICMP. The monitor is named
`<application>-<environment>-<name>`. Validated against Terraform 1.17.3 and `hashicorp/aws` v6.75.0.

### Architecture & Managed Resources

```text
caller
  |  application, environment, name, probes{key => source subnet, destination, protocol, port}
  v
observability/cloudwatch/network-monitor
  `-- aws_networkmonitor_monitor.this   <application>-<environment>-<name>
        aggregation_period -> 30 or 60
  `-- aws_networkmonitor_probe.this[key]   one per probes key
        monitor_name -> the monitor above
        source_arn (subnet), destination, protocol, destination_port, packet_size
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_networkmonitor_monitor.this` | Owned | Always created. |
| `aws_networkmonitor_probe.this` | Owned, one per `probes` key | Each probe is its own resource attached to the monitor. |
| Source subnets | Referenced | Listed by ARN. |
| Destinations | Referenced | IP addresses; the module does not resolve names. |

Alarms are not created in this release (standard 03 section 3.1 deferred). Backup is not applicable
because the module owns no data store (standard 03 section 3.2).

### Security & Compliance Guardrails

- **Explicit probes only.** At least one probe is required and none are added by default.
- **Encryption at rest.** The monitor resource has no customer managed key argument, so this module takes
  no `kms_key_arn` (standard 03 section 3.3 exception by service capability).
- **Plan-time checks.** Subnet ARN shape, IP destination shape, TCP needs a port (1 to 65535), ICMP must not
  set one, packet size 56 to 8500, aggregation period 30 or 60, tag limits.
- **Probe traffic.** Probes send traffic to the listed destinations. Keep the destination list to hosts your
  team owns; the security groups on the source subnets must allow the probe traffic.
- Reference: [CloudWatch Network Monitor guide](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-Network-Monitor.html).

### Quotas

Monitors per account and probes per monitor are AWS quotas. Check the quota page for your Region; the
module does not read quotas at plan time (standard 8.9).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

## Usage Examples

### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf). Pin the release with `?ref=<version>` (a stable SemVer tag).

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf).

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | Application label. | `string` | **Required** | Yes |
| environment | `dev`, `staging` or `prod`. | `string` | **Required** | Yes |
| name | Component name. | `string` | **Required** | Yes |
| probes | Probes keyed by name; at least one. | `map(object({...}))` | **Required** | Yes |
| aggregation_period | `30` or `60` seconds. | `number` | `60` | No |
| tags | Additional tags. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| id | Monitor ID. | No |
| arn | Monitor ARN. | No |
| name | Rendered monitor name. | No |
| probe_ids | Probe ID per `probes` key. | No |

[Documentation index](../../../../../docs/README.md)
