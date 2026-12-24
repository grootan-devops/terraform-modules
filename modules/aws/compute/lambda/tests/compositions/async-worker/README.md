# Composition test: async-worker

A test root, not a module for callers. It wires `security/kms`, `integration/sqs`
and `compute/lambda` the way a stack does:

- the key is created first with the caller key policy statements K1 (deployer grant and key user),
  K2 (`lambda.amazonaws.com`, encryption context = the function ARN), K3 (the Regional logs
  principal, encryption context = `/aws/lambda/<function name>`) and K4 (the Regional Lambda
  principal for event source mapping filter criteria). The function and log group ARNs come from
  the naming formula, never from module outputs, so the key does not depend on the function;
- the trigger queue (`integration/sqs`) creates its own dead-letter queue and lets
  the function's `role_arn` consume through `consumers`;
- the function takes the queue `arn` and a DynamoDB stream ARN as `event_sources`, and a second
  call of `integration/sqs` with `dead_letter_queue = { create = false }` as `failure_destination`, whose `producers` names the function's `role_arn`.

`tests/async_worker.tftest.hcl` runs `command = plan` with a mock provider only (no AWS calls,
account `111122223333`). Resource overrides apply during plan so module outputs are known. It
checks that:

- the plan succeeds with the queue and role referencing each other (no cycle, risk R12);
- the wiring maps `local.lambda_event_sources` and `local.queue_consumers`, which the module
  calls receive and the root exposes as outputs, point at the composed queue `arn` (and stream)
  and at the composed Lambda `role_arn`;
- both sources get a mapping;
- the key policy statements K2, K3 and K4 name the formula-built function ARN, log group ARN and
  mapping ARN pattern, and those equal the module outputs;
- the failure destination is neither the trigger queue nor its DLQ (V40);
- the queue visibility timeout set at the root is at least six times the function timeout (R10);
- the Lambda event-source policy names the queue ARN and the queue policy names the Lambda
  `role_arn` (runs 2 and 3, below).

The key is created in the same plan, so Terraform defers every module's inline key check and its
`kms_key_arn` output to apply (risk R4); the module unit tests cover the read-back.

The generated execution role policies and the queue policy are built inside their modules, and a
test assertion cannot address a child module's resources. Two more plan runs therefore load each
module as the test root (`module { source = ... }`), fed with the same wiring maps the composition
passed to its module calls (outputs of the composed run), and decode the rendered policy:

- `lambda_policy_names_queue_arn`: the `event_sources` role policy statement `Sourceorders` names
  the trigger queue `arn` the composition wired in;
- `queue_policy_names_role_arn`: the queue policy statement `Consumers` names the Lambda
  `role_arn`.

The sandbox test covers delivery end to end.

Run it in a scratch copy that keeps the repository layout (the module sources are relative
paths), never in the working tree:

```bash
cd <scratch>/modules/aws/compute/lambda/tests/compositions/async-worker
terraform init -backend=false -input=false
terraform test
```
