# Development and testing

## Verify a change

```bash
make verify MODULE=modules/aws/security/kms   # everything, for one module
make verify CHANGED=origin/main               # what differs from main, and every module and blueprint that uses it
make verify                                   # everything, for every module and every blueprint
make contracts                                # contract checks only, no tools required
make blueprints                               # only the blueprints
```

`make verify` needs `terraform`, `tflint`, `trivy` and `terraform-docs`, and `terragrunt` for the blueprints. What each step checks is in
[file 07 of the module standard](module-standard/07-verification-and-rollout.md). Terraform runs in a
scratch copy, so nothing is written to the working tree. `JOBS=8` checks eight modules at a time, and `PART=2/6` only a part of all
modules, as the pipeline does.

### Check a blueprint or a project

```bash
python3 tests/verify_blueprints.py --blueprint web-app --blueprint worker   # only these
python3 tests/verify_blueprints.py --static-only                            # no tools, some seconds
python3 tests/verify_blueprints.py --project ../shop-infra                  # a project that blueprints/new.py made
```

Run it after a change in `blueprints/`, and after a change of a module that a blueprint uses: `make verify MODULE=...` leaves the blueprints out. What it checks is
in [file 07](module-standard/07-verification-and-rollout.md#the-check-of-the-blueprints). A blueprint has no tests in its folder: the answers of AWS that it needs, and the guide for
[a try in a sandbox account](../tests/blueprints/SANDBOX.md), are in `tests/blueprints/`.

The rules of the gate for AWS modules are only there. For OneUptime (`modules/oneuptime`) these differ:

- `required_version` is at least `>= 1.9.0`, with the provider `oneuptime/oneuptime`.
- `application` is the only governance variable, and a `locals` block sets the labels.
- An internal submodule needs its own README and tests, and takes its variables and published examples from the parent.

No Markdown file may point a module `source` at a relative path: a reader copies it into another repository.

Individual commands, run inside a module directory:

```bash
terraform fmt -recursive .
terraform init -backend=false
terraform validate
terraform test          # tests/*.tftest.hcl; the suites need Terraform >= 1.10 (state_key)
```

## The data file for tools

`modules/aws/catalog.json` has the contract of every AWS module in one file. `tests/catalog.py --write` writes it from the READMEs and the
code, and the gate fails when it is old. Tools read it at the release that a project pins, such as the skill
[`aws-tf-module-consumer`](https://github.com/grootan-devops/ai-skills/tree/main/aws-tf-module-consumer).

Its `schema` number says which shape it has. **Raise it when a tool that reads the file would break:** a key is gone or renamed, or a value
has another type or meaning. A new key, a new module or new content keeps the number. The number is `SCHEMA` in `tests/catalog.py`.
When you raise it, write it into `CHANGELOG.md`, and add the new shape to the skill, which refuses a number that it does not know.

## Test levels

| Level | What it covers | State today |
| :---: | --- | --- |
| 0 | `fmt`, `validate`, `tflint`, README tables, contract checks, [arguments of the provider](arguments.md) | Run by `make verify` |
| 1 | Static security scanning with `trivy config` | Run by `make verify`; secret scanning runs in CI |
| 2 | `terraform test` with `mock_provider`, no credentials | Every module directory, required by the gate: naming, tags, security defaults, parameters, validation |
| 3 | Plan analysis for unexpected `delete` actions | Not wired in |
| 4 | Sandbox test against a real AWS account, `tests/sandbox/` | Rehearsed with mock answers by `make verify`. The real run is by hand, never by the gate: [file 07](module-standard/07-verification-and-rollout.md#run-the-sandbox-test) |
| 5 | Upgrade tests across a `moved` block | Not wired in |
| 6 | Terraform core and provider version matrix | Not wired in |

## Native test — `tests/unit.tftest.hcl`

Every module has one, and the gate fails without it. `mock_provider` needs no credentials and calls no cloud. What the tests must cover is in
[file 07](module-standard/07-verification-and-rollout.md#what-the-unit-test-must-cover). The shape:

```hcl
mock_provider "aws" {}

variables {
  application = "core"
  environment = "prod"
  name        = "test-resource"
  kms_key_arn = "arn:aws:kms:us-west-2:123456789012:key/1234abcd-12ab-4cd5-86ef-1234567890ab"
}

run "verify_security_defaults" {
  command = plan

  assert {
    condition     = aws_s3_bucket.this.bucket == "core-prod-test-resource"
    error_message = "Bucket name did not match the expected rendered name."
  }

  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default).kms_master_key_id == var.kms_key_arn
    error_message = "KMS encryption key was not assigned."
  }
}

run "verify_invalid_environment_fails" {
  command = plan

  variables {
    environment = "INVALID_UPPERCASE"
  }

  expect_failures = [var.environment]
}
```

Cover both shapes, the happy path and a rejected input: a suite that only asserts the happy
path still passes after someone deletes a `validation` block. Prove a suite bites by breaking
the module in a scratch copy and watching a run fail.

### Mock mechanics

- A run sees the module's own resources, its outputs and its child modules' **outputs** — not
  resources inside a child module. An internal submodule is tested in its own directory with
  the normalized inputs its parent would pass.
- The mock returns random strings for computed values, which are unknown at `plan`. Use
  `command = apply` to read them; it builds state in memory only.
- The provider still validates arguments under the mock. Give computed ARNs and names that feed
  another resource a valid shape with `mock_resource "<type>" { defaults = { ... } }`, and data
  sources whose output is parsed with `mock_data` (`aws_iam_policy_document.json`,
  `aws_caller_identity.account_id`, `aws_region`).
- A module with `configuration_aliases` needs one `mock_provider` per alias.
- Give each `command = apply` run its own `state_key`, so its state cannot leak into a later
  `plan` run.
- Locally, share one provider download across modules with `TF_PLUGIN_CACHE_DIR` and
  `TF_PLUGIN_CACHE_MAY_BREAK_DEPENDENCY_LOCK_FILE=true`; without the second, an init with no
  lock file downloads the provider again.

[`modules/oneuptime/tests/unit.tftest.hcl`](../modules/oneuptime/tests/unit.tftest.hcl) is the
same shape against `mock_provider "oneuptime"`; each OneUptime submodule has its own suite
under `modules/oneuptime/<area>/tests/`.

## Terratest — `test/<module>_test.go`

For behaviour that the sandbox test of level 4 cannot show, such as an empty second plan. It costs real money and time, so add it on request, not
by default. It needs a small fixture, which this repository does not ship
yet, so the fixture comes with the test.

```go
package test

import (
    "testing"

    "github.com/gruntwork-io/terratest/modules/terraform"
    "github.com/stretchr/testify/assert"
)

func TestModuleLifecycle(t *testing.T) {
    t.Parallel()

    terraformOptions := terraform.WithDefaultRetryableErrors(t, &terraform.Options{
        TerraformDir: "./fixture",
        Vars: map[string]interface{}{
            "application": "testapp",
            "environment": "dev",
        },
    })

    defer terraform.Destroy(t, terraformOptions)

    terraform.InitAndApply(t, terraformOptions)

    outputID := terraform.Output(t, terraformOptions, "id")
    assert.NotEmpty(t, outputID)

    // A second plan must be empty, or the module is not idempotent.
    exitCode := terraform.PlanExitCode(t, terraformOptions)
    assert.Equal(t, 0, exitCode, "expected zero changes on the second plan")
}
```

[Documentation index](../README.md#documentation)
