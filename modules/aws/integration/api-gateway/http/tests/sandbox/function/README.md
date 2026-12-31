# Sandbox helper: function

A test helper, not a module for callers. The sandbox test (`tests/sandbox/integration.tftest.hcl`) calls it to get one small Lambda
function, `index.py`. The function answers `ok` to a route, allows every caller as an authorizer, and calls an HTTP or WebSocket
address for the helper `request`.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
