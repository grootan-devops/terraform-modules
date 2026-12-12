# CloudWatch alarm module (sample)

Creates one CloudWatch metric alarm per entry in `alarms`. The map key is the stable alarm
key, so the alarm name is `<application>-<environment>-<name>-<key>`. Callers disable an alarm
by removing its key, and override a threshold by changing it in the map.

Used by [`integration/sqs`](../../integration/sqs). The module is metric-agnostic; the SQS
sample fills in the `AWS/SQS` namespace.

## Inputs

| Name | Type | Default | Notes |
| --- | --- | --- | --- |
| `application` | string | required | Alarm name and `Application` tag |
| `environment` | string | required | `dev`, `staging` or `prod` |
| `name` | string | required | Alarm name part |
| `alarms` | map(object) | `{}` | Stable keys; each alarm has its metric, threshold and comparison |
| `alarm_actions` | list(string) | `[]` | SNS topic ARNs for ALARM and OK |
| `tags` | map(string) | `{}` | Governance tags are applied last |

## Outputs

`alarm_arns`: map of alarm key to ARN.

## References

- [Recommended alarms for AWS services](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Best_Practice_Recommended_Alarms_AWS_Services.html)
- Provider: `website/docs/r/cloudwatch_metric_alarm.html.markdown`
