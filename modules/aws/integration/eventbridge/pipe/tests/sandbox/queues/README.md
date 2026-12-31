# Sandbox helper: queues

A test helper, not a module for callers. The sandbox test of the pipe (`tests/sandbox/integration.tftest.hcl`) calls it to get two
queues, one stream, and an ECS cluster with a task definition. No task ever runs.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
