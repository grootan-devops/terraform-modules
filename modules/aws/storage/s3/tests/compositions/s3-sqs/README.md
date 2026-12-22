# Composition test: s3-sqs

A test root, not a module for callers. It wires `security/kms`, `storage/s3`, `integration/sqs`
and `integration/dlq` the way a stack does: one key for the bucket and both queues, the bucket's
`notifications.queues` set to the queue's `arn`, and the queue's `producers` set to the bucket's
`arn`, so the queue policy lets `s3.amazonaws.com` send for that bucket only.

`tests/s3_sqs.tftest.hcl` runs with a mock provider only (no AWS calls, account `111122223333`,
Region `us-east-1`). It checks that:

- the composition applies with no dependency cycle (`storage/s3` and `integration/sqs` outputs read
  only their own bucket or queue, never the policy or notification resources);
- the bucket and the queue use the composed key;
- the `integration/sqs` queue policy renders `Produceruploads` with `s3.amazonaws.com`,
  `sqs:SendMessage` only, `ArnLike aws:SourceArn` = the composed bucket ARN and
  `StringEquals aws:SourceAccount` = the account;
- the `storage/s3` notification targets the composed queue ARN.

A test assertion cannot read a resource inside a child module, so the last two checks run each
module on its own (`run` blocks with a `module` source) with the ARNs the composition produced.

Run it in a scratch copy that keeps the repository layout (the module sources are relative
paths), never in the working tree:

```bash
cd <scratch>/modules/aws/storage/s3/tests/compositions/s3-sqs
terraform init -backend=false -input=false
terraform test
```

In a real stack S3 validates the destination when it writes the notification configuration, so
the queue policy must exist first (see the `storage/s3` README, Notifications order). A single
apply can fail once on that check; apply again after the queue policy exists.
