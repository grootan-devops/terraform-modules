# Sandbox helper: backend

A test helper, not a module for callers. The sandbox test of the API (`tests/sandbox/integration.tftest.hcl`) calls it to get a
DynamoDB table and a Lambda function that says yes to everybody.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
