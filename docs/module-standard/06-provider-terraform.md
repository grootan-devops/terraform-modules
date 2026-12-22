## 6. Provider and Terraform

### Region and providers

- **No `region` variable and no `provider` block.** The calling stack owns both.
- A resource that must live in another Region takes a `region` field inside its map input, set on the
  resource's own `region` argument (for example `replicas` in `security/kms`).
- Where a resource has no `region` argument, or lives in another account, the module declares
  `configuration_aliases` in `versions.tf` and the stack passes the provider.

### Terraform version

Always the latest stable release. Every new or changed module is written and tested on it, and sets
`required_version` to that minor version or later, for example `>= 1.17.0`. Never a beta or release
candidate.

### Provider version

Always the latest stable release. Every new or changed module sets it as the minimum, for example
`>= 6.75.0`. Set no upper bound: it causes version conflicts for callers.

Before you raise either version, read its changelog and upgrade guide, then run the tests. Record the
change in `CHANGELOG.md`: a higher minimum is a breaking change for callers on an older version.

#### Check again what was not possible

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
