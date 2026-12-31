# Terraform Modules Library

[Security](./SECURITY.md) · [Contributing](./CONTRIBUTING.md)

Production-grade, modular Terraform library for provisioning secure, compliant cloud infrastructure,
and the OneUptime monitoring that watches it.

## Documentation

| Task | Read |
| --- | --- |
| Tell an AI tool what you build, and get a project | [Skill `aws-tf-module-consumer`](https://github.com/grootan-devops/ai-skills/tree/main/aws-tf-module-consumer) |
| Change a project: a module or an environment | [Change a project](docs/change-a-project.md) |
| Start a project for dev, uat and prod | [Blueprints](blueprints/README.md), [Terragrunt architecture](docs/terragrunt.md) |
| Use one account or several, one Region or several, or more organizations | [One account or several](docs/terragrunt.md#one-account-or-several-one-region-or-several), [AWS modules](modules/aws/README.md#other-accounts-regions-and-organizations) |
| See which AWS modules exist, come later or are ignored | [AWS modules](modules/aws/README.md), [AWS module guide](docs/aws-module-guide.md) |
| Find a module and see how the repository is laid out | [Repository layout](docs/repository-layout.md) |
| Consume modules in a Terraform or Terragrunt stack | [Consuming modules](docs/consumption.md), [Terragrunt architecture](docs/terragrunt.md) |
| Design a module's public API | [AWS module standard](docs/module-standard/README.md), [Provider schema](docs/provider-schema.md) |
| Name resources and emit tags | [AWS naming and tagging](docs/module-standard/12-naming-and-tagging.md), [Other providers](docs/other-providers.md) |
| Choose security controls | [AWS module standard](docs/module-standard/README.md), [OneUptime catalog](docs/ONEUPTIME.md), [Other providers](docs/other-providers.md) |
| Write a module README | [Module README](docs/module-standard/11-module-readme.md) |
| Classify a change and release it | [Breaking changes and versioning](docs/module-standard/05-state-and-versioning.md), [MIGRATION.md](MIGRATION.md) |
| Test and verify a module | [Development and testing](docs/testing.md) |
| Monitor a stack with OneUptime | [OneUptime catalog](docs/ONEUPTIME.md), [OneUptime module](modules/oneuptime/README.md), [Other providers](docs/other-providers.md#oneuptime) |

## Requirements

Terraform `>= 1.17.0` for AWS modules and `>= 1.9.0` for OneUptime modules, declared in each
`versions.tf`. Each module's README lists its provider bounds under Requirements & Providers.

## Reading with an AI assistant

Start here, select the relevant task, and follow only the linked pages needed for it.
Resolve relative links from the containing document and keep every page on the same
branch, tag, commit or local checkout, including uncommitted edits. Do not concatenate `docs/`
or the module READMEs. Read the release a stack pins in its module `source` (`?ref=`), or the
latest release tag for a new stack; an example pin shows the syntax and does not select a release.
For upgrades, also read [MIGRATION.md](MIGRATION.md) and [CHANGELOG.md](CHANGELOG.md).
Tools read the inputs, outputs and connections of every AWS module from
[modules/aws/catalog.json](modules/aws/catalog.json) at that same ref.

## License

Copyright 2026 Grootan Technologies Pvt Ltd.

Licensed under the [GNU Affero General Public License v3.0](./LICENSE.md)
(`AGPL-3.0-only`). External contributions are not accepted; see
[CONTRIBUTING.md](./CONTRIBUTING.md) for bug and security reporting.
