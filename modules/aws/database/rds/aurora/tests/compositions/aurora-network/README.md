# Composition test: aurora-network

A test root, not a module for callers. It wires `security/kms`, `network/vpc`, `integration/sns`,
a caller-owned security group and `database/rds/aurora` the way a stack does:

- the key is created first with statement KP2 from the Aurora README (the logs service principal,
  scoped by the encryption context to `/aws/rds/cluster/<cluster_identifier>/<type>` for each
  exported type), a flow-log statement for the VPC and a CloudWatch statement for alarm delivery
  to the encrypted topic;
- the VPC's private subnets (`subnet_ids["private"]`) become `network.subnets`, labelled
  `private-<index>`;
- the security group allows PostgreSQL from the VPC CIDR only;
- alarms go to the SNS topic, which lists the cluster's alarm ARNs as publishers.

`tests/aurora_network.tftest.hcl` runs with a mock provider and `command = plan` only (no AWS
calls, account `111122223333`). Nothing exists yet, so the subnet and security group IDs are
unknown at plan and the module's late network checks (one VPC, two AZs, no default security group)
are deferred to apply. It checks that:

- the plan succeeds with unknown subnet and security group IDs;
- the cluster identifier and the instance keys and identifiers are known at plan;
- the log group ARNs in the key policy match the groups the module creates.

The late checks themselves are covered by the module's unit test with overridden data sources.

Run it in a scratch copy that keeps the repository layout (the module sources are relative
paths), never in the working tree:

```bash
cd <scratch>/modules/aws/database/rds/aurora/tests/compositions/aurora-network
terraform init -backend=false -input=false
terraform test
```
