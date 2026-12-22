## 11. Module README

A person or an AI assistant must be able to use the module from its README alone. Every module has these
sections, in this order. `tests/verify_modules.py` checks the headings from `###` Architecture down.

| Section | Contains |
| --- | --- |
| `# <Provider> <Resource> Module` | What it creates and what you get with only the required inputs. No marketing, no project names. |
| `### Architecture & Managed Resources` | A diagram, then a table of each resource and the input that controls it |
| `### Security & Compliance Guardrails` | The secure defaults, and one line for each baseline feature the service does not support (file 03) |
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

[`security/kms`](../../modules/aws/security/kms/README.md) is a full example.

### Diagram

Use a Mermaid flowchart in the README: GitHub renders it and an AI assistant can read it. Show inputs,
resources, outputs and the modules that use them, and label each arrow with the argument that makes the
connection. An existing SVG diagram may stay.

### Tables

- **Inputs**: name, description, type, default, required. A required input shows `**Required**` as its
  default and `Yes`. Write object types compactly, such as `object({...})`, and list their fields in the
  description.
- **Outputs**: name, description, and `Yes` or `No` for sensitive. File 04 says what else to name.

### Example source

Every example uses the public Git source with `?ref=<version>`, never a relative path, a branch or a
pre-release.
