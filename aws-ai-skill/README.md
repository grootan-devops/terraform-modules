# AWS AI Skill

A Skill for AI tools such as Claude Code, Codex, Kiro and Cursor. A developer says "I'm building an API for a phone app, with a login and photo
uploads", and gets an AWS project made of the modules of this repository. [SKILL.md](./SKILL.md) has the rules for the AI.

## What it does

| Ask for | You get |
| --- | --- |
| "I'm building this" | Few questions, a table of modules with the reason, a picture, and the price of a month. After your yes the project for every environment, checked without AWS |
| "Add a queue", "add `uat`", "move to the newest release" | The change in your project, and what you must know before |
| "Does my app have all rights?" | The rights that your code needs, compared with the role |
| "What do I need before the first start?" | Commands that only read: domain, image, zones, limits of the account |
| "Explain this plan" | What is deleted, what stops and what becomes less safe, in plain words |
| "Why does this fail?" | The cause, from our READMEs and from the logs of your account |

## What it never does

It never changes AWS and never runs `apply`. It never recommends anything that is not one of our modules. A bug or a missing module goes to DevOps, with a report that
is ready to send.

## Together with the Agent Toolkit for AWS

The [toolkit](https://aws.amazon.com/products/developer-tools/agent-toolkit-for-aws/) of AWS is free and knows AWS as it is today: services, limits, Regions, prices, errors. This Skill knows our modules. The
toolkit finds out, and the Skill takes our module for it and writes. The Skill also works without the toolkit, and recommends it once. It needs it only for prices in money and to look for an error in your account. How they share the work:
[references/aws-toolkit.md](./references/aws-toolkit.md).

## Install

Claude Code: `ln -s "$PWD/aws-ai-skill" ~/.claude/skills/aws-ai-skill` in a checkout of this repository, or copy the folder there. Other tools: tell them to read `aws-ai-skill/SKILL.md`.

It needs `git`, `terraform`, `terragrunt`, `tflint`, `trivy`, `python3` and [`uv`](https://docs.astral.sh/uv/).

**It updates itself** at each use, only from this repository: a copied folder goes to the newest release, a checkout of `main` to the newest `main`. A checkout with your own changes, or on another
branch, is never touched. When you changed a copied folder, your files are kept in `~/.cache/aws-ai-skill/previous`.

## Parts

| File | For |
| --- | --- |
| [`references/new-project.md`](./references/new-project.md) | From the idea to the project |
| [`references/change-project.md`](./references/change-project.md) | Modules, environments, releases, the check, rights |
| [`references/run-project.md`](./references/run-project.md) | First start, plans, errors |
| `scripts/start.py` | Update, library, tools |
| `scripts/catalog.py` | AWS service to module, search, where to copy a module from, values, pictures, errors, what a release changes |
| `scripts/rights.py`, `scripts/plan.py`, `scripts/first_start.py` | Compare rights, explain a plan, commands before the first start |

Check of the Skill: `python3 -m unittest discover -s aws-ai-skill/scripts/tests`.

## Later

This Skill will move to `grootan-devops/ai-skills`, into `terraform-module-consumer`. Then `REPOSITORY` in `scripts/start.py` stays the library, and the update of the Skill itself
needs the address of its new home. The Skills there ask before an update; this one does it by itself, as decided.
