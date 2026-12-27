# 10. Checklist for a new or changed module

Each item names the file that owns the rule. The checklist states no rule of its own.

## Design

- [ ] No other module already creates this resource: file 01
- [ ] **Nothing retired or deprecated, checked against the AWS lists and the provider schema: file 09 section 8a**
- [ ] Every row of the baseline table that the service supports; one README line for each it does not: file 03
- [ ] Required inputs, `environment` as a label: file 02
- [ ] Integration inputs validated and turned into policies by the module: file 08 section 8.2

## Code

- [ ] File layout: file 08 section 8.8
- [ ] Variables, outputs, checks and meta-arguments: file 13
- [ ] No comments in the code: file 13 section 13.0
- [ ] `id` and `arn`, plus only the outputs another module uses: file 04
- [ ] Every provider argument is used, or left out with a reason, and the example shows every input: [arguments.md](../arguments.md)
- [ ] A setting that the provider lacks: Cloud Control only by the rules in file 06
- [ ] An input that is not set gives the default of AWS, not 0 or `false`: file 13
- [ ] Every invalid input fails at plan, each with an `expect_failures` test: file 08 section 8.9
- [ ] `for_each`, and no `moved` or `removed`: file 05
- [ ] Names, length limits and tags: file 12
- [ ] Region, providers, and the latest Terraform and provider versions: file 06
- [ ] Secrets, encryption in transit and public access: file 08 section 8.3
- [ ] Cost and later changes: file 08 sections 8.10 and 8.11
- [ ] The free plan is the default and is sent to AWS, and inputs that need a paid plan fail without it: file 08 section 8.10
- [ ] Inputs for use from another account and copies to another Region, where AWS supports them: file 08 section 8.12

## The eleven points

- [ ] Each point is checked in the code, and the table "Baseline features" in the README has a line for it: file 03 section 3.0
- [ ] The caller can set a boundary and attach more policies on every role of the module: file 03 section 3.4
- [ ] Log groups that AWS would create are handled: file 03 section 3.7

## Contract

- [ ] "At a glance", "Connects to" and "Values by environment" are right, and `python3 tests/catalog.py --write` ran: file 11
- [ ] Values differ only in size, copies, retention and protection against deletion: file 02
- [ ] The README of the group says what the module does, and shows how the modules of the group fit together: file 11
- [ ] Nothing is said twice: file 11, Say it once

## Finish

- [ ] The unit test covers every case in the table: file 07
- [ ] Taking each optional setting away turns it off in AWS, or the README says that it does not: file 08
- [ ] Lists that the provider wants with at least one entry get `null` when they are empty: file 13
- [ ] Cost sentences are compared with the price page, and each price by the hour or month is named: file 11
- [ ] Metric names, dimensions, statistics and event fields have a proof with a link, or the alarm does not depend on them: file 03
- [ ] Point-in-time recovery is on in every environment, and the README says how to restore: file 03
- [ ] The sandbox test exists and uses each new input, or the README says why not: file 07
- [ ] A person ran the sandbox test before the first release: file 07
- [ ] The blueprints that use the module pass too, and with the owner's yes the real plans: file 07
- [ ] The change is written down in every place: file 11
- [ ] `make verify MODULE=<path>` passes, and every skipped scanner rule has a reason: file 07
- [ ] Inputs for another account or Region are tested, on and off: file 07
- [ ] README: file 11
- [ ] The README has "Accounts and Regions", with all four rows: file 11
- [ ] "Plans", if the service has more than one: file 11
- [ ] "One for many, or one each?", if one can serve many and has a fixed price, also in "What to create only once" of the [module guide](../aws-module-guide.md#what-to-create-only-once): file 08 section 8.10
- [ ] Settings that the provider cannot control are listed, with the version and date of the check: file 11
- [ ] The list was checked again after a provider upgrade: file 06
- [ ] Only references: the module creates no KMS key, secret or backup plan, and takes their ARN or ID: file 03 section 3.1
- [ ] At the end, ask the owner of the repository about the defaults of deletion protection and public access: file 03 section 3.8
- [ ] The root `CHANGELOG.md`, and none in the module: file 05
