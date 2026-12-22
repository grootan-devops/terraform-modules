# Composition test: KMS, VPC and Valkey

Plan-only composition of `security/kms`, `network/vpc` and `database/elasticache/valkey`, wired
through module outputs with mock providers. The key ARN, the VPC ID, the private subnet IDs and the
client security group ID are unknown at plan.

`tests/plan.tftest.hcl` asserts that the plan succeeds with those unknown IDs and that the cache
module's `for_each` keys (users, log groups, alarms) are known at plan. The checks that need the
IDs (key check, subnet VPC and Availability Zone checks) run at apply.

The key policy in `main.tf` carries the ElastiCache and CloudWatch Logs service statements the
module README lists (KP2 and KP3).

Run it in a scratch copy of the repository, never in the working tree:

```sh
terraform init -backend=false
terraform test
```

It creates nothing in AWS: every provider is mocked.
