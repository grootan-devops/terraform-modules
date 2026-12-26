# From "I am building this" to a project

The developer says what they build. You find out the little that you must know, recommend, and after a yes
write a project that works for every environment. **You never apply anything, and you never call AWS.**

## 1. Get the library

The library is the repository that has this folder. When the Skill was copied to another place, locate it as
[SKILL.md](../SKILL.md) says: for a remote one, clone the release into a
temporary folder: `git clone --depth 1 --branch <release> <repository> <folder>`. You need `patterns/new.py`
and `modules/aws/catalog.json`. If the release does not have them, say so, name the newest release that has
them, and otherwise compose the project by hand with the guide for consuming modules.

Read `patterns/README.md` and `docs/aws-module-guide.md` of the library. Do not read all modules.

## 2. Find out what is missing

Look first: the repository of the app often shows the language, a `Dockerfile`, the database and the port.
Then ask **only what you cannot see, all at once, at most six questions, each with a proposal**:

| Question | Why it matters | Proposal when they do not know |
| --- | --- | --- |
| What does it do, and who uses it: the internet, the company, or other programs? | Public or private, login, firewall | Private |
| What does it keep: records, files, tables for reports? Personal data? | Which database, backups, rights | One database, private buckets |
| How much and how often: always busy, office hours, a few times a day? | Servers or pay by use | Pay by use |
| Which environments? | Folders and values | dev, uat, prod |
| Which AWS account and Region? All environments in one, or some apart? | Where it lives. Every mix works, and names never collide | One account and one Region for all |
| Which domain? | Certificate and names | None yet: a placeholder |

Only when it applies, as part of the same questions:

| They have | Ask |
| --- | --- |
| Users who log in | May anybody sign up, or are they invited? Must everybody use an authenticator app, such as staff who see data of others? Without an answer it stays optional |
| Mail to people | Which domain and sender, and who reads the answers and bounces? |
| Files or personal data | How long must it stay, and when must it go? |
| Files that people send | On which path, and how big? The firewall of `web-app` lets bodies above 8 KB in only on `upload_paths` |
| Another company or account that needs something | Its account ID, better the ARN of its role, and which environments it really needs |
| Containers | For which processor is the image built? `arm64` costs less. Look at the `Dockerfile` and the pipeline first |
| Alarms | Which mailbox? |

Allowed environments: sandbox, dev, test, qa, uat, staging, preprod, prod. `qa` takes the values of `uat`,
`test` those of `dev`. The same environment may be in two Regions.

**One account or several?** One is simpler. Several are safer: a mistake, a limit or a leaked key of dev never reaches
prod, and dev can be left out of the services below. Say it in one sentence, and take what they choose. A hosted zone
belongs to one account: with two accounts there are two zones, such as `nonprod.example.com` and `example.com`.

**Ask this one separately, and always:** services such as CloudTrail, Config, GuardDuty, Inspector and Security
Hub watch a **whole account and know no dev or prod**.

- "Are they set up already for these accounts?" If yes, leave them out.
- "Should an environment be left out, such as dev?" That works only when it has its own account. If dev shares
  an account with others, say so: only parts can be left out then, such as resource types in Config.
- They belong to a project of their own, the pattern `account`, never into the project of the app.

## 3. Recommend, and wait for a yes

Take the nearest pattern of `patterns/README.md`, and add modules for what is missing. One app of one team is one
project, also when it needs parts of two patterns: extend the nearest one with the stacks of the other. Two systems
that live apart are two projects.

```bash
python3 scripts/catalog.py --library <library> find <words>
python3 scripts/catalog.py --library <library> plan <modules of the pattern> <more modules>
```

`plan` shows how they fit together, which rights they offer, what costs money while nobody uses it, and which
required inputs nobody fills yet. Add what is missing. Then show **one table and stop**:

| What you need | Module | Why this one | Costs while idle |
| --- | --- | --- | --- |

Below it, in short sentences:

- What it does not have, and the next best choice with its price, if there is a real one.
- What differs between the environments, and that security is the same in all of them.
- What they must have or do by hand: accounts, domain, image, secrets.

**Work in the background?** "Which one" in `modules/aws/compute/README.md` decides between Lambda, Batch and ECS with a queue. The first
question is how long one job takes, the second one is if it may be stopped in between.

Few modules are better than many. A module that nobody asked for needs a reason in the table. Never give prices
in money unless you looked them up for the Region today.

## 4. Write the project

```bash
python3 <library>/patterns/new.py <pattern> <folder> \
  --application <name> --region <region> --envs dev,qa,prod --accounts <account ID> --version <release>
```

| They want | Write |
| --- | --- |
| An environment in another Region | `--envs dev,qa,prod@eu-central-1` |
| One environment in two Regions | `--envs dev,prod@eu-west-1,prod@us-east-1`. The second one gets its own domain name and address range |
| An account for each | `--accounts dev=<ID>,qa=<ID>,prod=<ID>` |

- **Each project needs its own `--application`.** Names and states start with it: two projects with the same
  one overwrite each other. Look for one that exists in the same accounts.
- The tool lists the values that must be set. Set those that you know. Leave a placeholder for the rest and name
  it in your report. Never invent an account ID, a domain or an ARN.
- Take the folder of the user. If it is not empty, the tool stops: ask.

Add a module that the pattern does not have like this:

1. Decide its layer: `layer` in the catalog. Data never goes into the layer of the app. If two modules would need
   each other's layer, put both into the earlier one.
2. Add the module call in `stacks/<layer>/main.tf`, from its `examples/main.tf`, with the same `?ref=`.
3. Connect it as "Connects to" of its README says. Something from another layer is an output there, a line in
   `layers/<layer>.hcl` with a mock value, and a variable here.
4. An output that ends with `_policy_json` goes to `inline_policies` of the role that needs the right.
5. Read "Key policy" in its README. The KMS key of the layer must allow the AWS service.
   A README is long: read from the top to "Values by environment", then only the sections that you need.
6. Values that differ go into **every** `env.hcl`, with the same names in the same order:
   `python3 scripts/catalog.py --library <library> values <environment> <module>`. Values that belong to the code
   go into `project.hcl`.

**Some things need two applies:** a domain that must be verified first, or code that must be released before a queue
may start it. Make a switch for it in every `env.hcl`, `false` at first, and name it in `second_step` of
`project.hcl`, as the pattern `worker` does with `take_jobs`. The proof then tries both states. Write in the README
of the project when a person turns it on.

**The processor of the image** is `architecture`. `compute/ecs` and `compute/lambda` start with `arm64`, `compute/batch` with `x86_64`: keep one
value in `project.hcl` and give it to all of them.

At the end correct `README.md` of the project: what you added, the steps, and what each environment has.

**Never make security a choice of an environment:** encryption, TLS, private networks, login, rights, firewall
rules and logs are the same everywhere, also when it costs a little in dev. To save money in dev change sizes,
numbers of copies, zones, days and schedules.

An account may be shared by all environments. A **network or cluster** may be shared only by lower ones, or by preprod
and prod. **Never lower with higher**, and only when they ask for it.

**Another account, Region or organization** must reach something? "Accounts and Regions" in the README of the module
says which input allows it here, and which module and input the other side uses.

## 5. Prove it

```bash
python3 <library>/tests/verify_patterns.py --project <folder>
```

It needs `terraform`, `terragrunt`, `tflint` and `trivy`. It applies every layer of every environment with
mock answers, compares the names of all environments, and never calls AWS. The answers are invented: when an error speaks of something that is right
in the project, never weaken the project. Give the right answer in `tests/<layer>.auto.hcl`, as the message shows. **It cannot see a missing right.** So check by hand: each role has the
`_policy_json` of everything that its code uses, each key allows the services of "Key policy", and each security group
lets the traffic through. Fix what it finds in the project. A bug in a module goes to its maintainers, as
[SKILL.md](../SKILL.md) says. If a tool is missing, run what you can and say what did not run.

## 6. Report

1. What is in the folder: layers, environments, modules with their release.
2. Placeholders that are left, with file and name.
3. What a person does now, in order: from `README.md` of the project. The first command, the secrets that they
   write themselves, the release of their code.
4. What was proved with mock answers, and that **nothing ran in AWS**.
5. What costs money while nobody uses it, and how to stop it in dev.
