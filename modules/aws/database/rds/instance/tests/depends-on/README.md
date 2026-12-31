# Test helper: depends-on

A test helper, not a module for callers. It calls the database module with `depends_on`. Terraform then reads the data sources of the
module only in the apply, as soon as something in `depends_on` changes.

`tests/unit.tftest.hcl` checks with a mock provider that the plan works in the first run and in later ones, and that the database stays.
