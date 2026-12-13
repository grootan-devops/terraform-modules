## 7. Verification gate

Every PR that touches a module runs:

1. `terraform fmt -check`
2. `terraform validate`
3. `tflint` with the AWS ruleset
4. `trivy` or `checkov`
5. `terraform-docs` check against the module README
6. Native `tests/unit.tftest.hcl` with mock providers
7. `tests/integration.tftest.hcl` in a sandbox account, on a schedule or label
8. `make contracts`, which runs `tests/verify_modules.py`

Each module ships `examples/minimal` (three to five inputs) and `examples/complete`, using the
external caller `source` syntax so they can be copied as-is.

## 8. Pilot and rollout

Pilot: the SQS module at **`modules/aws/integration/sqs`**. Its current contents are the older
layout, and the pilot replaces them. The new version already has a DLQ, KMS, redrive, policy handling and integration
contracts, and it has no owned stateful dependency. The pilot sets:

- No top-level `create` switch. Per-object switches: `alarms.create` (off by default),
  `kms.create` (on by default). The DLQ is always created.
- `alarms` object with the keys listed in 3.1, including `disabled`.
- `kms` object with `create`, `key_id`, `administrator_arns` and `deletion_window_in_days`, with
  `create = false` using SQS-owned encryption.
- `dlq.message_retention_seconds` and `queue.message_retention_seconds` (7-day default, capped at 14).
  No backup vault, because AWS Backup does not support SQS.
- `producers` and `event_sources` as ARN maps, with types derived from the ARN, and
  `queue_policy_statements` for anything else.
- No environment-driven defaults and no prod preconditions.
- `examples/minimal` and `examples/complete`.

After the pilot is reviewed, the same shape applies to Lambda, DynamoDB, RDS, ECS, ALB and S3,
in that order. Then `patterns/async-worker` is built on SQS and Lambda.
