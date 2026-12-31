# Sandbox helper: two-regions

A test helper, not a module for callers. The sandbox test of DSQL (`tests/sandbox/integration.tftest.hcl`) calls it to make two connected
clusters in one run: each call of the module gets the ARN of the other one.

`tests/unit.tftest.hcl` checks with mock providers that this works without a cycle.
