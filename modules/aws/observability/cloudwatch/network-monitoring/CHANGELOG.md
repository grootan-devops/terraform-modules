# Changelog: `observability/cloudwatch/network-monitoring`

Releases are tagged `aws/observability/cloudwatch/network-monitoring/v<semver>`.

## Unreleased

New module. Internet Monitor, Network Synthetic Monitor and Network Flow Monitor in one place. Each part is off by default.

It replaces three modules of this repository, which were never released:

| Before | Now |
| --- | --- |
| `internet-monitor`, one monitor for each call | `internet_monitors`, any number |
| `network-monitor`, one monitor for each call | `probe_monitors`, any number, each with its `probes` |
| `networkflow-monitor`: `monitors` | `flow_monitors` |
| `networkflow-monitor`: `scope_arn`, `scope_targets` | `flow_scope = { arn, targets }` |

- The flow scope is no longer always created. It comes with the first flow monitor, or with `flow_scope = {}`.
- Names end in the label of the monitor, and have no dots, because AWS refuses them for probe monitors.
- All other settings, defaults and checks are the same.

Needs Terraform `>= 1.17.0`.

- New: `alarms`, off by default, for all three parts.
- New alarms: `<internet monitor>_traffic_monitored`, `_bytes_in` and `_bytes_out`, only with a threshold.
