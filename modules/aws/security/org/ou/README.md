# AWS Organizations OU Tree Module

Creates an organizational unit tree in AWS Organizations under a root or an existing OU. The tree is a
map keyed by OU name, with each OU naming its parent by key. The module creates OUs only. It places
and moves no account.

Built against Terraform 1.17.3 and `hashicorp/aws` v6.75.0. Not validated in this change (see the
CHANGELOG).

### Architecture & Managed Resources

```text
parent_id (root r-xxxx, or existing OU ou-xxxx-xxxxxxxx)
  |
  +-- Security                     parent = null
  +-- Workloads                    parent = null
        +-- Production             parent = "Workloads"
        +-- Sandbox                parent = "Workloads"
```

| Resource | Owned or referenced | Notes |
| --- | --- | --- |
| `aws_organizations_organizational_unit.this` (one per map entry) | Owned | `for_each` over the map key. Name is the key. |
| `parent_id` root or OU | Referenced | Created outside this module (the organization root already exists). |
| Accounts | Not managed | Placed and moved only by `security/org/account` through its explicit `parent_id`. |
| Service control policies and tag policies | Not managed | Attached outside this module. |

### Security & Compliance Guardrails

- **Keyed by name.** OU names are the map keys, so a name cannot repeat in the tree. Renaming a key
  is a different instance address, so it destroys the old OU and creates a new one. Check the plan.
- **No account moves.** The module has no account resource and no account input, so it never moves an
  account. Account placement belongs to `security/org/account`, and a move there happens only when that
  module's `parent_id` changes.
- **Explicit parents.** `parent` names another key or is null. The parent must exist in the map and
  cannot be the OU itself (checked at plan). Cycles between OUs are rejected by Terraform at plan.
- **Tags.** The four governance tags are applied to every OU, with `Name` set to the OU name. Caller
  tags cannot overwrite them or use `aws:` keys.
- **No secrets.** The module has no secret inputs.

### Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

### Usage Examples

Both examples reference the public Git source with `?ref=<version>`. Replace `<version>` with the
release tag your stack pins (for example `aws/security/org/ou/v1.0.0`).

#### Minimal Working Example

See [examples/minimal/main.tf](examples/minimal/main.tf).

#### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf).

### Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name, applied as the Application tag. | `string` | **Required** | Yes |
| `environment` | Environment label: dev, staging or prod. | `string` | **Required** | Yes |
| `parent_id` | Root ID or OU ID for top-level OUs. | `string` | **Required** | Yes |
| `organizational_units` | Map of OU name to `{ parent = optional(string) }`. | `map(object({ parent = optional(string, null) }))` | `{}` | No |
| `tags` | Caller tags, at most 46, no `aws:` keys. | `map(string)` | `{}` | No |

### Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `ou_ids` | Map of OU name to OU ID. | No |
| `ou_arns` | Map of OU name to OU ARN. | No |

### Ownership and lifecycle boundaries

- The module owns the OUs in its map. Removing a key destroys that OU. AWS refuses to delete an OU that
  still holds accounts or child OUs, so move or remove those first.
- The module does not own the root or any OU it was not given.

### Known caveats

- Name uniqueness is enforced by the map key only within this module. An OU created elsewhere with the
  same name is not detected.
- OU quotas (for example OUs per organization and nesting depth) are not checked at plan time.
