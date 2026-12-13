## 11. Module README

Every module ships a `README.md` with these sections, in this order. The API tables are generated
from source, so they sit in dedicated sections that tooling can refresh without touching the
hand-written narrative around them.

```text
# <Provider> <Resource> Module
<what it provisions, its operational role. No marketing, no project names.>

### Architecture & Managed Resources     hand-written
### Security & Compliance Guardrails     hand-written
## Requirements & Providers              generated from versions.tf
## Usage Examples                        hand-written
### Minimal Working Example
### Complete Production Example
## Inputs Specification                  generated from variables.tf
## Outputs Specification                 generated from outputs.tf
```

Table conventions:

- **Inputs**: a mandatory variable sets `Default` to `**Required**` and `Required` to `Yes`. An
  optional one shows its literal default and `No`. Structural types are written compactly
  (`object({...})`, `list(object({...}))`).
- **Outputs**: the `Sensitive` column is `Yes` or `No`, never blank.

Modules that need more than this append sections. They do not drop any. Ownership and lifecycle
boundaries, and known caveats, are the common additions.

Every usage example references the public Git source with `?ref=<version>`. That shows the syntax:
a consumer pins the release their stack uses, so an example needs no change at a release.
`tests/verify_modules.py` rejects a module README whose examples use a relative path, a branch or a
pre-release. It accepts a stable SemVer tag.

Start the architecture diagram from [docs/assets/architecture-template.svg](../assets/architecture-template.svg)
(a PNG export sits beside it).
