# Sandbox helper: targets

A test helper, not a module for callers. The sandbox test of the rules (`tests/sandbox/integration.tftest.hcl`) calls it to get a
Lambda function that does nothing, a state machine that ends at once, and a Route 53 health check for the global endpoint.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
