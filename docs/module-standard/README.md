# AWS module standard

This standard defines how a developer consumes an AWS module in this repository and what every
module must provide. It is self-contained: it does not depend on, and is not derived from, the
other documents in `docs/`.

Goal: a developer fills in three to five fields and gets secure, resilient, monitored infrastructure.
Environment is a label (file 02). Promotion is a set of explicit values per stack, not a switch.

## Rule ownership

Each rule is written in exactly one place: the owner below. Every other document, the plan in
`docs/superpowers/plans/` and the module agents in `.claude/agents/tf-aws-module-*.md` cite the
owner ("standard <file> section <n>") and do not restate the rule. To change a rule, change its
owner. The standard wins over the plan, the agent prompts and every other doc.

### Standard rules

| Rule topic | Owner |
| --- | --- |
| Layers, layer boundaries, nesting depth, when to split or remove a module | [01](01-layers.md) section 1 |
| Required `application`, `environment`, `name` inputs | [02](02-consumer-contract.md) section 2 |
| Environment is a label: allowed values, no default, precondition or flag (`is_prod`) depends on it | [02](02-consumer-contract.md) section 2 and Defaults |
| What is mandatory, on by default or offered; services that do not support a feature | [03](03-baseline-features.md) section 3 |
| The eleven points to check in every module | [03](03-baseline-features.md) section 3.0 |
| Alarms object, keys, thresholds | [03](03-baseline-features.md) section 3.1 |
| Backup and recovery, exemptions | [03](03-baseline-features.md) section 3.2 |
| KMS: encryption on by default with the caller's key, `encryption` to choose the AWS key or off, no key created by a service module, inline key check, caller key policy statements | [03](03-baseline-features.md) section 3.3 |
| IAM least privilege, no `*`, `permissions_boundary_arn` and more policies on every role, no guardrails | [03](03-baseline-features.md) section 3.4 |
| High availability default | [03](03-baseline-features.md) section 3.5 |
| Log retention and encryption | [03](03-baseline-features.md) section 3.7 |
| Deletion protection and final snapshots | [03](03-baseline-features.md) section 3.8 |
| `security/kms` key policy rules, key usage and key spec table | [`security/kms` README](../../modules/aws/security/kms/README.md) |
| Outputs: `id` and `arn` always, others only when another module takes them as an input, no whole-resource output | [04](04-outputs.md) section 4 |
| `for_each`, no backward compatibility, recreation accepted, no `moved`/`removed`, version bumps, `CHANGELOG.md` | [05](05-state-and-versioning.md) section 5 |
| No `region` variable, no `provider` block, `configuration_aliases` | [06](06-provider-terraform.md) Region and providers |
| Latest Terraform version | [06](06-provider-terraform.md) Terraform version |
| Latest provider version | [06](06-provider-terraform.md) Provider version |
| Secrets | [08](08-design-considerations.md) section 8.3 |
| Verification gate, scanner rules and skips, unit and sandbox tests, examples | [07](07-verification-and-rollout.md) section 7 |
| Owned and referenced resources | [08](08-design-considerations.md) section 8.1 |
| Integration contracts (validated ARN maps, module-written policies) | [08](08-design-considerations.md) section 8.2 |
| Encryption in transit, public exposure, logging defaults | [08](08-design-considerations.md) section 8.3 |
| Module file layout | [08](08-design-considerations.md) section 8.8 |
| Plan-time validation | [08](08-design-considerations.md) section 8.9 |
| Cost; free and paid plans; changes after the first apply; accounts, partitions and Regions | [08](08-design-considerations.md) sections 8.10 to 8.12 |
| Reference sources and their order; nothing retired or deprecated | [09](09-reference-and-services.md) section 8a |
| Build procedure for any service | [09](09-reference-and-services.md) section 8a.0 |
| Checklist (cites the owners, states no rule) | [10](10-checklist.md) section 10 |
| No comments in code, variable and output fields, where a check goes, `depends_on`, `providers`, `lifecycle` | [13](13-terraform-code.md) section 13 |
| Module README sections and tables, including how the module works across accounts and Regions | [11](11-module-readme.md) section 11 |
| Names, truncation, mandatory tags, tag merge order | [12](12-naming-and-tagging.md) section 12 |

### Process rules (owned by the agents and the plan, not by this standard)

| Rule topic | Owner |
| --- | --- |
| How discovery runs, its sources and skills, the 11 sections of a spec | `.claude/agents/tf-aws-module-discovery.md` |
| Implementation steps and self-check | `.claude/agents/tf-aws-module-implementation.md` |
| Validation procedure, severities, verdict | `.claude/agents/tf-aws-module-validation.md` |
| Terraform only in a scratch copy, never in the working tree; no commit, push or PR; never read `samples/aws/`; do not read `modules/` | Hard stops of each agent (each subagent reads only its own prompt); Global Constraints of the plan for the orchestrator |
| Program scope: waves, inventory, exclusions, interfaces, orchestrator verification (V1 to V3) | `docs/superpowers/plans/2026-12-13-aws-service-modules.md` |

## Contents

| File | Covers |
| --- | --- |
| [01-layers.md](01-layers.md) | Service modules and patterns, when to split or remove a module |
| [02-consumer-contract.md](02-consumer-contract.md) | What a developer sets, defaults |
| [03-baseline-features.md](03-baseline-features.md) | What is mandatory where supported: KMS, IAM, backup, deletion protection, logging, alarms, HA |
| [04-outputs.md](04-outputs.md) | Output contract |
| [05-state-and-versioning.md](05-state-and-versioning.md) | for_each, breaking changes and recreation, IAM consistency risk |
| [06-provider-terraform.md](06-provider-terraform.md) | Region, latest Terraform and provider versions |
| [07-verification-and-rollout.md](07-verification-and-rollout.md) | Verification gate, scanner rules, unit and sandbox tests, examples |
| [08-design-considerations.md](08-design-considerations.md) | Resources, integration, security and secrets, HA, backup, resilience, file layout, validation, cost and plans, later changes, Regions |
| [09-reference-and-services.md](09-reference-and-services.md) | Reference sources, the retired-service check, procedure for any service |
| [10-checklist.md](10-checklist.md) | Checklist for a new or changed module |
| [11-module-readme.md](11-module-readme.md) | Module README sections and table conventions |
| [12-naming-and-tagging.md](12-naming-and-tagging.md) | Deterministic names, length limits, mandatory and merged tags |
| [13-terraform-code.md](13-terraform-code.md) | Variables, outputs, checks and meta-arguments |
