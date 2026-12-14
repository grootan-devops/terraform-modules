## 4. Outputs

Every module exports a baseline and nothing else unless it is listed in the module README:

| Output | When |
| --- | --- |
| `id` | Always |
| `arn` | Always |
| `name` | Always |
| `role_arn` | When the module creates a role alongside other resources. A module whose only resource is the role exports `arn` and no `role_arn` (for example `security/iam/role`) |
| `kms_key_arn` | Always on a module that takes `kms_key_arn`: the caller's key, echoed or read back. Never null |
| `endpoint` | When the resource has one |
| `alarm_arns` | Map of alarm key to ARN, empty when alarms are off |
| `backup_plan_arn` | When a backup plan is created |

Do not export a whole resource. Outputs are a curated consumption surface, not a dump of resource
attributes, because a whole-resource output freezes the provider schema into the module's API.
