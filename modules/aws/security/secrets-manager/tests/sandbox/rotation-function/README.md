# Sandbox helper: rotation-function

A test helper, not a module for callers. The sandbox test of the secret (`tests/sandbox/integration.tftest.hcl`) calls it to
store a first value and to get a Lambda function that does nothing. AWS then accepts the rotation settings.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
