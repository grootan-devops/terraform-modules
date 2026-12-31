# Sandbox helper: agent-code

A test helper, not a module for callers. The sandbox test of the agent (`tests/sandbox/integration.tftest.hcl`) calls it to put a small zip into
a bucket: a `main.py` that answers `/ping` and `/invocations` on port 8080 with the name of the agent. To read it, copy `content_base64` of
`main.tf` into `base64 -d > agent.zip`.

`tests/unit.tftest.hcl` checks the helper with a mock provider only.
