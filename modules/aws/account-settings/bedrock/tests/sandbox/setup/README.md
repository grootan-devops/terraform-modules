# Sandbox helper: setup

A test helper, not a module for callers. The sandbox test of `account-settings/bedrock` (`tests/sandbox/integration.tftest.hcl`) calls
it once to get a small guardrail with a published version, and the account ID and Region for the key policy and bucket policy.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
