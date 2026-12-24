## 11. Module README

A person or an AI assistant must be able to use the module from its README alone. Every module has these
sections, in this order. `tests/verify_modules.py` checks the headings from `###` Architecture down.

| Section | Contains |
| --- | --- |
| `# <Provider> <Resource> Module` | What it creates and what you get with only the required inputs. No marketing, no project names. |
| `### Architecture & Managed Resources` | A diagram, then a table of each resource and the input that controls it |
| `### Security & Compliance Guardrails` | The secure defaults, and `#### Baseline features` with one line for each of the eleven points, also when the service does not support it (file 03 section 3.0) |
| `## Requirements & Providers` | Versions from `versions.tf` |
| `## Usage Examples` | Heading for the two below |
| `### Minimal Working Example` | Required inputs only |
| `### Complete Production Example` | Every main feature, the same code as `examples/complete` |
| `## Inputs Specification` | Every variable |
| `## Outputs Specification` | Every output |

Add more when it helps, after these or as `####` parts inside them. Useful ones are:

- **Choosing inputs**: a "you need to / use" table and the rules that prevent mistakes. Add it when the
  module has more than one way to do something.
- **Lifecycle and recreation**: which changes replace a resource or lose data.
- **Known caveats** and **AWS references**.

Some of these parts have their own rules:

- [Accounts and Regions](#accounts-and-regions): required in every module.
- [Plans](#plans): required when the service has more than one plan.
- [What this module cannot set](#what-this-module-cannot-set): required when it applies.

[`security/kms`](../../modules/aws/security/kms/README.md) is a full example.

### Accounts and Regions

Every README says how the module works across accounts and across Regions. If one does not apply, it says why, so
that nobody has to search for it.

Add `#### Accounts and Regions` under `### Architecture & Managed Resources`, with this table. All four rows are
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

### Plans

If the service has more than one plan, tier or edition, add `#### Plans` under `### Architecture & Managed Resources`:

- A table with one row for each feature, the input that uses it, and one column for each plan: `Yes`, `No`, or
  `Fails at plan`.
- How each paid plan is billed, with a link to the prices. No amounts, because they change.
- How to go up and how to go back, and what is lost.

Which plan is the default, and how the inputs behave: file 08 section 8.10.

### What this module cannot set

AWS often has a setting before the Terraform provider does, and some settings exist only in the console. If you
know of one that belongs to the service, list it in the README, so that nobody searches for it or thinks it was
forgotten.

Add `#### What this module cannot set` under `### Architecture & Managed Resources`, with one line that names the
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
- If somebody can change something by hand and `terraform plan` does not show it, say so under `#### What Terraform
  does not show`.
- Never add an input that only pretends to control such a setting.

[`security/iam/identity-center`](../../modules/aws/security/iam/identity-center/README.md#what-this-module-cannot-set)
is an example. File 06 says when to check the list again.

### Diagram

Use a Mermaid flowchart in the README: GitHub renders it and an AI assistant can read it. Show inputs,
resources, outputs and the modules that use them, and label each arrow with the argument that makes the
connection. No image files: they get old and nobody notices.

### Tables

- **Inputs**: name, description, type, default, required. A required input shows `**Required**` as its
  default and `Yes`. Write object types compactly, such as `object({...})`, and list their fields in the
  description.
- **Outputs**: name, description, and `Yes` or `No` for sensitive. File 04 says what else to name.

### Example source

Every example uses the public Git source with `?ref=<version>`, never a relative path, a branch or a
pre-release.
