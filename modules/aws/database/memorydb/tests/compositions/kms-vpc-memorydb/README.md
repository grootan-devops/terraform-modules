# Composition test: KMS, VPC, SNS and MemoryDB

Plan-only composition of `security/kms`, `network/vpc`, `integration/sns` and `database/memorydb`,
wired through module outputs with mock providers. The key ARN, the VPC ID, the private subnet IDs
and the client security group ID are unknown at plan. The alarm topic ARN is overridden to a known
value at plan so the module's `alarm_actions` check can be evaluated; with an unknown ARN the check
is "known after apply", which `terraform test` reports as an error.

`tests/plan.tftest.hcl` asserts that the plan succeeds with those unknown IDs and that the MemoryDB
module's `for_each` keys (users, subnets, alarms) are known at plan. The checks that need the IDs
(key check, subnet VPC and Availability Zone checks) run at apply.

The `integration/sns` topic feeds `alarms.sns_topic_arn` only. `notification_topic_arn` stays null,
because `integration/sns` topics are always encrypted and MemoryDB must not publish to an encrypted
topic. The key policy names the applying role as a key user (README statement KP1).

Run it in a scratch copy of the repository, never in the working tree:

```sh
terraform init -backend=false
terraform test
```

It creates nothing in AWS: every provider is mocked.
