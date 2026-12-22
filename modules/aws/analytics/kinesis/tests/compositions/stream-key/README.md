# Composition: stream-key

Plan-only test fixture for `analytics/kinesis`. It is not a published module.

- `security/kms` creates the stream key. Its `arn` feeds `kms_key_arn`.
- `security/iam/role` creates a reader role. Its `arn` feeds `consumer_role_arns` and the
  `role_arns` of the `analytics` enhanced fan-out consumer. The role takes the stream's
  `consumer_policy_json` and `consumer_efo_policy_json["analytics"]` as inline policies.
- Two `aws_lambda_event_source_mapping` resources take the stream `arn` and the consumer ARN.

What the test proves: with the key ARN and the role ARN unknown at plan, the module's input
validations, its inline key check and its role preconditions defer to apply, and the wiring has
no dependency cycle.

Run it from this directory with `terraform init -backend=false` and `terraform test`. The test
uses a mock provider only.
