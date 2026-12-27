# Arguments of the AWS provider

Every argument of a resource that a module makes is one of these. `tests/arguments.py` checks it.

1. **Used in the code** of the module, as an input or as a fixed value.
2. **Named in the README of the module**, with the reason why it is left out.
3. **In one of the two tables below**, which count for all modules.

Arguments that the provider calls deprecated are never used and need no line.

## Left out everywhere

| Argument | Reason |
| --- | --- |
| `region` | The provider of the call decides, see [module standard, file 06](module-standard/06-provider-terraform.md) |
| `tags_all` | The provider calculates it from `tags` |
| `name_prefix` | Names are fixed and known before the apply, see [file 12](module-standard/12-naming-and-tagging.md) |
| `timeouts` | The provider has fitting ones. A module sets them only where work takes longer |

## Examples

`examples/main.tf` of a module shows every input at least once, except `application`, `environment` and `name` which every call has. Inputs that exclude each other, such as `role` and `permissions_boundary_arn`, are in different calls.

## Helpers

These resources only help another one, for example the message about a failed job. The module in the second column has all arguments, so the others do not explain them again.

| Resource | Module with all arguments |
| --- | --- |
| `aws_backup_selection` | `storage/backup` |
| `aws_cloudwatch_event_rule` | `integration/eventbridge/rules` |
| `aws_cloudwatch_event_target` | `integration/eventbridge/rules` |
| `aws_cloudwatch_log_delivery` | `observability/cloudwatch/export` |
| `aws_cloudwatch_log_delivery_destination` | `observability/cloudwatch/export` |
| `aws_cloudwatch_log_delivery_source` | `observability/cloudwatch/export` |
| `aws_cloudwatch_log_group` | `observability/cloudwatch/log-group` |
| `aws_cloudwatch_metric_alarm` | `observability/cloudwatch/alarm` |
| `aws_iam_role` | `security/iam/role` |
| `aws_iam_role_policy` | `security/iam/role` |
| `aws_iam_role_policy_attachment` | `security/iam/role` |
| `aws_lambda_permission` | `compute/lambda` |
| `aws_scheduler_schedule` | `integration/eventbridge/scheduler` |
