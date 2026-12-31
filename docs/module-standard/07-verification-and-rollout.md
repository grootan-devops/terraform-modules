# 7. Verification gate

Modules are written and validated against the latest stable Terraform release. Older releases are
not tested.

## What the gate runs

`make verify` runs all of this. `make verify MODULE=modules/aws/security/kms` runs it for one module, and `make verify CHANGED=origin/main` for what differs from
`main` and for every module and blueprint that uses it. A pull request does the last. After a change in `tests/` that is everything. Run all of it before a release and
after a new version of the provider.

| Step | Fails when |
| --- | --- |
| Contract checks | A rule in `tests/verify_modules.py` is broken |
| Fields | A module call in the example, the README or a test sets a field that the input does not have. Terraform drops such a field without a message: `logs = { retention = 7 }` plans, and the logs keep their default |
| `terraform fmt -check` | A file is not formatted |
| `tflint` with the AWS ruleset | The module or an example has a finding |
| `trivy config` | The module or an example has a finding of any severity |
| `terraform-docs` | The README tables miss an input or output, list one that does not exist, or are wrong about what is required |
| `terraform validate` | The module or an example is not valid |
| `terraform test` | A unit test fails |
| Contract | "Connects to" or "Values by environment" names an input, output or module that does not exist, or the catalog is old |
| Values | The module refuses the values of one level: the gate plans the module once for each level |
| Example | `examples/main.tf` cannot be applied with the mock answers in `tests/mocks/aws.tfmock.hcl` |
| New project | The example does not work when its IDs and ARNs are made in the same apply: a `count` or `for_each` asks for a value that nobody knows yet. Ask if an object is null, such as `role = { arn }`, and not if its ARN is. `try()` and `can()` do not help |
| Arguments | An argument of the provider is neither used nor explained, or the example does not show an input. The rules are in [arguments.md](../arguments.md) |
| Rehearsal | The sandbox test does not run through with mock answers: another module has a new input or rule, or a variable of the test has no block |

- It needs `terraform`, `tflint`, `trivy` and `terraform-docs`, and fails if one is missing.
- Terraform runs in a scratch copy with mock providers. The gate never calls AWS.
- **A run that only expects a refused input is cheap.** The gate takes it out of the scratch copy of the module and runs it with nothing but the variables, because
  Terraform refuses the input before it looks at a resource. So write such a run with `command = plan`, its `variables` and `expect_failures = [var.<name>]`, and nothing
  else. All other runs plan the whole module: put several asserts about the same inputs into one run.
- All gates on one computer share the places for `terraform test`, also those of other terminals, and wait for each other. A test without an end after 20 minutes is stopped.
- The providers and the list of their arguments stay in `~/.cache/terraform-modules-gate` for the next time. Check several modules in one command, not one after the
  other: `make verify MODULE="modules/aws/a modules/aws/b"`.
- The real sandbox test is not part of the gate, because it creates real resources. The rehearsal runs a copy of it in the scratch folder, with a mock in place
  of each provider and without the asserts. It shows mistakes before somebody pays for a run. It does not show what AWS refuses.

## The check of the blueprints

`make blueprints` runs it, and `make verify` without `MODULE` too. It makes a project from each blueprint, as a developer does, and never calls AWS:

| Step | Fails when |
| --- | --- |
| Shape | Environments have different settings, a setting makes security a choice, an output that a layer wants does not exist, or nobody uses a setting or an invented output |
| Fields | As for a module: a stack sets a field that the input does not have |
| Only our modules | There is a `resource` block, a provisioner, or a module that is not ours, or modules of several releases. `central-firewall` alone may have resources, because there is no module for the firewall |
| `fmt`, `tflint`, `trivy` | As for a module |
| Apply with mock answers | A layer of an environment does not take the outputs of the layers before, or a module refuses a value. Settings of `second_step` are tried off and on |
| Names | Two environments in one account make a resource with the same name |
| Keys | A role sends or reads encrypted data without a right to the key, or a key does not allow an encrypted log group |

It does not find any other missing right, and not what only AWS knows. For that a person [tries it in a sandbox account](../../tests/blueprints/SANDBOX.md).

**Every module has a place in at least one blueprint.** A blueprint shows how modules work together, with the inputs that this needs. All inputs are in the example of the module, so a blueprint does not repeat them.
A blueprint holds only Terraform, its wiring, its values and a README: no programs and no tests.

After a change in a module, check the blueprints that use it too: "Used by" in its README names them.

## Plans against a real account

Mock answers accept much that AWS does not. A plan with a real login finds more, such as a `count` that depends on an ARN that does not exist yet. It is **never part of the gate**.

- Only when the owner allows it and names the profile. **Only `terraform plan`:** no `apply`, `destroy`, `import`, state command or call of the AWS CLI. In a scratch copy, without a backend and with `-lock=false`.
- The real account ID stays in the scratch copy, never in the repository.
- **Plan a blueprint as a whole:** all layers of an environment in one plan, connected by their real outputs. Layer by layer with invented answers hides mistakes between two layers.
- A module that names something that must exist, such as a secret, gets a stand-in for exactly that.
- After a change repeat it for each changed module **and** for each blueprint that uses it.
- Say what a plan does not show: if AWS accepts each setting, if the rights are enough, and if an alarm gets data. Only the sandbox test shows that.

## Scanner rules

- `trivy` is the only security scanner. `tflint` checks code quality and invalid AWS values.
- `.tflint.hcl` in the repository root holds the `tflint` rules for every module. A module has no
  configuration of its own.
- Every rule is on, except those switched off in `.tflint.hcl` with the reason next to them. Today that is
  only `terraform_standard_module_structure`, which wants a `main.tf` (file 08 section 8.8).
- Fix a finding first. If it is wrong or does not apply, skip that one rule on that one resource, and
  give the reason in the README under Security & Compliance Guardrails:

  ```hcl
  #trivy:ignore:AWS-0086
  resource "aws_s3_bucket_public_access_block" "website" {
  ```

- Never skip a rule for a whole module, and never lower the severity to make a finding go away.

## Test files

Every module has these two:

| File | Question it answers | Touches AWS |
| --- | --- | --- |
| `tests/unit.tftest.hcl` | Is the module's logic right? | No, mock providers |
| `tests/sandbox/integration.tftest.hcl` | Does AWS accept what the module creates? | Yes, real resources that cost money |

Three more are only for the gate, when it needs help: `tests/levels.auto.hcl` has inputs that the values of a level need, such as a key,
`tests/example.auto.hcl` has answers of AWS that only this example needs, and `tests/sandbox.auto.hcl` those that only the rehearsal of the sandbox test needs:
in a `run` block for the run with this name, and outside for all runs.

They stay in separate folders. A plain `terraform test` reads only `tests/`, so it can never start the
sandbox test by accident. The examples need no test file: the gate validates them.

## What the unit test must cover

| Case | What to check |
| --- | --- |
| Defaults | Only the required inputs: every secure default, name and tag, and that optional resources do not exist |
| Every optional feature | On: each of its fields reaches the resource. Off: it creates nothing |
| On, then off | Two `apply` runs with the same `state_key`: the extra resources go, and the main one stays |
| Null inputs | Every optional input and object field set to `null` behaves as if it was not set |
| Limits | The lowest and highest accepted values |
| Wrong inputs | One `expect_failures` run for each `validation` and `precondition` |
| Policies | The rendered JSON: principals, actions and conditions |
| Plan | Default: the free plan is sent to AWS. Each input that needs a higher plan fails on a lower one and works on the higher one. Up and back down with the same `state_key` |
| Another account | Default: no other account has access. Input set: the policy names exactly the given principals and conditions |
| Another Region | Default: no copy exists. Input set: each copy has the given `region`, and its own name, key and policy where it needs them |
| Outputs | Each output, in an `apply` run |
| Partition | A run with `aws-cn`, when the module builds an ARN |

The rows about plans, another account and another Region apply only to a module that has such an input.

**One rule, one run.** Test a `validation` once, not again for each type or size of the module, unless its condition asks for that type. Do not test what Terraform or the
provider does by itself.

Then prove that the tests work: in a scratch copy, disable a validation or remove an argument, and check
that a test fails. If none does, a test is missing.

[`security/kms`](../../modules/aws/security/kms/tests/) is a full example.

## What the sandbox test must cover

Only what a mock cannot show. Do not repeat the unit tests here.

- The main resource with the defaults, and that AWS accepts it.
- Every policy the module writes: AWS checks its principals and actions only on a real call.
- Each feature that depends on another service, account setting or Region, such as a grant or a replica.
- Each new input whose value AWS can refuse, in the change that adds it. One that a sandbox cannot try, such as special hardware or
  bought capacity, is named with the reason in the section "Sandbox test" of the README.
- At least one `assert` per run on a value that AWS returns, such as the ID or ARN.

Rules for the file:

- The README has a "Sandbox test" section: which Regions the test cannot use, and what stays behind after
  the run.
- No account ID, profile, Region or credential in the file. The shell supplies them.
- A value from the shell is a variable `sandbox_<name>` with its own block: `variable "sandbox_zone" { type = string }`. Without the block Terraform reads the value
  as an expression and stops. The gate has a mock value for each name in `SANDBOX_VALUES` in `tests/verify_modules.py`.
- Variables at the top of the file go to every run, also to the `setup_` runs of other modules. Set `alarms = {}` or the like there when they must not have them.
- Terraform destroys the state that a run used last first. Give what depends on another state a later run.
- Use the smallest size, the shortest deletion window, and no deletion protection, so that Terraform can
  remove everything.
- Use an `application` value that ends in `-sbx`, so leftovers are easy to find by tag.
- Create what the module needs, such as an IAM role or a VPC, in a `setup_` run. Do not rely on resources
  that already exist in the account.

## Run the sandbox test

A person runs it by hand, in a sandbox account only. Agents and CI never run it. Run it before the first
release of a module, and after a change to a policy or to anything else in the list above.

```bash
cd modules/aws/security/kms
export AWS_PROFILE=<sandbox-profile>
export AWS_REGION=us-east-1
aws sts get-caller-identity   # stop if this is not the sandbox account
terraform init -test-directory=tests/sandbox
terraform test -verbose -test-directory=tests/sandbox
```

The checks cannot see a change in place. Read the plan of each run with `no_change` in its name: it must say "No changes".

Terraform removes the resources at the end, also when a check fails. If the run is interrupted, delete what
it lists, and search for the `-sbx` tag. Write in the pull request that you ran it, and the result.

## Examples

Each module has **one example, `examples/main.tf`**. It is complete: [every input](../arguments.md#examples), together with the modules that it needs, in the
external caller `source` syntax so that it can be copied as it is. The gate applies it with mock answers.

**The README links to it and never repeats it**, and the gate refuses a copy: two copies differ sooner or later, and a reader does not
know which one is right. Short snippets that explain one feature are fine. There is no minimal example: the table of inputs marks what is
required. Files that the example needs, such as a schema, may stand next to it.

## What makes the tests complete

The table above, and: a run for each `validation` and `precondition`, each output, each value of the four levels, the example, and one run
that turns every optional part off again. A test says in its name what must be true.
