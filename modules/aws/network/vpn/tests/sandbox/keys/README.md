# Sandbox helper: keys

A test helper, not a module for callers. The sandbox test of the VPN module (`tests/sandbox/integration.tftest.hcl`) calls
it to get a secret with two pre-shared keys, because `security/secrets-manager` never writes a value.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
