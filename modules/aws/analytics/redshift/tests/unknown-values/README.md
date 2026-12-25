# Test helper: unknown-values

A test helper, not a module for callers. It calls the Redshift module with ARNs that are known only after the apply, as when a bucket and
a key are made in the same run.

`tests/unit.tftest.hcl` checks with a mock provider that the plan and the apply work.
