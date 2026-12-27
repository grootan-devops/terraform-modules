---
name: aws-module-standard
description: The rules of this repository for AWS Terraform modules, from docs/module-standard. Use before you create, rework, change, merge, split, remove, review, test or document anything in modules/aws, including inputs, KMS encryption, alarms, tests, examples and READMEs, and when asked whether a module follows the standard. Not for Azure, Google Cloud or other providers.
---

# AWS module standard

The rules live in `docs/module-standard/`. This skill says what to read, in which order to work and how to prove the
result. It does not repeat the rules. If this skill, another skill or an old module differs from the standard, the
standard wins.

## Hard stops

- **Nothing in live AWS.** No `apply`, `plan` or test against an account, and no AWS CLI calls. Only mock providers.
  Write the sandbox test and validate it. Only a person runs it. One exception: a `plan`, and nothing else, when the user
  allows it and names the profile. Then follow file 07, "Plans against a real account".
- **No `terraform init`, `validate`, `plan` or `test` in the working tree.** Copy the module and every module it calls
  through `../` to a scratch directory. `terraform fmt` is fine in the working tree.
- **Do not commit, push or open a pull request** unless the user asks.
- **Do not change other modules** without asking. For a caller that your change breaks, say so.
- **Do not read or copy `samples/aws/`.**
- **No real account IDs, organization IDs, emails or URLs** in the repository. Use placeholders such as `111122223333`.
- **No `awscc` provider, and nothing deprecated or legacy.** For a gap of the provider: file 06.
- **Do not guess an AWS fact.** Read the provider docs and the AWS docs, or say that it is not confirmed.

## Read first

Always read `docs/module-standard/README.md` (who owns which rule) and `10-checklist.md`. Then read the files for the task:

| Task | Files |
| --- | --- |
| New module, or a full rework | All, 01 to 13 |
| Merge, split or remove a module | 01, 05, 09 |
| Inputs and validation | 02, 13, 08 section 8.9 |
| Encryption and KMS | 03 section 3.3, and `modules/aws/security/kms/README.md` |
| IAM, alarms, backup, logs, deletion protection | 03 |
| Outputs | 04 |
| Another account or Region | 08 section 8.12, 11 |
| Paid plans and cost | 08 section 8.10, 11 |
| Names and tags | 12 |
| Tests, scanner findings, examples | 07 |
| README | 11 |
| Review | 10, then the owner of each item |

## Work order

1. **Scope.** Check that no other module creates the resource, and that nothing is retired: file 09 section 8a. Prefer
   few, simple modules. If the service is retired, stop and report it.
2. **Facts.** List every argument of every resource from the provider docs, and the limits, principals and condition
   keys from the AWS docs. Each argument becomes an input or a fixed value, or the README says why not: `docs/arguments.md`.
   `python3 -B tests/arguments.py modules/aws/<family>/<module>` lists what is open. It needs the provider, but no AWS login.
3. **Code.** Follow file 08 section 8.8 for the files and file 13 for the code.
4. **Unit tests.** Cover every case in file 07. Then disable a validation or remove an argument in a scratch copy, and
   check that a test fails.
5. **Sandbox test.** Write it, with each new input that AWS can refuse, and run only `terraform validate -test-directory=tests/sandbox` in the scratch copy.
6. **Example.** `examples/main.tf` is the only one: every input, and the modules it needs, such as the key, role
   and topic. List what cannot be combined in the README. The gate applies it with mock answers.
7. **README.** Follow file 11, first the contract: At a glance, Connects to, Values by environment. Then run
   `python3 tests/catalog.py --write`. Use short sentences and plain words. The README links to the example and never repeats it.
8. **Shared files.** Update the root `CHANGELOG.md` (a module has none), the README of the group, `docs/repository-layout.md` and `TODO.md` where
   the change affects them. Search the repository for the old name after you rename or remove something.
   File 11, "Where a change is written down", has the full list.
9. **Gate.** Run it for the module you changed, not for all modules:

   ```bash
   make verify MODULE=modules/aws/<family>/<module>
   ```

   For a quick check without Terraform:

   ```bash
   python3 -B tests/verify_modules.py --static-only --module modules/aws/<family>/<module>
   ```

10. **Checklist.** Go through `10-checklist.md` item by item before you say that the module is done.

## Review only

Change nothing. Go through `10-checklist.md`, open the owner of each item and compare it with the code. Report each
problem with file and line, the rule (`standard <file> section <n>`) and the fix, worst first.

## Subagents

A subagent does not know this skill. Tell it to read `.claude/skills/aws-module-standard/SKILL.md` first, and give it one
module. Run at most four gates at the same time.

## Report

Say what changed, the result of the gate and the tests, what was not checked, and that the sandbox test has not run. If
something failed, show the output.

- Say that something is done only after its check has ended. A run that has not finished has no result.
- "End to end" means the whole way: every line for a review, and every layer of a blueprint in one plan. Name with numbers what was left out.
- "Not proven in AWS" belongs in the report as long as no sandbox test has run.
- Use short sentences and plain words, and put questions to the user at the end, each with a proposal.
