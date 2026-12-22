# Composition test: queue-dlq

A test root, not a module for callers. It wires `security/kms`, `integration/dlq` and
`integration/sqs` the way a stack does: one key for both queues, the dead-letter queue's
`source_queue_arns` set to the source queue's `arn`, and the source queue's
`dead_letter_queue_arn` set to the dead-letter queue's `arn`.

`tests/queue_dlq.tftest.hcl` runs with a mock provider only (no AWS calls, account
`111122223333`). It checks that the plan and apply build with no dependency cycle, that both
queues use the composed key, and that the two modules' alarm keys are disjoint and together are
`queue_oldest_message_age`, `dlq_visible_messages` and `dlq_oldest_message_age`.

A test assertion cannot read a resource inside a child module, so two more runs apply each queue
module on its own (`run` blocks with a `module` source) with the ARNs the composition produced:
the source queue's redrive policy points at the composed DLQ ARN with `maxReceiveCount` 5, and the
DLQ's redrive allow policy is `byQueue` with the composed source queue ARN.

Run it in a scratch copy that keeps the repository layout (the module sources are relative
paths), never in the working tree:

```bash
cd <scratch>/modules/aws/integration/sqs/tests/compositions/queue-dlq
terraform init -backend=false -input=false
terraform test
```

The mock key check returns the composed key's ARN by construction, so the shared-key assertions
prove the wiring (both modules receive `module.kms.arn`), not AWS behaviour.
