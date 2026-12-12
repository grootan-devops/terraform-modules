## 1. Layers

| Layer | Location | Audience | Purpose |
| --- | --- | --- | --- |
| 1. Service module | `modules/aws/<category>/<service>` | Platform and power users | One resource family, typed `object()` inputs with `optional(type, default)`. |
| 2. Pattern | `patterns/<name>` | Product developers | Golden-path composition of Layer 1 modules, for example `patterns/async-worker` = SQS + DLQ + Lambda + KMS + alarms + backup. |

Developers use Layer 2 by default and drop to Layer 1 only for options a pattern does not expose.
A Layer 1 module never creates a stateful resource owned by another module. Integrations are
passed in as contracts (`event_sources`, `target_arns`, `security_group_ids`), and the module
builds the least-privilege IAM policy, event source mapping or security group rule from them.
Long-lived stateful resources are never created inside compute modules, and an ALB is never
created inside an EC2 module.

Nesting stays at most two levels deep below `modules/aws/<category>/`.
