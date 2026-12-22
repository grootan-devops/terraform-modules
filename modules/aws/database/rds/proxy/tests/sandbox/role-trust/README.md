# Sandbox helper: role-trust

A test helper, not a module for callers. The proxy's sandbox test
(`tests/sandbox/integration.tftest.hcl`, run `s1_trust_policy`) calls it to read the proxy role's
trust policy with `data "aws_iam_role"` and assert that only `rds.amazonaws.com` can assume the
role, with no conditions. A root test cannot reference resources inside the `security/iam/role`
child (Terraform 1.16.0, OQ19), and the role module does not output its trust policy.

It creates nothing. `tests/unit.tftest.hcl` checks the decoding with a mock provider only.
