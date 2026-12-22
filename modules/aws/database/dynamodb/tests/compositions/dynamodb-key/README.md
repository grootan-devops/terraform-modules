# Composition test: dynamodb-key

A test root, not a module for callers. It wires `security/kms` and `database/dynamodb` the way a
stack does:

- the key is created first with `decrypt_only_arns` for the reader and writer roles (statements
  KP3 and KP4 of the `database/dynamodb` README). The role ARNs come from the naming formula, not
  from module outputs, so the key policy does not depend on the table;
- KP1 (the applying role) is left to that role's identity policy, as the comment in `main.tf`
  states; the account root statement of `security/kms` delegates key access to IAM;
- the table takes the key's `arn` as `kms_key_arn` and the same roles as `reader_role_arns` and
  `writer_role_arns`;
- a Kinesis data stream created in the same stack (ARN unknown at plan) feeds the table's
  `kinesis = { enabled = true, stream_arn = ... }`.

`tests/plan.tftest.hcl` runs `command = plan` with a mock provider only (no AWS calls, account
`111122223333`):

- `plans_with_unknown_key_arn`: the plan succeeds while the key ARN and the Kinesis stream ARN are
  unknown (no dependency cycle between the key and the table; the destination's `count` comes from
  the static `kinesis.enabled`), and the key policy's decrypt-only roles are the table's roles;
- `key_arn_known`: the same plan with the key ARN known at plan (resource override);
- `table_reads_back_key`: the key is created in the same plan, so Terraform defers the table's
  inline key check and its `kms_key_arn` output to apply. This run plans the table module as the
  root with the composed key ARN, and checks that `kms_key_arn` reads back the key module's `arn`,
  that the table is encrypted with it, and that the table policy names the same roles.
