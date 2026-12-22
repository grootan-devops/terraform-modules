# Composition test: backup-sns

A test root, not a module for callers. It wires `integration/sns` and `storage/backup` the way a
stack does: the topic's `publishers` holds the vault's `vault_arn` (publisher type `backup`, so the
topic policy lets `backup.amazonaws.com` publish), and the backup module's `notifications.topic_arn`
is the topic's `arn`. One customer managed key ARN encrypts both.

`tests/backup_sns.tftest.hcl` runs with a mock provider only (no AWS calls, account
`111122223333`). It checks that the configuration plans and applies with no dependency cycle, that
each module's ARN reaches the other, and that both modules report the composed key.

Run it in a scratch copy that keeps the repository layout (the module sources are relative
paths), never in the working tree:

```bash
cd <scratch>/modules/aws/storage/backup/tests/compositions/backup-sns
terraform init -backend=false -input=false
terraform test
```

The mock answers every key check with the composed key and returns fixed ARNs, so the test proves
the wiring and the absence of a cycle, not AWS behaviour. Delivery of notifications through the
topic policy and the topic key is checked by the module's sandbox test.
