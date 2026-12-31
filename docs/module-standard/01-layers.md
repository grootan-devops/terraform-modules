# 1. Layers

| Layer | Location | Audience | Purpose |
| --- | --- | --- | --- |
| 1. Service module | `modules/aws/<category>/<service>` | Platform and power users | One resource family, typed `object()` inputs with `optional(type, default)`. |
| 2. Blueprint | `blueprints/<name>` | Product developers, and the AI skill `aws-tf-module-consumer` that writes projects | A tested project for one kind of system, such as `blueprints/web-app`: layers with their own state, wired from Layer 1 modules, with values for each environment. The blueprint is the caller that supplies the keys (section 3.3). |

Modules meet only through outputs and inputs (file 11, Connects to). The wiring is in blueprints and projects, never inside a module.

Developers use Layer 2 by default and drop to Layer 1 only for options a blueprint does not expose.
A Layer 1 module never creates a stateful resource owned by another module. Integrations are
passed in as contracts (section 8.2).
A module never creates a resource from another family for convenience: a compute module, for example,
creates no database and no load balancer.

Nesting stays at most two levels deep below `modules/aws/<category>/`.
The one module without a category is `modules/aws/organization`, because it covers all accounts.

## Layers of a project

A project is split so that a change in one part cannot reach another. Each layer has its own state:

| Layer | Holds | Changes |
| --- | --- | --- |
| `account` | What exists once for an account or Region: `account-settings/*`, GuardDuty, Config, CloudTrail, Security Hub | Seldom, by the platform team |
| `network` | VPC, security groups, private endpoints | Seldom |
| `data` | Databases, buckets, queues with data, secrets, and their keys | With care: a mistake loses data |
| `app` | Load balancers, containers, functions, WAF, alarms of the app | Every day |

- Each environment has its own `network`, `data` and `app`. `account` has no environment: it serves all that live in the account.
- Lower environments (`dev`, `qa`) may share a network or cluster, and so may the higher ones (`preprod`, `prod`). **Never lower with
  higher.** What shares is held apart by security groups and roles.
- "At a glance" in the README of a module names its layer. `any` is for helpers such as `security/kms`.

## When to split or remove a module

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
