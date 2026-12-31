# Sandbox helper: surroundings

A test helper, not a module for callers. The sandbox test of the cluster (`tests/sandbox/integration.tftest.hcl`) calls it to get a prefix list, a
placement group, and reserved room for one server. The reserved room costs as much as the server from the start. The node that uses it costs nothing more.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
