# Composition test: efs-network

A test root, not a module for callers. It wires `security/kms`, `network/vpc`, `storage/efs` and
`storage/backup` the way a stack does:

- the key is created first, with KP1 (the deploying role as key user and grant user) and KP2 (the
  `elasticfilesystem.amazonaws.com` service principal scoped by `source_accounts`) from the EFS
  module README, and its `arn` is passed to the VPC, the file system and the backup vault;
- `network/vpc` `subnet_ids["private"]` becomes `network.subnets` through a `for` expression keyed
  `az<index>`;
- the caller owns the mount target security group (inbound TCP 2049);
- the EFS native backup policy is off (`backup.enabled = false`) and `storage/backup` selects the
  file system by `arn`, so one backup stream runs, in a vault encrypted with the caller's key.

`tests/plan.tftest.hcl` runs `command = plan` with a mock provider only (no AWS calls, account
`111122223333`). The key and the file system get their mock values at plan
(`override_during = plan`); the VPC, subnets and security group do not, so their IDs are unknown
at plan. It checks that:

- the plan succeeds with unknown subnet and group IDs, and the mount target labels equal the
  private subnet count (no unknown `for_each` keys);
- the backup selection contains the file system ARN;
- the key policy input names the EFS service principal.

The file system's key check (`data.aws_kms_key`) depends on a key created in the same run, so
Terraform reads it at apply and `module.efs.kms_key_arn` is unknown at plan; the module's unit test
asserts that `kms_key_arn` is read back. A successful plan also shows there is no dependency cycle
between the key and the file system. The key policy document itself is internal to `security/kms` and has no output; that module's
unit test asserts how `service_principals` become statements.

Run it in a scratch copy that keeps the repository layout (the module sources are relative
paths), never in the working tree:

```bash
cd <scratch>/modules/aws/storage/efs/tests/compositions/efs-network
terraform init -backend=false -input=false
terraform test
```
