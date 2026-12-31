# 6. Provider and Terraform

## Region and providers

- **No `region` variable and no `provider` block.** The calling stack owns both.
- A resource that must live in another Region takes a `region` field inside its map input, set on the
  resource's own `region` argument (for example `replicas` in `security/kms`).
- Where a resource has no `region` argument, or lives in another account, the module declares
  `configuration_aliases` in `versions.tf` and the stack passes the provider.

## Terraform version

Always the latest stable release. Every new or changed module is written and tested on it, and sets
`required_version` to that minor version or later, for example `>= 1.17.0`. Never a beta or release
candidate.

## Provider version

Always the latest stable release. Every new or changed module sets it as the minimum, for example
`>= 6.75.0`. Set no upper bound: it causes version conflicts for callers.

Before you raise either version, read its changelog and upgrade guide, then run the tests. Record the
change in `CHANGELOG.md`: a higher minimum is a breaking change for callers on an older version.

### A setting that the provider lacks

New settings of AWS come to `hashicorp/aws` later. **`hashicorp/awscc` is not used.** Where a gap matters, a module uses `aws_cloudcontrolapi_resource`: it belongs to `hashicorp/aws` and knows the types of CloudFormation.

| The gap | Do |
| --- | --- |
| A resource of its own that the provider does not have | Make it with Cloud Control, as an input that is off by default |
| A setting of a resource that the module makes | Wait for the provider. Two resources cannot own the same thing, so the whole resource would have to move. Only for a real need, and never in a way that can lose data or a key |
| Nothing in the provider and CloudFormation can use it | Do not build it. The README says why |

Before you build it, check each point in the schema of the type and in the source of the provider:

- The type has handlers to create, read and delete. The feature is no preview, is open for new customers, and works in the usual Regions.
- **Something can use the result.** A list that no job can take, or a copy that nobody can switch to, helps nobody.
- **An update sends only the changed fields.** AWS fills in the rest from a read. A field that AWS cannot read back (`writeOnlyProperties`), such as the key of a database, can get lost that way.
- A change of a field in `createOnlyProperties` makes the resource again. Stop the plan when data would go.
- An error shows only in the apply, so check at plan everything that AWS always refuses.
- When an update fails, Terraform remembers the new settings and does not send them again. For something important compare `properties` with `desired_state`, and say in the README how to repair it.
- Terraform does not see changes by hand, and nothing secret may be in `desired_state`: it is in the state and in the plan.

The list of what is built this way and what is possible is in the [module index](../../modules/aws/README.md#what-only-cloud-control-and-awscc-have). Keep it up to date, and go back to the normal resource when the provider has it.

### Check again what was not possible

Each time you raise the provider version, and before each release of a module, go through the settings that
Terraform could not control before:

1. Find the lists: `rg -l "What this module cannot set" modules`.
2. For each setting, look in the changelog and schema of the new provider version, and in the linked issue.
3. **Available now:** add it to the module as an optional input that is off by default, with tests. Remove it from
   the list, and write it in `CHANGELOG.md`.
4. **Still not available:** update the version and date of the check.

Adding the input must not change anything for callers who set the value by hand. Tell them in `CHANGELOG.md` how to
import it.

Which resources and services may be used: [09](09-reference-and-services.md) section 8a. Secrets:
[08](08-design-considerations.md) section 8.3.
