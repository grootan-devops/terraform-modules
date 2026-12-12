## 5. State safety and versioning

- `for_each` over `count` for every collection, keyed by stable strings.
- Every refactor ships `moved` blocks. Removals ship `removed` blocks.
- **Renaming an input is not a state move.** `moved` only moves resources, so renaming a variable such
  as `kms_key_arn` → `kms` needs a different path. Keep the old variable as `optional(..., null)` for
  one minor version, map it into the new object in `locals` with `coalesce`, and add a `check` block
  whose assertion fails when the old variable is set. A failed `check` shows as a warning, not an
  error, so consumers see it without a broken plan. Remove the old variable in the next major
  version, and record both steps in `CHANGELOG.md` and `MIGRATION.md`.
- **Known risk: IAM eventual consistency.** When a role and a KMS key policy that names the role are
  created in the same apply, the first apply can fail with an invalid-principal error. Reference the
  role's ARN only after the role exists, and document the retry in the module README.
- Each module is released with its own semver tag, for example `aws/sqs/v1.1.0`. Consumers pin
  tags, never `main`.
- Breaking changes bump the major version. Additive changes bump the minor version. Every release is
  recorded in `CHANGELOG.md`.
