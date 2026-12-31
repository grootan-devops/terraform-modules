# Sandbox helper: key-and-queues

A test helper, not a module for callers. The sandbox test of the event bus (`tests/sandbox/integration.tftest.hcl`) calls it to get
a KMS key with the statement for EventBridge and two encrypted queues, one for events and one for failed events.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
