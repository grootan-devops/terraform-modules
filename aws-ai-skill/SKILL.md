---
name: aws-ai-skill
description: >-
  Turn "I am building this" into an AWS infrastructure project: recommend the
  Terraform modules with their cost while idle, and write the Terragrunt project
  for dev, qa, uat, preprod and prod with the same security in all of them. Also
  extend and update existing Terraform and Terragrunt stacks by composing existing
  modules: inputs, outputs and environment wiring. Not for authoring modules,
  adding direct managed resources, or applying infrastructure.
---

# AWS infrastructure from an idea

Build infrastructure configurations from existing modules. Work in the consumer
repository, not in the module library. Discover the target repository, requested
environments, module source, and existing state layout before changing files. Ask
for a missing choice only when the repository and request cannot establish it.

## Which task is it

| The user | Do |
| --- | --- |
| Says what they build, and has no infrastructure project yet | [references/new-project.md](./references/new-project.md) |
| Has a project and wants something added or changed | The sections below. To choose modules and values, use `scripts/catalog.py` as that file shows |
| Wants a new module, or a module changed | Not this Skill: `.claude/skills/aws-module-standard` of the library |

## Read the contracts

For every selected module, resolve its source and, for a remote source, an exact
revision, and verify both exist. Read the module's README, inputs, outputs, provider
and Terraform requirements, and migration notes at that revision; inspect the
implementation where documentation is incomplete. Use the target project's approved
module catalog when it has one; do not assume a cloud provider or the modules of any
example repository.

The composition rules — pinning, layout, one stack and state per environment,
backends and state keys, providers, secrets, lock files and validation — live in the
module library. That is the repository that has this folder: `../` from here. When the
Skill was copied to another place, take, in this order: a path or repository and ref named
in the request; `$TERRAFORM_MODULES_REPO`; the ref of the module sources of the stack;
otherwise the latest release tag of `https://github.com/grootan-devops/terraform-modules`
(`git ls-remote --tags`), never `main` unless asked.
Read its README documentation index and follow the row for consuming modules at that
ref, or the equivalent guide of the project's own catalog.

Ask the catalog of the library before you read many READMEs. It says which output fits which
input, what costs money while idle, and which values fit an environment:

```bash
python3 scripts/catalog.py --library .. find queue worker
python3 scripts/catalog.py --library .. show integration/sqs
python3 scripts/catalog.py --library .. plan network/vpc compute/ecs database/rds/aurora
python3 scripts/catalog.py --library .. values qa database/rds/aurora
```

Then read the README and `examples/main.tf` of the modules that you really use. Exit code 2
means that this release has no catalog: read the READMEs.

## Compose the stack

Follow the guide's layout for a new project; keep an existing project's layout,
naming and file organization unless the user asks for a migration. Add module calls,
never managed `resource` blocks, and leave unrelated existing resources alone. Flag a
state that would become too broad instead of silently splitting an existing one.
Preserve existing backends, state keys and module addresses.

### Strict no-override & library-first rule

- **Every input in the README of a module may be set.** That is what it is for, also one that replaces a default, such as `managed_rules` or
  `upload_paths` of the firewall. This rule is about everything else.
- **Only configure project-specific consumer inputs.** Set module `source` with its
  pinned revision, documented module input variables, environment `terragrunt.hcl`
  inputs/locals, backend/state settings, and provider wiring. Never override, fork,
  copy, or patch module logic, module defaults/functions, or library-internal variables
  in the consumer repository (no `override.tf` / `_override.tf` files, no local copies
  of module code, and no inline managed `resource` blocks to bypass or alter module
  behavior).
- **Hard NO on consumer-level fixes for module/library bugs — even after running
  validation, `plan`, or a pipeline.** If `terraform validate`, `terragrunt`, `plan`,
  or a CI pipeline fails because of a bug, incorrect config, or rendering/expression
  defect in a module or in the module library (`terraform-modules`), **do not** override
  or work around it in the consumer repository. Every bug fix, logic fix, standard fix,
  and improvement belongs in the module library itself, never as a consumer override.
- **Stop and report to DevOps.** When a module bug, rendering defect, or missing
  capability/output blocks work, stop that part immediately and instruct the developer to
  **report it to DevOps** (naming the module source, pinned release/ref, affected
  input/output/resource, and error details).
- **No alternative approaches or external modules/libraries.** Do not switch to external
  or third-party Terraform Registry modules, external libraries, `null_resource` /
  `terraform_data` / `local-exec` workarounds, or inline `resource` blocks to bypass a
  library issue and keep things going.

## Safety

Never put literal credentials in tracked files or echo secret values into tool output
or reports. Run a plan only when the user explicitly requests one for a named
environment, and review its create, update, replace and delete actions. This skill
never runs apply, destroy, import, or direct state commands. Do not commit or push
unless requested.

## Validate and report

Run the validation the guide describes for the changed roots and environments, and
report any gate that could not run. A project made from a pattern of the library is also
proved without AWS: `python3 <library>/tests/verify_patterns.py --project <project>`. Finish with the selected module sources and
revisions, changed environments, validation results, state implications, and
unresolved module gaps.
