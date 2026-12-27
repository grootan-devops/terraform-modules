---
name: aws-ai-skill
description: >-
  Turn "I am building this" into an AWS infrastructure project made only of the
  modules of terraform-modules, and look after it: recommend modules with their
  cost, write the Terragrunt project for dev, qa, uat, preprod and prod, add
  modules or environments, move to a new release, check the rights against the
  code of the app, prepare the first start, explain a Terraform plan, and find
  the cause of an error. Works with the Agent Toolkit for AWS. Not for writing
  modules, for resources outside of modules, or for applying infrastructure.
---

# AWS infrastructure from our modules

## 1. Always first

```bash
python3 <this folder>/scripts/start.py --project <project, or leave it out>
```

It brings this Skill up to date by itself, finds the library that fits the project, and names what is missing. Do this at **every** use.

| It says | Do |
| --- | --- |
| `SKILL.md has changed` (exit 3) | Read this file again, then go on |
| `library: <path>` | That is `<library>` below. Everything about modules is there, for the release of the project |
| `missing: <tool>` | Ask the user to install it. Go on with what works without it, and say what did not run |
| `aws toolkit: not found` | Look at your own tools. When it is really not there, recommend it once and **go on**. Only for a price in money or an error in the account it is needed: [references/aws-toolkit.md](./references/aws-toolkit.md#is-it-there) |

## 2. Which task is it

| The user | Read |
| --- | --- |
| Says what they build, and has no project yet | [references/new-project.md](./references/new-project.md) |
| Wants something added or changed, another environment, or a newer release of the modules | [references/change-project.md](./references/change-project.md) |
| Wants to start it for the first time, shows a plan, or has an error | [references/run-project.md](./references/run-project.md) |
| Asks what something costs, or which AWS service fits | [references/aws-toolkit.md](./references/aws-toolkit.md), then `catalog.py map` |
| Wants a picture of the project | `python3 scripts/catalog.py --library <library> picture --project <project>` |
| Wants a new module, or a module changed | Not this Skill: [report it to DevOps](#report-to-devops) |

## 3. Who does what

The toolkit of AWS finds out: services, limits, Regions, prices, errors in the account. This Skill then finds **our module** for it, and writes. Never
answer a question about AWS from memory, and never let the toolkit build something. Without the toolkit our catalog and READMEs, and the documentation of AWS, answer.

**The need of the developer decides, not a blueprint.** A blueprint is only a head start: take away what they do not need, add what is missing, and set the sizes for their load. When none is near, start
from `blank`.

## 4. Rules that never bend

- **Only our modules.** Recommend and write nothing else: no `resource` block, no module of the Terraform Registry or of somebody else, no CDK,
  CloudFormation, SAM or Amplify, no console, and no command that makes something. A service without a module is not an option: say what
  we have in place of it, or [ask DevOps for a module](#report-to-devops).
- **Cloud Control and `awscc` are for modules only.** A project has no `aws_cloudcontrolapi_resource` and no provider `awscc`. Is a setting missing? `modules/aws/README.md` of the library lists what only Cloud Control has, and if a module can get it.
- **No way around a module.** No copy, no fork, no override file, no `null_resource`, `terraform_data`, provisioner or script that fixes what a module does. Every
  input in the README of a module may be set, also one that replaces a default. That is what it is for.
- **A bug goes to DevOps.** Stop that part at once, and go on with the rest.
- **One release.** All modules of a project have the same exact `?ref=`. Never `main`, never a branch.
- **You never run** `apply`, `destroy`, `import`, `taint` or a `state` command, and nothing that changes AWS. You make a plan only when the user asks
  for it and names the environment.
- **Security is no choice of an environment:** encryption, TLS, private networks, login, rights, firewall and logs are the same everywhere. Point-in-time recovery also stays on everywhere: dev only keeps fewer days.
- **No secret** in a file, a command, an answer or a report. Do not commit or push unless the user asks.

`tests/verify_blueprints.py` of the library refuses what breaks the first two and the fourth.

## 5. Look things up

```bash
python3 scripts/catalog.py --library <library> map "Amazon ECS" "Amazon SQS"        # AWS service to our module
python3 scripts/catalog.py --library <library> find queue worker                    # words of the need to modules, and how a blueprint solves it
python3 scripts/catalog.py --library <library> show integration/sqs
python3 scripts/catalog.py --library <library> plan network/vpc compute/ecs database/rds/aurora
python3 scripts/catalog.py --library <library> values qa database/rds/aurora
python3 scripts/catalog.py --library <library> code database/rds/aurora             # where to copy it from
python3 scripts/catalog.py --library <library> code database/rds/aurora --input proxy endpoints  # the text of these inputs
```

**For each module use both, the blueprint and the example.** `code` names them:

| Take from | What | Why |
| --- | --- | --- |
| The **blueprint** | The call, how it is connected, its key policy, variables, and the values of each environment | It works together with the other modules, and is checked for dev to prod |
| The **example** of the module, `examples/main.tf` | A feature that the need asks for and no blueprint has | It shows every input of one module, checked too |
| The **README** of the module | What an input means, limits, "Key policy", "Connects to", and what neither of them has | It decides when they differ |

Read the example before you say that a module cannot do something. **Never copy an example as a whole:** it turns on everything, for one invented prod.
Leave out its features that nobody asked for, its `provider` blocks, and every fixed name, account, Region and ARN.

Exit code 2 means that this release has no catalog: read the READMEs, and offer the user the newest release.

How a project is built (layers, states, pinning, secrets) is in `docs/terragrunt.md` and `docs/consumption.md` of the library. Keep the
layout, the names and the states of a project that exists, unless the user asks for another one.

## Report to DevOps

For a bug, a missing input or output, or a service without a module. **Is a setting of AWS missing?** Search its name in the README of the module first: it says what was left
out on purpose, why, and what to take in its place. Then there is nothing to report, unless the need is a new one. Write it ready to send:

```markdown
**Module:** <path>, release <version>
**What I wanted:** <one sentence>
**What happens:** <the exact error, or what is missing>
**How to see it again:** <the inputs of the module call, with placeholders>
**Until then:** <what in the project waits for it>
```

Take out account IDs, names of customers, domains, addresses and everything secret. Show it to the user. **They send it by mail** to `platform-engineering@grootan.com` with the subject
`[BUG][terraform-modules] <module>: <problem>`, as [CONTRIBUTING.md](https://github.com/grootan-devops/terraform-modules/blob/main/CONTRIBUTING.md) says. The repository is public and takes no
issues. Until there is a new release, that part of the project waits: tell the user so.

## Finish

Say what changed, with the modules and their release, what the check proved and what it cannot see (it uses invented answers: if AWS accepts it all shows only the first start), what costs money, what a person must do now
in order, and what is still open. If something failed or did not run, say it first.
