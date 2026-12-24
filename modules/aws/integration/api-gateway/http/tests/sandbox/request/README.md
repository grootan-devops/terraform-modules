# Sandbox helper: request

A test helper, not a module for callers. The sandbox test (`tests/sandbox/integration.tftest.hcl`) calls it to send real requests
and WebSocket messages to the API with the function of the helper `function`, and to read each answer.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
