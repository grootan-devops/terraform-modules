## 5. State safety and versioning

- `for_each` over `count` for every collection, keyed by stable strings.
- **No backward compatibility is kept.** Renamed inputs, changed object shapes and removed options
  are breaking changes. Do not keep deprecated variables, shim locals or `check` warnings for them.
- **Resource recreation is an accepted breaking change.** Do not add `moved` or `removed` blocks to
  preserve state when the layout changes. Record the recreation in `CHANGELOG.md` so consumers can
  plan for it.
- Breaking changes bump the major version (or the minor version while a module is pre-1.0).
  Additive changes bump the minor version.
- **Known risk: IAM eventual consistency.** When a role and a KMS key policy that names the role are
  created in the same apply (for example a caller stack that creates the key with `security/kms`
  and puts a service module's role ARN in its key policy), the first apply can fail with an
  invalid-principal error. Reference the
  role's ARN only after the role exists, and document the retry in the module README.
- Each module is released with its own semver tag, for example `aws/sqs/v1.1.0`. Consumers pin
  tags, never `main`.
- Every release is recorded in `CHANGELOG.md`, including breaking changes and any resource recreation.
