# Sandbox helper: organization

A test helper, not a module for callers. The sandbox test of `ai/bedrock` (`tests/sandbox/integration.tftest.hcl`) calls it once to read the ID
of the organization of the sandbox account, for `shared_with`. It creates nothing. It fails if the account is in no organization.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
