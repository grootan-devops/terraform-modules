# Consuming modules

How an infrastructure repository composes versioned modules into environments: a native
Terraform call, the rules around every call, and the Terragrunt layout in
[Terragrunt architecture](terragrunt.md).

## Native Terraform

Reference modules using semantic version tags in Git (recommended for remote repos) or relative paths (for monorepos):

```hcl
# Remote Git reference (Semantic Tagging)
module "s3" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "core"
  environment = "prod"
  name        = "assets"
  kms_key_arn = module.kms.arn
}

```

## Module sources and versions

- Pin a new remote call to an exact Registry version or a Git release tag (or commit); never a
  moving branch. Verify the source and revision exist before using them.
- Read the module's README, inputs, outputs, provider and Terraform requirements, and the
  migration notes at that same revision; read the implementation where the documentation is
  incomplete, and check that the capabilities and outputs you need exist.
- Use a local module path only when the consuming project owns that module. Never copy a
  module's implementation into the consumer.
- On an upgrade, read the migration notes across every version in between, and keep module
  addresses, inputs and state relationships unless the change requires a migration.

## Composition

- A new project starts from a blueprint in [`blueprints/`](../blueprints/README.md) and uses the [Terragrunt layout](terragrunt.md): one
  `stacks/` folder for each layer, `layers/` with the wiring, and one `env.hcl` for each environment. A project already on native
  Terraform keeps its layout unless a migration is asked for.
- Each layer of each environment has its own state. Never split or join an existing state silently: raise the trade-off first.
- A stack holds module calls, variables, outputs, locals and supporting data sources. Connect modules through their documented
  outputs ("Connects to" in each README, or `modules/aws/catalog.json`). Values that differ between environments live in `env.hcl`.
- More zones, copies, standbys and bigger sizes only when somebody asks for them: [fixed prices](change-a-project.md#fixed-prices).
- Take the values for an environment from "Values by environment" in the README of the module. Security is not among them: it is the
  same everywhere.
- New work adds module calls, not `resource` blocks. Existing direct resources stay as they are, and a capability no module provides is reported as
  a module gap.

## State, providers and secrets

- For an existing environment, identify its backend and exact state key before editing, and
  keep them; no path rewrites or renamed state objects. A new environment gets a known backend
  with locking and recovery and a stable, distinct state key; on S3, use native lockfiles and
  bucket versioning where the Terraform version supports them. A stack never creates its own
  backend.
- Configure each provider once in the Terraform root, parameterising the region and other
  per-environment settings; add aliases only when a module requires them. Never copy example
  account IDs, regions, role names or provider override files into a new project.
- No literal credentials or secret values in tracked Terraform, Terragrunt, variable files,
  examples or logs: use the project's secret delivery, and mark secret variables and outputs
  `sensitive`. Plans and state still contain secret values.
- Keep `.terraform/`, state files and saved plans out of version control, and commit the
  `.terraform.lock.hcl` of every root so provider selections are reproducible.

## Validation

A project made with `blueprints/new.py`: `python3 tests/verify_blueprints.py --project <folder>` in a checkout of this repository applies every
layer of every environment with mock answers. It never calls AWS.

Format and check the changed Terraform and Terragrunt files. Where dependencies are available,
`terraform init -backend=false` and `terraform validate` the composition root, and validate
the Terragrunt HCL of the affected environments. Check module source resolution, required
inputs, provider compatibility, lock files and unchanged state keys. A plan is reviewed for
its create, update, replace and delete actions before anything is applied.

[Documentation index](../README.md#documentation)
