# Composition test: rds-network

A test root, not a module for callers. It wires `security/kms`, `network/vpc`, `integration/sns`
and `database/rds/postgres` the way a stack does:

- one key from `security/kms` with KP1 (the Terraform role as key user and grant user) and KP2 (the
  CloudWatch Logs service principal, one statement per log group, scoped by the
  `aws:logs:arn` encryption context to `/aws/rds/instance/<identifier>/<type>` and the VPC flow log
  group), plus the CloudWatch alarms statement the SNS topic needs;
- the VPC's private subnets as `network.subnet_ids`, and a caller-owned security group as
  `network.security_group_ids` (the RDS module creates none);
- the topic from `integration/sns` (with the RDS alarms as a `cloudwatch` publisher) as
  `alarms.sns_topic_arn`.

`tests/rds_network.tftest.hcl` runs `command = plan` with a mock provider and
`override_during = plan` (no AWS calls, account `111122223333`). It checks that:

- the private subnet IDs of `network/vpc` reach the RDS subnet group;
- the log group ARNs in the key policy encryption contexts match the groups the RDS module creates;
- `endpoint` and `master_user_secret_arn` reach the stack;
- the monitoring role is created and the six default alarms are accepted by the real alarm module.

The private subnet IDs of `network/vpc` are pinned with `override_resource` (mock IDs would fail
the RDS subnet ID pattern), and the RDS module's subnet reads are given distinct AZs. The RDS module's
inline key check reads a key created in the same plan, so Terraform defers it (and the
`kms_key_arn` output) to apply; the unit test asserts the key wiring. The key
policy JSON itself is internal to `security/kms`; the sandbox test covers delivery end to end.

Run it in a scratch copy that keeps the repository layout (the module sources are relative
paths), never in the working tree:

```bash
cd <scratch>/modules/aws/database/rds/postgres/tests/compositions/rds-network
terraform init -backend=false -input=false
terraform test
```
