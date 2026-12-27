# Observability modules

Logs, alarms, dashboards and tests of what you run. Most modules make their own log groups and alarms: look there first.

| Module | Service | What it does |
| --- | --- | --- |
| [`cloudwatch/log-group`](cloudwatch/log-group/README.md) | CloudWatch | An encrypted log group with metrics from logs, masking, subscriptions and searches at fixed times |
| [`cloudwatch/alarm`](cloudwatch/alarm/README.md) | CloudWatch | Alarms to an SNS topic, on metrics or on a search in logs. Many modules have an `alarms` input already, so look there first |
| [`cloudwatch/dashboard`](cloudwatch/dashboard/README.md) | CloudWatch | Dashboards, and rankings from logs (Contributor Insights) |
| [`cloudwatch/website-monitoring`](cloudwatch/website-monitoring/README.md) | CloudWatch | Checks your site on a schedule (canaries), and measures real visitors (RUM) |
| [`cloudwatch/network-monitoring`](cloudwatch/network-monitoring/README.md) | CloudWatch | Shows if the internet, the line to your data centre or AWS is the problem |
| [`cloudwatch/export`](cloudwatch/export/README.md) | CloudWatch | Sends logs of AWS services, and metrics, to S3, Firehose or a log group |
| [`cloudwatch/cross-account-observability`](cloudwatch/cross-account-observability/README.md) | CloudWatch | Logs and metrics of many accounts in one monitoring account |
| [`resilience-hub`](resilience-hub/README.md) | Resilience Hub, Fault Injection Service | Checks with AI if an app survives failures, and sets up tests that break a zone, a Region, a dependency or single resources on purpose. Costs money for each service |

**Look at your service module first:** most of them make their own logs and alarms, with `alarms` and `logs`. This group is for what is left.

```mermaid
flowchart LR
  services[Service modules] -->|alarms| sns[integration/sns] --> people((People))
  services -->|logs| logs[cloudwatch/log-group]
  logs --> dashboard[cloudwatch/dashboard]
  services -->|alarm_arns| dashboard
  export[cloudwatch/export] --> tools[Buckets, other tools]
  website[cloudwatch/website-monitoring] -->|alarms| sns
  other[Other accounts] -->|cross-account-observability| monitoring[Monitoring account]
```

| Environment | What is on |
| --- | --- |
| dev | Logs for 3 days. No alarms |
| uat | Logs for 14 days. The same alarms as prod, to a chat or mailbox |
| preprod | Logs for 30 days, alarms, dashboard. Failure tests |
| prod | Logs for 90 days, alarms to the people on call, dashboard, website monitoring |
