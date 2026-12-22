# Composition test: secrets

A test root, not a module for callers. It wires `security/iam/role`, `security/kms` and
`security/secrets-manager` the way a stack does:

- the reader role is created with `security/iam/role`;
- the key is created with `security/kms`, with the reader role in `decrypt_only_arns`
  (`kms:Decrypt`);
- the key's `arn` is passed to the secret as `kms_key_arn`, and the reader role's ARN to
  `reader_role_arns`;
- the value comes from an ephemeral root variable with counter `1`.

`tests/secrets.tftest.hcl` uses a mock provider only (no credentials, no AWS calls, account
`111122223333`). It has two runs:

- `role_feeds_policy_plan` (`command = plan`, with plan-time overrides for the role and key
  ARNs): the reader role is in the caller's account, so the secret's same-account precondition on
  the resource policy passes at plan, and the key ARN from `security/kms` is what the secret gets.
- `key_feeds_secret` (`command = apply`, in memory against the mock provider): the secret's key
  check reads a key created in the same plan, so Terraform defers that read to apply. This run
  checks that the secret reads back the key created by `security/kms` (`kms_key_arn` output, the
  value set as the secret's `kms_key_id`), that the secret gets the rendered name, and that the
  version is written and only its ID is exported.

The resource policy JSON and the `kms_key_id` argument are asserted in the module's unit test.
The key policy is internal to `security/kms` and has no output.

Run it in a scratch copy that keeps the repository layout (the module sources are relative
paths), never in the working tree:

```bash
cd <scratch>/modules/aws/security/secrets-manager/tests/compositions/secrets
terraform init -backend=false -input=false
terraform test
```
