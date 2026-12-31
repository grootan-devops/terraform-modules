# 11. Module README

A person or an AI assistant must be able to use the module from its README alone. Every module has these
sections, in this order. `tests/verify_modules.py` checks the headings.

| Section | Contains |
| --- | --- |
| `# <Provider> <Resource> Module` | What it creates and what you get with only the required inputs. No marketing, no project names. |
| `## At a glance` | Layer, how often to create it, and its price while idle. See [Contract](#contract) |
| `## Connects to` | Where the inputs come from |
| `## Used by` | Written by `tests/catalog.py`: where the outputs go |
| `## Values by environment` | Good values for each level |
| `## Architecture & Managed Resources` | A diagram, then a table of each resource and the input that controls it |
| `## Security & Compliance Guardrails` | The secure defaults, and `### Baseline features` with one line for each of the eleven points, also when the service does not support it (file 03 section 3.0) |
| `## Requirements & Providers` | Versions from `versions.tf` |
| `## Usage Example` | A link to `examples/main.tf`, and in words what it shows and what cannot be combined |
| `## Inputs Specification` | Every variable |
| `## Outputs Specification` | Every output |

Add more when it helps, after these or as `###` parts inside them. Useful ones are:

- **Choosing inputs**: a "you need to / use" table and the rules that prevent mistakes. Add it when the
  module has more than one way to do something.
- **Lifecycle and recreation**: which changes replace a resource or lose data.
- **Known caveats** and **AWS references**.

Some of these parts have their own rules:

- [Accounts and Regions](#accounts-and-regions): required in every module.
- [Plans](#plans): required when the service has more than one plan.
- [What this module cannot set](#what-this-module-cannot-set): required when it applies.

[`security/kms`](../../modules/aws/security/kms/README.md) is a full example.

## Contract

The first four sections let a person or an AI wire the module without reading the rest. `tests/catalog.py` reads them, checks every name
against the code, and writes `modules/aws/catalog.json`, one file with the contracts of all modules.

| Section | Rule |
| --- | --- |
| At a glance | Three rows: `Layer` (`account`, `network`, `data`, `app` or `any`, see file 01), `Create it`, `Price while idle` |
| Connects to | One row for each input that another module can fill: the input, pairs of a module and its output, each in backticks, and what for. Paths into objects and maps look like `services[*].image` |
| Used by | Never by hand. It follows from "Connects to" of the other modules, so both ends always agree |
| Values by environment | The columns `dev`, `uat`, `preprod`, `prod`, each cell a value in backticks or `default`. `"<zone>"` stands for a zone of the Region. Below the table one or two sentences on what a value cannot say |

- Only direct neighbours that make sense, not every module that has a matching ARN.
- The validation of the input must accept what the output gives. The gate checks only that both exist. When AWS wants a fixed start of the
  name, say in the row which input of the other module sets it, such as `stream_name`.
- If nothing differs between environments, there is no table, only the sentence that says so.
- After a change run `python3 tests/catalog.py --write`.

## README of a group

Each folder below `modules/aws` has a README of at most 150 lines: what the group is for, what each module does or which need it meets, one
diagram of how the modules and their neighbours connect, the order to create them, and what they share. It repeats no inputs. The gate checks
that it names every module of the folder.

## Say it once

Every fact has one place, and all others link to it. An AI that finds two versions cannot know which one is right.

| Fact | Its place |
| --- | --- |
| Type, default and check of an input | `variables.tf`. The table in the README is the summary, and the gate compares the names |
| How to call the module with its neighbours | `examples/main.tf` |
| Where an input comes from | "Connects to" of the module that takes it. The other direction is written by `tests/catalog.py` |
| What a module does, in one line | The README of its group |
| Which modules belong together, what to create only once, alternatives to a missing service | [`docs/aws-module-guide.md`](../aws-module-guide.md) |
| A whole project | [`blueprints/`](../../blueprints/README.md) |

## Where a change is written down

A feature that nobody finds does not exist. A new, changed or removed feature is written in each of these:

| Place | What |
| --- | --- |
| README and example of the module | The input, how to use it, limits, cost, and what happens when it goes |
| Root `CHANGELOG.md` | One line, with old and new names |
| [Module index](../../modules/aws/README.md) | When it is made with Cloud Control, or was in the list of what is missing |
| [Module guide](../aws-module-guide.md) | When it answers "I need this, which module?", or is made only once and shared |
| `TODO.md` | What only AWS can prove. Take out what is done |
| Blueprints | When a blueprint needs it, or worked around it before |
| [`docs/change-a-project.md`](../change-a-project.md) | A fact that somebody needs to change or start a project, such as a new two-step switch or a step that Terraform cannot do |
| Skill [`aws-tf-module-consumer`](https://github.com/grootan-devops/ai-skills/tree/main/aws-tf-module-consumer), in `ai-skills` | Only when a procedure changes, or the `schema` of `catalog.json` ([testing](../testing.md#the-data-file-for-tools)). It reads the facts from here |

Say honestly what is not proven: "AWS does not say", "not tried yet". Never write that something works because the gate is green.

## Accounts and Regions

Every README says how the module works across accounts and across Regions. If one does not apply, it says why, so
that nobody has to search for it.

Add `### Accounts and Regions` under `## Architecture & Managed Resources`, with this table. All four rows are
always there:

| Row | Say |
| --- | --- |
| Create it in another account | Which provider to pass, or that one call manages many accounts and with which input |
| Use it from another account | The input that allows it, and what the other account must set up; or "Not supported by AWS" |
| Create it in another Region | Which provider to pass, or "Global: one call covers every Region" |
| Copy it to other Regions | The input that does it, and what it needs; or why there is none |

For example, in a module for an IAM role:

```markdown
| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `trusted_principals`. The other account must also allow its own role or user to call `sts:AssumeRole` |
| Create it in another Region | Global: IAM is the same in every Region |
| Copy it to other Regions | Not needed: IAM is global |
```

- If AWS supports it and the module does not, say so, with the reason.
- If a choice cannot be changed later without replacing the resource, say so here.

What the module must support: file 08 section 8.12. What to test: file 07.

## Plans

If the service has more than one plan, tier or edition, add `### Plans` under `## Architecture & Managed Resources`:

- A table with one row for each feature, the input that uses it, and one column for each plan: `Yes`, `No`, or
  `Fails at plan`.
- How each paid plan is billed, with a link to the prices. No amounts, because they change.
- How to go up and how to go back, and what is lost.

Which plan is the default, and how the inputs behave: file 08 section 8.10.

## What this module cannot set

AWS often has a setting before the Terraform provider does, and some settings exist only in the console. If you
know of one that belongs to the service, list it in the README, so that nobody searches for it or thinks it was
forgotten.

Add `### What this module cannot set` under `## Architecture & Managed Resources`, with one line that names the
provider version and date of the check, and this table:

| Column | Contains |
| --- | --- |
| Setting | The name that the AWS console uses |
| How to set it | Console, AWS CLI command, or the other module of this repository that does it |
| Recommendation | Optional: the safe value, and what stops working without it |

- Check it, do not guess: look in the provider schema and in the API reference of the service (file 09).
- If the provider has an open issue for it, link the issue.
- List only what the **provider** cannot do. What the provider can do and the module leaves out belongs in "Not
  covered", with the reason.
- If somebody can change something by hand and `terraform plan` does not show it, say so under
  `### What Terraform does not show`.
- Never add an input that only pretends to control such a setting.

[`security/iam/identity-center`](../../modules/aws/security/iam/identity-center/README.md#what-this-module-cannot-set)
is an example. File 06 says when to check the list again.

## Diagram

Use a Mermaid flowchart in the README: GitHub renders it and an AI assistant can read it. Show inputs,
resources, outputs and the modules that use them, and label each arrow with the argument that makes the
connection. No image files: they get old and nobody notices.

## Tables

- **Inputs**: name, description, type, default, required. A required input shows `**Required**` as its
  default and `Yes`. Write object types compactly, such as `object({...})`, and list their fields in the
  description.
- **Outputs**: name, description, and `Yes` or `No` for sensitive. File 04 says what else to name.

## Example source

Every example uses the public Git source with `?ref=<version>`, never a relative path, a branch or a
pre-release.
