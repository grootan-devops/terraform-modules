## 5. State safety and versioning

- `for_each` over `count` for every collection, keyed by stable strings.
- **No backward compatibility is kept.** Renamed inputs, changed object shapes and removed options
  are breaking changes. Do not keep deprecated variables, shim locals or `check` warnings for them.
- **Resource recreation is an accepted breaking change.** Do not add `moved` or `removed` blocks to
  preserve state when the layout changes. Record the recreation in the root `CHANGELOG.md` so consumers can
  plan for it.
- Breaking changes bump the major version (or the minor version while a module is pre-1.0).
  Additive changes bump the minor version.
- Every release is recorded in the root `CHANGELOG.md`, including breaking changes and any resource recreation. A module has no
  changelog of its own.
