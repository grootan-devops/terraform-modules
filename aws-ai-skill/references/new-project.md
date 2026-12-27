# From "I am building this" to a project

The developer says what they build. You find out the little that you must know, recommend, and after a yes write a project that works for
every environment.

`<library>` is the path that `start.py` printed. Read `blueprints/README.md` and `docs/aws-module-guide.md` there. Do not read all modules.

## 1. Find out what is missing

Look first: the repository of the app often shows the language, a `Dockerfile`, the database, the port, and which AWS services it calls.
Then ask **only what you cannot see, all at once, at most six questions, each with a proposal**:

| Question | Why it matters | Proposal when they do not know |
| --- | --- | --- |
| What does it do, and who uses it: the internet, the company, or other programs? | Public or private, login, firewall | Private |
| What does it keep: records, files, tables for reports? Personal data? | Which database, backups, rights | One database, private buckets |
| How much and how often: always busy, office hours, a few times a day? | Servers or pay by use, and the price | Pay by use |
| Which environments? | Folders and values | dev, uat, prod |
| Which AWS account and Region? All environments in one, or some apart? | Where it lives. Every mix works, and names never collide | One account and one Region for all |
| Which domain? | Certificate and names. `web-app` and `serverless-api` cannot start without a real one | None yet: a placeholder, and say that it stops the first start |

Only when it applies, as part of the same questions:

| They have | Ask |
| --- | --- |
| Only employees, or an office | How do they reach AWS: a company VPN, and where does it end (transit gateway, VPN connection, client VPN)? Which addresses do they come from? |
| Users who log in | May anybody sign up, or are they invited? Must everybody use an authenticator app, such as staff who see data of others? Without an answer it stays optional |
| Mail to people | Which domain and sender, and who reads the answers and bounces? |
| Events or messages | Who receives them? Without a receiver a message is lost |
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

**Do the accounts or Regions only live apart, or do they work together?** Apart needs nothing more. Together means a shared network, the same data in two Regions, one place for logs
and backups, or something that one account offers to another one. Then read `blueprints/many-accounts/README.md`: "The four cases" and "Which connection when?" name the module for each need, and
its stacks show both sides of every connection. Take only the parts that somebody needs: a second Region doubles the price of prod.

**Ask this one separately, and always:** services such as CloudTrail, Config, GuardDuty, Inspector and Security
Hub watch a **whole account and know no dev or prod**.

- "Are they set up already for these accounts?" If yes, leave them out.
- "Should an environment be left out, such as dev?" That works only when it has its own account. If dev shares
  an account with others, say so: only parts can be left out then, such as resource types in Config.
- They belong to a project of their own, the blueprint `account`, never into the project of the app.

## 2. The need decides

Work from what the developer needs, never from what a blueprint has.

1. **Write down the needs**, one line each, in their words: "users upload photos", "a report every night". Leave out what nobody asked for.
2. **Let the [toolkit](./aws-toolkit.md) discover**, when it is there: which AWS services fit each need today, their limits, and if they are in the Region. Ask it about the need, not
   about our modules. Leave its CDK and CloudFormation answers aside.
3. **Find our module for each need:**

   ```bash
   python3 scripts/catalog.py --library <library> map <service> <service>
   python3 scripts/catalog.py --library <library> find <words of the need>
   python3 scripts/catalog.py --library <library> code <the modules that you found>
   ```

   `find` also shows how a blueprint solves such a need, often with several modules together. `code` shows what a module can do besides: look at "only there" for a feature
   that meets a need without another module, such as `browser` of an agent.

   Several fit? "Which one" in the README of the group, and what the developer said about time, load and price, decide. **Our answer wins:** when the toolkit prefers another service
   than the module that we have for the same need, take ours, and name the difference only when the developer would notice it. A service without a module is not an option.
4. **Now look for a head start:**

   ```bash
   python3 scripts/catalog.py --library <library> fit <all modules that you need>
   ```

   It names the nearest blueprints and the one that has most of what you need, what to add and what to **take away**, and in which stack of a blueprint the missing modules are wired
   already: [copy from there](../SKILL.md#5-look-things-up). `blank` has only keys, alarms and states: take it when the others have more to take away than they help. In `databases` you
   take away with one word in `uses`, so a long list there is no work. Read the README of the blueprint too: it may solve the need in another way than you planned. One app of one team is
   one project, also when it needs parts of two blueprints. Two systems that live apart are two projects.

5. See how they fit:

   ```bash
   python3 scripts/catalog.py --library <library> plan <all modules that you need>
   ```

   It shows how they connect, which rights they offer, what costs money while nobody uses it, and which required inputs nobody fills yet.

**Work in the background?** "Which one" in `modules/aws/compute/README.md` decides between Lambda, Batch and ECS with a queue. The first
question is how long one job takes, the second one is if it may be stopped in between.

**Each module needs a need.** One that stands for no line of step 1 goes out, also when the blueprint has it: it costs money and somebody must look after it. Keys, alarms, logs, and the
firewall and certificate of something public are never "not needed".

## 3. Recommend, and wait for a yes

Show this, and stop:

1. **One table:**

   | What you need | Module | Why this one, and the features to turn on | Costs while idle |
   | --- | --- | --- | --- |

2. **A picture:** `catalog.py picture <modules>` writes it for Mermaid. Take out arrows that this system does not use. If you cannot show a diagram, leave it out.
3. **The price of a month** for each environment, from the skill `estimating-aws-workload-costs` of the toolkit. Give it the services, the Region, the sizes from
   `catalog.py values <environment> <module>`, and how much the app is used. It needs an AWS login that may read prices; the user decides that. Name what you assumed, and say that
   it is an estimate. **Without the toolkit give no number**, only what costs money while idle, and offer the number for when it is installed.
4. **In short sentences:** what it does not have, and the next best choice of ours; what differs between the environments, and that security is the same in all of them; what they must
   have or do by hand, such as accounts, domain, image and secrets.

After the project is written, [the report of the check](./change-project.md#check) has the exact sizes: correct the estimate when it differs.

## 4. Write the project

```bash
python3 <library>/blueprints/new.py <blueprint> <folder> \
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
- It also writes `AGENTS.md` and `CLAUDE.md`: rules for every AI tool that works there later. Leave them in.
- **A blueprint has no programs.** What the functions, jobs and containers get and must do is in the README of the project, such as "Your code". Tell the user, and write no program unless they ask.

Then fit it to the need: [take away](./change-project.md#take-a-module-away) what `fit` named, and [add](./change-project.md#add-a-module) what is missing. **The sizes too:** the values of a blueprint
are a start. Set them from what the developer said about load, time and money. At the end correct `README.md` of the project: what you added, the steps, what each
environment has, and the picture from `catalog.py picture --project <folder>`.

**Never make security a choice of an environment**, also when it costs a little in dev. To save money in dev:

- Sizes, numbers of copies, zones, days and schedules.
- **What costs by the hour counts most:** NAT gateways, load balancers, VPN attachments and copies that always run. Let dev sleep: destroy its layer `app` when nobody works, the data stays. Or make a switch in
  `env.hcl` that takes these modules away with `count`.
- Never turn off point-in-time recovery to save money. Keep fewer days.
- Never the things above, and never a network that dev shares with prod.

An account may be shared by all environments. A **network or cluster** may be shared only by lower ones, or by preprod
and prod. **Never lower with higher**, and only when they ask for it.

## 5. Prove it

1. [Check the project](./change-project.md#check), with `--report`.
2. [Check the project](./change-project.md#check-the-project-against-the-code) and [the rights](./change-project.md#check-the-rights-against-the-code) against the code, when you can see it. If not, name for the
   developer the handler, variables, ports and routes that their code must have, and what each role may do.
3. Write the commands for [the first start](./run-project.md#before-the-first-start).

## 6. Report

1. What is in the folder: layers, environments, modules with their release.
2. Placeholders that are left, with file and name.
3. What a person does now, in order: limits first, because they take days, then the steps of `README.md` of the project, the secrets that they
   write themselves, and the release of their code.
4. What was proved with invented answers, and that **nothing ran in AWS**.
5. The estimate, what costs money while nobody uses it, and how to stop it in dev.
