# Composition test: ecr

A test root, not a module for callers. It wires `security/kms`, two `security/iam/role` roles and
`compute/ecr` the way a stack does:

- the key is created with statement KP2 for the deployer role (`grant_user_arns` and
  `key_user_arns`); the key policy names the deployer, never the repository, so there is no cycle;
- the puller (ECS task execution) and pusher (CodeBuild) roles take `pull_policy_json` and
  `push_policy_json` as inline policies, and the repository policy takes their ARNs.

`tests/ecr.tftest.hcl` runs plan only, with mock providers (no AWS calls, account
`111122223333`):

- `unknown_arns_plan`: every role ARN and the key ARN are unknown at plan. The plan succeeds, so
  the repository policy's `for_each` (driven by the length of the principal lists, which are
  lists, not sets) is known at plan, and the graph has no cycle. Asserts the repository name and
  the encryption-context repository ARN, both known at plan.
- `wiring_plan`: with mock values applied during plan (`override_during = plan`, Terraform 1.11 or
  later). Asserts that the key module's `arn` is known (it is what `compute/ecr` gets as
  `kms_key_arn`), that the repository ARN equals the ARN a key policy names in
  `kms:EncryptionContext:aws:ecr:arn`, that the identity policies name the repository ARN, and
  that the role ARNs reach the module.
- `repository_plan`: `compute/ecr` as the run's root, given the key and role ARNs from
  `wiring_plan`. Asserts that `aws_ecr_repository_policy.this["policy"]` is planned and grants
  pull to the puller and push to the pusher, that the repository's `encryption_configuration`
  key equals the key module's `arn`, and that the `kms_key_arn` output equals that `arn`.

Limits, and why the last run exists:

- The module's inline key check reads a key that the same plan creates, so Terraform defers that
  read, and the module's `kms_key_arn` output, to apply. An `override_data` does not change that.
- A test cannot reference resources inside `module.ecr` (only its outputs), so the planned policy
  and the repository's key are asserted with the module as the run's root.
- A plan run cannot pass unknown values to a later run, so `repository_plan` uses the known values
  from `wiring_plan`. The unknown-ARN case is covered by `unknown_arns_plan` succeeding.
- Under mocks the key data source returns its mock ARN (the key module's mocked `arn`), so
  `repository_plan` shows that the module puts the key it reads back on the repository and the
  output. That a real read-back equals the key's ARN is checked by the sandbox test.

Run it in a scratch copy that keeps the repository layout (the module sources are relative
paths), never in the working tree:

```bash
cd <scratch>/modules/aws/compute/ecr/tests/compositions/ecr
terraform init -backend=false -input=false
terraform test
```
