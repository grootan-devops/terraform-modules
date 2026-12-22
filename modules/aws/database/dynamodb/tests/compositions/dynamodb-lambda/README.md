# Composition test: dynamodb-lambda

A test root, not a module for callers. It wires `security/kms`, `database/dynamodb` and
`compute/lambda` the way a stack does:

- one key encrypts the table and the function; the function's key policy statements (package and
  log group) follow the `compute/lambda` README, with the function and log group ARNs built from
  the naming formula. Stream readers need no key action (spec O6), so the table adds none;
- the function's `role_arn` goes into the table's `writer_role_arns`;
- the table's `stream_arn` (stream on) goes into the function's `event_sources`.

`tests/plan.tftest.hcl` runs `command = plan` with a mock provider only (no AWS calls, account
`111122223333`):

- `plans_with_unknown_role_arn`: the plan succeeds while the Lambda role ARN is unknown; the
  role-map label and the `event_sources` key are static, so no `for_each` key of the table module
  is unknown, and the two directions of wiring form no cycle. The stream ARN is made known at plan
  (table override) because `compute/lambda` cannot plan with an unknown stream ARN: its generated
  inline policy map filters on the (unknown) policy value, so `security/iam/role` receives unknown
  `for_each` keys. Until `compute/lambda` is fixed, a stack creates the table first and wires
  `stream_arn` into the function in a second apply;
- `arns_known`: the same plan with the ARNs known at plan (resource overrides); the stream ARN
  flows into `event_sources`;
- `table_policy_names_lambda_role`: plans the table module as the root with the composed role ARN
  and checks that the table policy statement `Writers` names it (a test assertion cannot address
  a child module's resources);
- `lambda_policy_names_stream`: plans the Lambda module as the root with the composed stream ARN
  and checks that its event-source policy names it.
