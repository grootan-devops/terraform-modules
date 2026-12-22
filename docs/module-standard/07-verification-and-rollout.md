## 7. Verification gate

Modules are written and validated against the latest stable Terraform release. Older releases are
not tested.

Every PR that touches a module runs:

1. `terraform fmt -check`
2. `terraform validate`
3. `tflint` with the AWS ruleset
4. `trivy` or `checkov`
5. `terraform-docs` check against the module README
6. Native `tests/unit.tftest.hcl` with mock providers
7. `tests/sandbox/integration.tftest.hcl` in a sandbox account, on a schedule or label, run with
   `terraform test -test-directory=tests/sandbox`. A plain `terraform test` reads only top-level
   `tests/*.tftest.hcl` and never applies to AWS
8. `make contracts`, which runs `tests/verify_modules.py`

Each module ships `examples/minimal` (three to five inputs) and `examples/complete`, using the
external caller `source` syntax so they can be copied as-is.
