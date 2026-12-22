# Composition test: vpc-logs

A test root, not a module for callers. It wires `security/kms` and `network/vpc` the way a stack
does: the key is created first with statement KP1 (the logs service principal, scoped by the
encryption context to the flow log group `/aws/vpc/<rendered_name>/flow-logs`), and its `arn` is
passed to the VPC as `kms_key_arn`.

`tests/vpc_logs.tftest.hcl` runs with a mock provider only (no AWS calls, account
`111122223333`). It checks that:

- the VPC reads back the key created by `security/kms`;
- the log group ARN in the key policy's encryption context follows the VPC's rendered name, and
  equals the VPC's `flow_log_group_arn` (no `:*` suffix; the log group ARN comes from the mock);
- the flow log role is created;
- `subnet_ids["private"]` has one subnet per AZ.

The log group's name and key and the role name are asserted in the module's unit test
(`module.flow_log_group[0]`, `module.flow_log_role[0]`). The role's trust policy is internal to
`security/iam/role` and has no output; the sandbox test covers delivery end to end.

Run it in a scratch copy that keeps the repository layout (the module sources are relative
paths), never in the working tree:

```bash
cd <scratch>/modules/aws/network/vpc/tests/compositions/vpc-logs
terraform init -backend=false -input=false
terraform test
```
