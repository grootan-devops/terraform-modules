## 1. Layers

| Layer | Location | Audience | Purpose |
| --- | --- | --- | --- |
| 1. Service module | `modules/aws/<category>/<service>` | Platform and power users | One resource family, typed `object()` inputs with `optional(type, default)`. |
| 2. Pattern | `patterns/<name>` | Product developers | Golden-path composition of Layer 1 modules, for example `patterns/async-worker` = SQS + DLQ + Lambda + KMS + alarms. The pattern is the caller that supplies the key (section 3.3). |

Developers use Layer 2 by default and drop to Layer 1 only for options a pattern does not expose.
A Layer 1 module never creates a stateful resource owned by another module. Integrations are
passed in as contracts (section 8.2).
A module never creates a resource from another family for convenience: a compute module, for example,
creates no database and no load balancer.

Nesting stays at most two levels deep below `modules/aws/<category>/`.
