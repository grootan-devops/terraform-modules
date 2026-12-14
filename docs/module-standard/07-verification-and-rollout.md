## 7. Verification gate

Modules are written and validated against the latest stable Terraform release. Older releases are
not tested.

Every PR that touches a module runs:

1. `terraform fmt -check`
2. `terraform validate`
3. `tflint` with the AWS ruleset
4. `trivy` or `checkov`
5. `terraform-docs` check against the module README
6. Native `tests/unit.tftest.hcl` with mock providers
7. `tests/sandbox/integration.tftest.hcl` in a sandbox account, on a schedule or label, run with
   `terraform test -test-directory=tests/sandbox`. A plain `terraform test` reads only top-level
   `tests/*.tftest.hcl` and never applies to AWS
8. `make contracts`, which runs `tests/verify_modules.py`

Each module ships `examples/minimal` (three to five inputs) and `examples/complete`, using the
external caller `source` syntax so they can be copied as-is.

## 8. Pilot and rollout

Pilot: the SQS module at **`modules/aws/integration/sqs`**. Its current contents are the older
layout, and the pilot replaces them. The new version already has a DLQ, KMS, redrive, policy handling and integration
contracts, and it has no owned stateful dependency. The pilot sets:

- Switches per section 2; the DLQ is always created.
- `alarms` object with the keys listed in 3.1, including `disabled`.
- `kms_key_arn` per section 3.3, on the queue and the DLQ (SQS specifics in section 8a.1).
- `dlq.message_retention_seconds` and `queue.message_retention_seconds` (7-day default, capped at 14).
  No backup vault, because AWS Backup does not support SQS.
- `producers` and `event_sources` as ARN maps, with types derived from the ARN, and
  `queue_policy_statements` for anything else.
- Environment handled as a label (section 2).
- `examples/minimal` and `examples/complete`.

After the pilot is reviewed, the same shape applies to Lambda, DynamoDB, RDS, ECS, ALB and S3,
in that order. Then `patterns/async-worker` is built on SQS and Lambda.
