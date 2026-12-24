# Sandbox helper: secret

A test helper, not a module for callers. The sandbox test of the database (`tests/sandbox/integration.tftest.hcl`) calls it to get a
secret with a random password. The password is never in the state. In real use you make the secret and write its value yourself.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
