# Sandbox helper: key-and-login

A test helper, not a module for callers. The sandbox test of the gateway (`tests/sandbox/integration.tftest.hcl`) calls it to get a KMS
key, two secrets with a value that opens nothing, and a role that may call the gateway.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
