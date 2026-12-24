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
The one module without a category is `modules/aws/organization`, because it covers all accounts.

### When to split or remove a module

- **One owner per resource.** A resource type that callers create on its own has one module. Before you add
  a module, check that no existing one already creates that resource.
- **Extend** the existing module when the new resource cannot work without its main resource and lives in
  the same stack. Add it as an optional input that is off by default.
- **Split** when part of a module has its own lifecycle, its own owner, or is used without the rest.
- **One for many:** a paid resource that can serve many things stays its own module. See file 08 section 8.10.
- **Remove** a module in the same change in which another one covers it. Do not keep both. Record the
  replacement in the root `CHANGELOG.md`.

Example: `security/kms-multi-region` created a replica of a KMS key. `security/kms` now creates replicas
through its `replicas` input, so the separate module was removed.
