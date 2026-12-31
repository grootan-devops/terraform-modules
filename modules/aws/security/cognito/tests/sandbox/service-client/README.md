# Sandbox helper: service client

A test helper, not a module for callers. The sandbox test of Cognito (`tests/sandbox/integration.tftest.hcl`) calls it to get a client
with a name as Amazon OpenSearch Service gives it, without an OpenSearch domain.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
