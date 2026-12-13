# AWS module standard

This standard defines how a developer consumes an AWS module in this repository and what every
module must provide. It is self-contained: it does not depend on, and is not derived from, the
other documents in `docs/`.

Goal: a developer fills in three to five fields and gets secure, resilient, monitored infrastructure.
Environment is a label. Promotion is a set of explicit values per stack, not a switch.

## Contents

| File | Covers |
| --- | --- |
| [01-layers.md](01-layers.md) | Service modules and patterns |
| [02-consumer-contract.md](02-consumer-contract.md) | What a developer sets, defaults |
| [03-baseline-features.md](03-baseline-features.md) | Alarms, backup, KMS, IAM, HA, tags, logging |
| [04-outputs.md](04-outputs.md) | Output contract |
| [05-state-and-versioning.md](05-state-and-versioning.md) | for_each, breaking changes and recreation, IAM consistency risk |
| [06-provider-terraform-secrets.md](06-provider-terraform-secrets.md) | Region, Terraform and provider versions, secrets |
| [07-verification-and-rollout.md](07-verification-and-rollout.md) | Verification gate, pilot and rollout |
| [08-design-considerations.md](08-design-considerations.md) | Resources, integration, security, HA, backup, resilience, AWS references |
| [09-reference-and-services.md](09-reference-and-services.md) | Reference sources, service procedure, SQS worked example |
| [10-checklist.md](10-checklist.md) | Checklist for a new or changed module |
| [11-module-readme.md](11-module-readme.md) | Module README sections and table conventions |
| [12-naming-and-tagging.md](12-naming-and-tagging.md) | Deterministic names, length limits, mandatory and merged tags |
