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

Which resources and services may be used: [09](09-reference-and-services.md) section 8a. Secrets:
[08](08-design-considerations.md) section 8.3.
