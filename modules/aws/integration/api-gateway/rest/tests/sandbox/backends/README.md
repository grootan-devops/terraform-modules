# Sandbox helper: backends

A test helper, not a module for callers. The sandbox test of the REST API (`tests/sandbox/integration.tftest.hcl`) calls it to get a
Lambda function, a Cognito user pool, a queue, an event bus and an API key. They are made in a CloudFormation stack, so that the value
of the API key never reaches the Terraform state.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
