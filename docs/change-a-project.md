# Change a project

How to change a project that [`blueprints/new.py`](../blueprints/README.md) made: add or take away a module, add an environment, check
it, and prepare the first start. The layout is in [Terragrunt architecture](terragrunt.md), and the rules around
every module call are in [Consuming modules](consumption.md).

**Look first** at `project.hcl`, `envs/*/env.hcl`, `stacks/` and `layers/`. A project without these files keeps its own layout: add module
calls as its other ones are, and check it in its own way.

In the commands, `<library>` is a checkout of this repository **at the release that the project pins** in `?ref=`, and `<project>` is your
project. The [skill `aws-tf-module-consumer`](https://github.com/grootan-devops/ai-skills/tree/main/aws-tf-module-consumer) does these
steps with an AI tool. Everything here also works without it.

## Add a module

1. **Find the module.** Look in the [module index](../modules/aws/README.md), "Which one" in the README of its group, the
   [module guide](aws-module-guide.md), or [`catalog.json`](../modules/aws/catalog.json). "At a glance" in its README says what it
   costs while nobody uses it. Each module needs a need: one that stands for nothing that somebody asked for only costs money and work.
   A service without a module is not an option: take what the module guide names in its place, or
   [report it](../CONTRIBUTING.md). Before you take it, look up its [fixed price](#fixed-prices).
2. **Pick the layer.** "At a glance" names it, see [layers of a project](module-standard/01-layers.md#layers-of-a-project). Data never
   goes into the layer `app`. When two modules would need each other's layer, put both into the earlier one.
3. **Write the call** in `stacks/<layer>/main.tf`, with the same `?ref=` as the others. Take each part from the right place:

   | From | Take | Why |
   | --- | --- | --- |
   | A [blueprint](../blueprints/README.md) that has the module | The call, its wiring, key policy, variables and values | It works together with the other modules, and is checked for every environment |
   | `examples/main.tf` of the module | A feature that no blueprint has | It shows every input of one module |
   | The README of the module | What an input means, limits, "Key policy", "Connects to" | It decides when the others differ |

   Never copy an example as a whole: it turns on every feature, for one invented prod. Leave out its `provider` blocks, fixed names,
   accounts, Regions and ARNs.
4. **Connect it** as "Connects to" in its README says. What comes from another layer needs three things: an output there, a line in
   `layers/<layer>.hcl` with a mock value (`"{}"` for a policy), and a variable here.
   - **Who calls a function gets `alias_arn`**, the released version. `arn` runs the newest code, and is for policies.
   - **A wrong field name inside an input is lost without a message.** Terraform drops it, and the default stays. Take each name from the
     README, never from memory.
   - `Error: Cycle` means that both sides wait for each other. The README of one of them says what to use, such as `arn` in place of
     `ready_arn`, an ARN written by its name, or `grants` of [`security/kms`](../modules/aws/security/kms/README.md).
   - **Small files or items that belong to the infrastructure**, such as settings, rules or a mapping: `files` of
     [`storage/s3/standard`](../modules/aws/storage/s3/standard/README.md#files-from-terraform) and `items` of
     [`database/dynamodb`](../modules/aws/database/dynamodb/README.md), and no script. Never secrets, because they end up in the state.
     Never data that the app changes: the next apply writes the old value again. An entry that you take away from `files` deletes the file
     with all its old versions.
5. **Give the rights and the key**, see [below](#keys-and-rights).
6. **Put the values that differ** into **every** `env.hcl`, with the same names in the same order. Take them from "Values by environment"
   in the README. A value that belongs to the code goes into `project.hcl`. Security is the same everywhere. More zones, copies, standbys and
   bigger sizes go in only when somebody asks for them, see [Fixed prices](#fixed-prices).
7. **Review the [fixed prices](#fixed-prices) once more, and check it**, see [Check a project](#check-a-project).

**No way around a module.** No `resource` block, no module from somewhere else, no copy, no override file, and no `provisioner`,
`null_resource` or script that fixes what a module does. No `awscc` and no Cloud Control in a project:
[the module index](../modules/aws/README.md#what-only-cloud-control-and-awscc-have) lists what only they have. Every input in a README may
be set, also one that replaces a default. Is a setting of AWS missing? Search its name in the README of the module first: it may say why it
was left out, and what to take in its place. A bug or a real gap goes [to DevOps](../CONTRIBUTING.md).

**The processor of an image** must be the one that you set in each module that runs it. The default is `arm64`, see
["Which one" of compute](../modules/aws/compute/README.md#which-one): keep one value in `project.hcl`.

### Fixed prices

A fixed price is paid also when nobody uses the resource. For each module and each option that you add:

1. **Have a reason.** Take something with a fixed price only for a need, or because somebody asked for it.
2. **High availability is off, in every environment, also in prod:** one copy, one gateway, no standby, the cheapest and smallest size. More
   zones, copies, bigger sizes and more speed come only when somebody asks for them. Subnets in several zones stay: they are free, and AWS often
   requires them.
3. **Say once, in plain words, what prod then lacks**, in the README of the project: when a zone or the one copy fails, the app stops
   until it is back. Say there how to turn on more.
4. **Share before you add.** Take one that serves many, see [What to create only once](aws-module-guide.md#what-to-create-only-once).
5. **See whether there is a fixed price:** "Price while idle" in "At a glance" of the README says what has one. It names no amount.
6. **Look up the current AWS price** for your Region and for the size that you really take, on the price page of AWS. Never take it from
   memory. Multiply it by the number that one environment has, over all calls of the module.
7. **A high price needs a yes, or the OK of DevOps.** The levels of the skill
   [`aws-tf-module-consumer`](https://github.com/grootan-devops/ai-skills/tree/main/aws-tf-module-consumer) say from where, and what to
   do. A common service is no exception.
8. **A price that you cannot find counts as high.** Ask DevOps, and never call it cheap.
9. **Before you finish, review all fixed prices of the project once more.** Is each one needed? Can it be smaller or shared? Report the
   sum for each environment, price times number, and name the prices that you did not find apart.

**Never save on security, encryption, backups, point-in-time recovery or deletion protection.** Where to save, see
[Save money](#save-money).

### Keys and rights

- **Rights:** every output that ends with `_policy_json` fits `inline_policies` of the role that needs it. Do not write a policy by hand when
  a module offers one.
- **Key:** read "Key policy" in the README of the module. The KMS key of the layer must allow the AWS service, best with
  [`aws_services`](../modules/aws/security/kms/README.md#aws-services-by-name) of `security/kms` and the condition that the README names for
  this service. A module that sends into something encrypted needs that key too, such as `target_kms_key_arns` of
  [`integration/eventbridge/event-bus`](../modules/aws/integration/eventbridge/event-bus/README.md).
- **The check finds two gaps only:** a role that sends or reads encrypted data without any key, and an encrypted log group that the key of
  its layer does not allow. It sees no other missing right.
- **A bucket in a backup plan** must send its events to EventBridge, or the backup misses new files without a message. `backup` of
  `storage/s3/standard` turns this on. A bucket that the plan picks by tag or ARN needs `notifications = { eventbridge = true }`, see
  [`storage/backup`](../modules/aws/storage/backup/README.md).
- **Several agents that share what they know** use one memory: `memory.existing` of
  [`ai/agentcore/agent`](../modules/aws/ai/agentcore/agent/README.md). Share only between agents that may know the same.

### Two applies

Some things work only after a first apply, such as a domain that must be verified, or code that you must release before a queue may start
it. Make a switch in every `env.hcl`, `false` at first, and name it in `second_step` of `project.hcl`, as the blueprint
[`worker`](../blueprints/worker/README.md) does with `take_jobs`. The check then tries both states.

A module that stops with `Invalid for_each argument` or `Invalid count argument`, "cannot be determined until apply", is a bug of the
module. Report it, and do not work around it with `-target`.

### Other accounts and Regions

"Accounts and Regions" in the README of a module says which input allows the other side, and which module and input it uses. The blueprint
[`many-accounts`](../blueprints/many-accounts/README.md) shows both sides of each connection in one project.

- **A value from another account or Region** is a `dependency` whose `config_path` is the folder of that place. `deploy_role_arn` in each
  `env.hcl` lets Terragrunt read it.
- **Both sides need each other**, such as a hub and the networks that ask to join: make no circle, but a switch in `second_step` and a
  `data` lookup of what the other side made.
- **Two Regions in one stack:** `second_region` in `project.hcl` gives the provider `aws.second`. Take it only when both parts need each
  other, such as two buckets that copy to each other. Otherwise use one state for each Region.
- **A key, a bucket or a queue for others** needs two rights: the policy of the thing here, and the policy of the role there. The check
  does not see the first one.

## Take a module away

Because nobody needs it, or another module takes its place.

1. **Is it applied already?** Then this deletes it in AWS, with its data. Decide first what you must keep. In an environment with
   `protect`, AWS or Terraform refuses, which is right: a person turns it off first.
2. **Is there a switch**, such as `team_vpn` in the blueprint [`online-shop`](../blueprints/online-shop/README.md)? Turn it off if you want
   it gone for a while. If it goes for good, take out everything.
3. **Search for its name** in the whole project, such as with `rg -n -i '<name>' <project>`, and look at each place. One word can mean two
   things: a warehouse with parcels and a data warehouse.

   | Where | What |
   | --- | --- |
   | `stacks/` | The module call, and what only it used: variables, outputs, locals, rights in `inline_policies`, statements in the key policy, security groups and their rules, secrets, add-ons, alarms, dashboard widgets, words in descriptions |
   | `layers/*.hcl` | The `dependency`, its mocks and the inputs |
   | `project.hcl` and **every** `env.hcl` | Settings, entries in `second_step`, switches |
   | The code of the app | Functions and callers, volumes in Kubernetes files, scripts, files that somebody uploads |

4. **Does only one setting go, and the module stays?** Read "Lifecycle and Recreation" in its README: some settings stay on in AWS until you
   set them to `false`, and may cost money.
5. **A layer that is empty now goes too:** its folder in `stacks/` and in each `envs/*/`, and its file in `layers/`.
6. **Something that closes a door stays**, such as a rule that answers 403 for a path, until the app has no such path any more.
7. **Does the app now get invented, old or no data?** That matters more than the list of files.
8. **Never take away, to save money:** encryption, the firewall and certificate of something public, keys, logs, alarms in prod, private
   networks. Make them smaller, or choose another service.
9. [Check it](#check-a-project) and correct `README.md` of the project. The check names variables, settings and mocks that nobody uses. It
   does not see a security group, an output or code that nobody needs.

## Add an environment

```bash
python3 <library>/blueprints/new.py add <project> --envs uat
python3 <library>/blueprints/new.py add <project> --envs prod@us-east-1 --accounts prod=<account ID>
```

- Allowed names: `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` and `prod`. `qa` and `staging` take the values of `uat`,
  `sandbox` and `test` those of `dev`. The same environment may be in two Regions.
- The command copies the nearest environment. Between two levels, a setting gets another value only where the blueprint has another one
  for the new level, so your runtime or image stays. Without `made_from` in `project.hcl` it copies the sizes too.
- Every domain gets the name of the environment, the network gets its own address range, and each switch in `second_step` starts turned off.
- Go through **all** values that it prints, also those marked "your own setting". Keep more zones, copies, standbys and bigger sizes only
  where somebody asked for them, also in prod, see [Fixed prices](#fixed-prices). Then [check the project](#check-a-project).
- A project with places, such as `many-accounts`, takes no `add`: copy a folder in `envs/`, change its `env.hcl`, and leave only the layers
  that it names in `layers`.

**One account or several** is in [Terragrunt architecture](terragrunt.md#one-account-or-several-one-region-or-several). A hosted zone lives
in one account, so two accounts need two zones, such as `nonprod.example.com` and `example.com`. When accounts or Regions must also **work
together**, read "The four cases" and "Which connection when?" in [`many-accounts`](../blueprints/many-accounts/README.md), and take only
the parts that somebody needs: a second Region costs much, see "What costs money while nobody
uses it" there.

**Who may share:** an account may hold all environments. A network or a cluster may be shared only by lower environments, or by preprod and
prod, never lower with higher, and only when you want it. See [sharing between environments](terragrunt.md#sharing-between-environments).

**Services that watch a whole account**, such as CloudTrail, Config, GuardDuty, Inspector and Security Hub, know no dev or prod. They are
never part of the project of an app: they belong to the blueprint [`account`](../blueprints/account/README.md). Leave out what is set up
for the account already. To leave out dev, dev needs its own account, see
["Which accounts are watched?"](../blueprints/account/README.md#which-accounts-are-watched).

## Check a project

```bash
python3 <library>/tests/verify_blueprints.py --project <project> --report report.json
```

It needs `terraform`, `terragrunt`, `tflint`, `trivy` and `python3`. It applies every layer of every environment with invented answers,
and **never calls AWS**. It takes the modules of the checkout that you run it from, not of `?ref=`, so use the release of the project.

- It gives the application another name of the same length, so that names which are too long for AWS fail.
- It refuses what is not made of our modules, and gives each layer the real policies of the layers before.
- `report.json` says what each environment gets, with sizes, what the code must match, and what each role may do. It holds no value of a
  secret. Do not commit it.
- **It does not prove that AWS accepts the project.** That shows only at the first start. It does not know the code of the app, see
  [below](#match-the-code-of-the-app).
- **It is no plan.** When a real plan shows more than you changed, somebody changed something by hand, or the plan is of another project.
  Find out before you apply.

### Errors of the check

| Message | Do |
| --- | --- |
| An error about something that is right in the project | It comes from an invented answer. **Never weaken the project for it.** Give the right answer in `tests/<layer>.auto.hcl` of the project, as the message shows |
| `resource ... is not from a module`, `is not a module of grootan-devops/terraform-modules at a release`, `an override file`, `a provisioner` | Use a module of this library at a release, see [Add a module](#add-a-module) |
| `the modules are of several releases` | Give all modules the same `?ref=` |
| `module '...' sets ..., which ... does not have` | A wrong name of an input or field. Take it from the README of the module |
| `no layer uses ...`, `the mock of ... has ..., and no input takes it` | Take out what is left over, or give it to a layer |
| `the stack ... has no output ...` | A wire in `layers/` names an output that is not there |
| `must have the same settings as ..., in the same order`, `environment must be ...` | Correct that `env.hcl` |
| `... makes security a choice of an environment` | Take the variable out: security is the same everywhere |
| `these layers need each other` | Move the module that makes the circle into the earlier layer |
| `the role ... may use ..., and no key` | Give the module the key of the other side. Has the other side a key of AWS? Then write `# no key needed: <module call>` in the `main.tf` |
| `the key of this layer does not allow CloudWatch the log group ...` | Add its ARN to the statement for logs in the key policy |
| `... both make ...` | Two environments would take the same name. Put the environment or Region into it |
| `not installed: ...` | Install the tool. Run what you can with `--static-only`, and say what did not run |
| A bug of a module | [Report it](../CONTRIBUTING.md), without a workaround |

## Match the code of the app

The check proves that the parts fit. A wrong name in the code of the app passes it. So compare the report with the code, for each
environment: handler, runtime, names of the variables, ports, health paths, and routes with their login. **The values of a blueprint are
only an example:** its handler, routes and variables nearly never fit your code as they are. The skill `aws-tf-module-consumer` has a
script that lists them.

Two things that often do not fit:

- **Links to files in S3** (presigned URLs): with your own key, the default, a link works only with Signature Version 4, see
  [links that your app signs](../modules/aws/storage/s3/standard/README.md). In Python:
  `boto3.client("s3", config=Config(signature_version="s3v4"))`.
- **Big requests in `web-app`:** its firewall lets files, and bodies above 8 KB, in only on `upload_paths` of `project.hcl`, see the
  [blueprint](../blueprints/web-app/README.md).

**Rights of the code.** Compare what the code needs with what its role may do. The skill has a script for the comparison.

1. Let `iam-policy-autopilot` of AWS read the code, on your computer:

   ```bash
   DISABLE_IAM_POLICY_AUTOPILOT_TELEMETRY=true \
     uvx iam-policy-autopilot@latest generate-policies <source files> --region <region> --account <account ID> > needs.json
   ```

   It does not see presigned links: they need the same right as the call itself, such as `s3:GetObject`. For a language that it does not
   know, list the calls of the AWS SDK yourself.
2. Compare each action with `roles` of the role of the app in `report.json`.
3. **A right is missing:** find the module whose `_policy_json` has it, and add that to `inline_policies`. Never write it by hand when a
   module offers it, and never take over the policy of the tool: it is wider than ours.
4. **A right that the code does not need:** take it away only when you are sure. The code may use it somewhere else.
5. No tool compares the other gates: security groups, the key policy, and the policy of the bucket, queue or topic.

The names of tables, buckets and queues in the report are invented. It shows which rights a role has, not on which of two tables.

## Save money

**Security is never a choice of an environment**, also when it costs a little. In every environment, also in prod, save on these:

- Sizes, numbers of copies, zones, days and schedules.
- **What costs by the hour counts most:** NAT gateways, load balancers, VPN attachments, and copies that always run.
- **Let the app sleep** where it may, such as in dev: destroy the layer `app` when nobody works, and the data stays. After the next apply, release your code again where a
  pipeline brings it. Or make a switch in `env.hcl` that takes these modules away with `count`.
- **Never turn off point-in-time recovery.** Keep fewer days.
- Never a network that dev shares with prod.

## Before the first start

**Look at these with commands that only read**, so that the first apply does not stop halfway. A login that can only read is enough for
them. The skill `aws-tf-module-consumer` has a script that writes the commands for your project.

| Look at | Command | You want |
| --- | --- | --- |
| No placeholder is left | `grep -rn -e example.com -e 111122223333 -e Z0123456789ABCDEFGHIJ -e 0123456789abcdef <project>/envs` | Nothing |
| The right account | `aws sts get-caller-identity --query Account --output text` | `account_id` of the environment |
| The bucket for the state | `aws s3api head-bucket --bucket <state_bucket> --region <state_region>` | 404 before the first start. 403: the name belongs to somebody else |
| The hosted zone | `aws route53 get-hosted-zone --id <id> --query HostedZone.Name --output text` | The name of your zone. `web-app` and `serverless-api` cannot start without a real domain |
| Each image | `aws ecr describe-images --registry-id <account> --repository-name <name> --image-ids imageTag=<tag> --region <region>` | An image |
| The zones | `aws ec2 describe-availability-zones --region <region> --query 'AvailabilityZones[].[ZoneName,ZoneId]' --output text` | Your `zones`. Containers on `arm64` do not run in `use1-az3` |
| Mail | `aws sesv2 get-account --region <region> --query ProductionAccessEnabled` | `true`. `false` is the sandbox of SES: ask AWS for access early |
| Servers with your key, new account | `aws iam get-role --role-name AWSServiceRoleForAutoScaling` | A role. If not: `aws iam create-service-linked-role --aws-service-name autoscaling.amazonaws.com` |
| A Bedrock model | `aws bedrock get-foundation-model-availability --model-id <model, without eu. or us.> --region <region>` | Authorized and available. If not, ask for access in the console |
| Rights on tables | `aws lakeformation get-data-lake-settings --region <region>` | The role that runs Terraform is an admin: `lake_admin_arns` in the project of the account |
| Limits | `aws service-quotas list-service-quotas --service-code <fargate, ec2, vpc or lambda> --region <region>` | Enough for your busiest time, plus what already runs there |

- **A limit that is too low is the most common surprise.** A new account may allow only 6 vCPUs on Fargate. Raise it in Service Quotas
  early, because that can take days, or lower `max_copies` or `max_vcpus` until then.
- Check that every service of the project is in the Region.
- **Some steps Terraform cannot do.** Search the READMEs of your modules for "after the first apply" and "What this module cannot set".
  For example, a new [Aurora DSQL](../modules/aws/database/dsql/README.md) cluster has no point-in-time recovery until you run one command,
  in every environment.
- Then follow `README.md` of the project, one step at a time, lower environments first, and wait for the result of each. Fix an error in
  the project or the code. What you change by hand in AWS, the next apply takes away.

[Documentation index](../README.md#documentation)
