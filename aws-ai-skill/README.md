# AWS AI Skill

This Skill creates or updates infrastructure configuration by composing
existing, versioned Terraform modules. [SKILL.md](./SKILL.md) is the execution
policy.

## Requests

| Ask for | Result | Asks for, when missing |
| --- | --- | --- |
| "I am building this", such as an API with a login | A recommendation: which modules, why, and what costs money while idle. After a yes, a Terragrunt project with one small file of values for each environment, proved with mock answers | who uses it, what it keeps, how much, which environments, Region and accounts, domain; which accounts are watched already |
| Extend an existing project | The smallest consumer-side change, keeping state addresses and project conventions. | the infrastructure to add and its environment |

A request works on the project in the current directory when it is one (`root.hcl`,
`terragrunt.hcl` or `*.tf` files that call modules), and otherwise asks for its path. Module
sources default to the release the project pins, or the latest release, at an exact version.
Plans run only on a separate request naming the project and environment.

The composition rules live in the module library. The Skill reads them at the
selected ref by following its README documentation index row for consuming modules.

A new project comes from a pattern of the module library (`patterns/`), made with its own tool: `stacks/` with what is
built, `layers/` with the wiring, and `envs/<environment>/env.hcl` with the values that differ. Security is the same in every
environment and is no value there. Existing projects keep their layout and format unless a migration is requested. Services
that watch a whole account, such as GuardDuty, get a project of their own: the Skill asks whether an account is left out.

[`scripts/catalog.py`](./scripts/catalog.py) asks the catalog of the library: which modules fit, how they connect, what is missing,
and which values fit an environment. Local check of the Skill:
`python3 -m unittest discover -s aws-ai-skill/scripts/tests`.

The Skill requires module calls for managed resources, protects existing state
keys, keeps secrets out of tracked configuration, and validates local changes.
Only project-specific consumer inputs (module inputs, environment locals, backends,
and provider wiring) belong in the consumer repository: never override or fork
module logic, never work around a module or library bug in the consumer stack (even
after running `plan` or a pipeline), and never substitute external modules or
workarounds to keep things going. Plans run only on request for a named
environment. It never applies infrastructure. If a required module capability is
missing or a module/library fails due to a bug or rendering defect, the Skill stops
that part and directs the developer to report it to DevOps so the fix goes into the
module library.

## How to use it

Tell your AI tool to read `aws-ai-skill/SKILL.md` of this repository, and say what you build: "I'm building an API for a phone app, with a
login and photo uploads". For Claude Code link the folder once: `ln -s "$PWD/aws-ai-skill" ~/.claude/skills/aws-ai-skill`.

## Later

This Skill will move to `grootan-devops/ai-skills`, into `terraform-module-consumer`. Then it needs the update check that every Skill there
has (`scripts/update_check.py` and its section in `SKILL.md`), and a release of this repository that has `patterns/new.py`.
