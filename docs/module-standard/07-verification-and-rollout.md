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

Pilot: **`modules/aws/integration/sqs`**. It already has a DLQ, KMS, redrive and policy
handling, and it is an integration module with no owned stateful dependency. The pilot adds:

- `create` switch
- `alarms` object with the keys listed in 3.1
- `kms` object with `create` and `existing` modes, replacing `kms_key_arn`, through a `moved`
  block for the old input
- `retention` for the queue and DLQ (7-day default, caller-configurable, capped at 14). No backup
  vault, because AWS Backup does not support SQS.
- `environment` defaults and prod preconditions
- `examples/minimal` and `examples/complete`

After the pilot is reviewed, the same shape applies to Lambda, DynamoDB, RDS, ECS, ALB and S3,
in that order. Then `patterns/async-worker` is built on SQS and Lambda.
