# Sandbox helper: source

A test helper, not a module for callers. The traffic mirror sandbox test (`tests/sandbox/integration.tftest.hcl`) calls
it twice to get a network interface of a supported instance type: one as the mirror source, one as a target.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
