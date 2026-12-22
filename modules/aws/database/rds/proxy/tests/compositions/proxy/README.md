# Composition test: proxy

A test root, not a module for callers. It wires `security/kms`, `network/vpc`,
`security/secrets-manager` and `database/rds/proxy` the way a stack does:

- the key is created with `security/kms` and its policy names no proxy role (statement KP1 of the
  proxy README is optional), so key, secret and proxy form no dependency cycle;
- the secret is created with `security/secrets-manager` under that key, and its `arn` feeds
  `secret_arns`;
- `network/vpc` `subnet_ids["private"]` becomes `network.subnets` through a `for` expression with
  static labels (`az0`, `az1`, `az2`), and a caller-owned security group feeds
  `network.security_group_ids`;
- an `aws_rds_cluster` created in the same plan feeds `target = { type = "cluster", arn =
  aws_rds_cluster.db.arn }`: the type is a literal and the ARN is unknown at plan (the database
  module's `arn` output takes this place in a stack).

`tests/plan.tftest.hcl` runs one `command = plan` run with mock providers only (no AWS calls,
account `111122223333`). It checks that the proxy plans while the subnet, security group and secret
IDs and the target cluster ARN are unknown, that `role_arn` is the ARN of the role created through
`security/iam/role` (the role ARN alone is made known at plan with `override_during = plan`), and
that `alarm_arns` and `endpoints` are empty by default.

Run it in a scratch copy that keeps the repository layout (the module sources are relative paths),
never in the working tree:

```bash
cd <scratch>/modules/aws/database/rds/proxy/tests/compositions/proxy
terraform init -backend=false -input=false
terraform test
```
