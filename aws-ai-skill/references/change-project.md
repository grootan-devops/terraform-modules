# Change a project

Look first: `project.hcl`, `envs/*/env.hcl`, `stacks/` and `layers/`. A project without these files keeps its own layout: add the module calls as
its other ones are, and use the check of that project.

## Add a module

1. **Find out** what is needed with the [toolkit](./aws-toolkit.md), then our module with `catalog.py map` or `find`. Show the user the module, why, and what it
   costs while idle. Wait for a yes.
2. **Layer:** `layer` in `catalog.py show`. Data never goes into the layer of the app. If two modules would need each other's layer, put both
   into the earlier one.
3. **Module call** in `stacks/<layer>/main.tf`, with the `?ref=` of the others. `catalog.py code <module>` says where to copy it from: the call from a blueprint, with its variables, outputs and
   key policy, and [a feature that only the example has](../SKILL.md#5-look-things-up) from there. Take out what this project does not have.
4. **Connect it** as "Connects to" of its README says. Something from another layer is an output there, a line in `layers/<layer>.hcl` with a mock
   value (`"{}"` for a policy), and a variable here.
   - **Who calls a function gets `alias_arn`**, the released version. `arn` is the newest code, and only for policies.
   - `Error: Cycle` means that both sides wait for each other. The README of one of them says which ARN to write by its name.
   - `sets logs.retention, which log-group does not have` means a wrong field name. Terraform itself drops such a field without a message, and the default stays. Take the name
     from the README of the module, never from memory.
   - `Invalid for_each argument` or `Invalid count argument`, "cannot be determined until apply", is a [bug of the module](../SKILL.md#report-to-devops). No `-target`.
   - **Small files or items that belong to the infrastructure**, such as settings, rules or a mapping: `files` of `storage/s3/standard` and `items` of `database/dynamodb`, and no script. Never
     secrets, because they would be in the state, and never data that the app changes: the next apply writes the old value again.
5. **Rights:** an output that ends with `_policy_json` goes to `inline_policies` of the role that needs it.
   - **A bucket in a backup plan** needs `notifications = { eventbridge = true }`, or its backup misses new files without a message.
   - **Several agents that share what they know** use one memory: `memory.existing` of `ai/agentcore/agent`. Share only between agents that may know the same.
6. **Key:** read "Key policy" in its README. The KMS key of the layer must allow the AWS service, best with `aws_services` of `security/kms` and the condition that its README names for this service, and a module that sends into something encrypted needs that key too, such as
   `target_kms_key_arns` of a bus. The check finds a role without any key and a log group that the key does not allow, and nothing else of this kind.
7. **Values that differ** go into **every** `env.hcl`, with the same names in the same order: `catalog.py values <environment> <module>`. Values that belong to
   the code go into `project.hcl`.
8. [Check it](#check).

A README is long: read from the top to "Values by environment", then only the sections that you need.

**The processor of an image** is `architecture`. `compute/ecs` and `compute/lambda` start with `arm64`, `compute/batch` with `x86_64`: keep one value in
`project.hcl` and give it to all of them.

**Some things need two applies:** a domain that must be verified first, or code that must be released before a queue may start it. Make a switch
for it in every `env.hcl`, `false` at first, and name it in `second_step` of `project.hcl`, as the blueprint `worker` does with `take_jobs`. The check then
tries both states.

**Another account, Region or organization** must reach something? "Accounts and Regions" in the README of the module says which input allows
it here, and which module and input the other side uses. `blueprints/many-accounts` shows both sides in one project:

- **A value from another account or Region** is a `dependency` whose `config_path` is the folder of that place. `deploy_role_arn` in each `env.hcl` lets Terragrunt read it.
- **Both sides need each other**, such as a hub and the networks that ask for it: no circle, but a switch in `second_step` and a `data` lookup of what the other side made.
- **Two Regions in one stack:** `second_region` in `project.hcl` makes the provider `aws.second`. Take it only when both parts need each other, such as two buckets that copy to each other.
- **A key, a bucket or a queue for others** needs two rights: the policy of the thing here, and the policy of the role there. The check sees the second one only.

## Take a module away

Nobody needs it, or another one takes its place.

1. **Is it applied already?** Then this deletes it in AWS, with its data. Say so, and ask what must be kept. In an environment with `protect` AWS or Terraform refuses, which is right: a person turns
   it off first.
2. Is there a switch for it, such as `team_vpn = false`? Ask if it should be turned off for a while, or go for good. For good means all of it:
3. **Search for its name first**, in the whole project, and look at each place: `rg -n -i '<name>' <project>`. One word can mean two things: a warehouse with parcels and a data warehouse.

   | Where | What |
   | --- | --- |
   | `stacks/` | The module call, and what only it used: variables, outputs, locals, rights in `inline_policies`, statements in the key policy, security groups and their rules, secrets, add-ons, alarms, widgets, words in descriptions |
   | `layers/*.hcl` | The `dependency`, its mocks and the inputs |
   | `project.hcl`, **every** `env.hcl` | Settings, entries in `second_step`, switches |
   | The code of the app, when it is there | Functions and callers, volumes in Kubernetes files, scripts, files that somebody uploads |

4. **Does only one setting go, and the module stays?** Read "Lifecycle" in its README: some settings stay on in AWS until you set them to `false`, and may cost money.
5. A layer that is empty now goes too: its folder in `stacks/` and in each `envs/*/`, and its file in `layers/`.
6. **Something that closes a door stays**, such as a rule that answers 403 for a path, until the app has no such path any more. Say that you left it, and why.
7. **Does the app now get invented, old or no data?** Say that first: it matters more than the list of files.
8. **Never take away** for less money: encryption, the firewall of something public, logs, alarms in prod, private networks. Make them smaller, or choose another service.
9. [Check it](#check) and correct `README.md`. The check names variables, settings and mocks that nobody uses. It does not see a security group, an output or code that nobody needs. In
   `catalog.py picture --project <project>` look at each box that you do not know: a group of settings such as `security_group_ids` draws an arrow also to somebody who does not use it.

## Add an environment

```bash
python3 <library>/blueprints/new.py add <project> --envs uat
python3 <library>/blueprints/new.py add <project> --envs prod@us-east-1 --accounts prod=<ID>
```

It copies the nearest environment. A setting gets another value only where the blueprint has another one for the new level, so your runtime or image stays. Every domain gets the name of the
environment, and what a person turns on after the first apply starts turned off. Go through **all** values that it prints with the user, also those with "your own setting". Without
`made_from` in `project.hcl` it copies the sizes too: check them with `catalog.py values`. Then [check](#check).

## Move to a newer release

1. Get both: `start.py --project <project>` prints the library that the project uses now, `start.py --release newest` the newest one.
2. What changes for the modules of this project:

   ```bash
   python3 scripts/catalog.py --library <new> changes --old <old> --project <project>
   ```

   It names inputs and outputs that are gone or now required, and the parts of `MIGRATION.md` and `CHANGELOG.md` to read. **Read them all**, also when nothing
   must change: a default may have changed.
3. Make the report of the project with the old release, see [below](#check).
4. Change `?ref=` of all modules at once, and what step 2 named. Then make the report with the new release, and compare both:
   `diff <(python3 -m json.tool old.json) <(python3 -m json.tool new.json)`.
5. Tell the user in three lists: what must be done by hand, what AWS makes again (from `MIGRATION.md`, "Lifecycle" in the READMEs and the
   comparison), and what is only new. **Only a real plan shows everything that is made again**: they make it, and [run-project.md](./run-project.md#explain-a-plan) explains it.
6. Lower environments first, one after the other.

## Check

```bash
python3 <library>/tests/verify_blueprints.py --project <project> --report report.json
```

It applies every layer of every environment with invented answers and never calls AWS. It also refuses resources that are not from our modules. `report.json` says
what each environment gets and what each role may do; do not commit it.

- **An error about something that is right in the project** comes from an invented answer. Never weaken the project for it. Give the right answer
  in `tests/<layer>.auto.hcl`, as the message shows.
- **A bug in a module** goes to [DevOps](../SKILL.md#report-to-devops).
- If a tool is missing, run what you can and say what did not run.

## Check the project against the code

The check above proves that the parts fit. It does not know the code of the app, and a wrong name passes it. So, when you can see the code:

```bash
python3 scripts/rights.py --report report.json --environment dev --code
```

It lists the handler, the runtime, the names of the variables, the ports and health paths, and the routes with their login. Compare each one with the code. **The values of a blueprint are only
an example:** its handler, its routes and its variables nearly never fit as they are.

Look at one more thing in code that makes links to files in S3: with a KMS key, which is our default, a link works only with Signature Version 4. In Python that is
`boto3.client("s3", config=Config(signature_version="s3v4"))`.

## Check the rights against the code

1. Let `iam-policy-autopilot` of AWS read what the code needs:

   ```bash
   DISABLE_IAM_POLICY_AUTOPILOT_TELEMETRY=true \
     uvx iam-policy-autopilot@latest generate-policies <source files> --region <region> --account <account ID> > needs.json
   ```

   It reads the code on this computer. **It does not see presigned links:** they need the same right as the call itself, such as `s3:GetObject`. Look for them yourself, and add them
   with `--need`. For a language that it does not know, list the calls of the AWS SDK yourself.
2. Compare, once for each app and its role. Without `--role` it lists the roles:

   ```bash
   python3 scripts/rights.py --report report.json --environment dev
   python3 scripts/rights.py --report report.json --environment dev --role <part of the name> --needs needs.json --need s3:GetObject
   ```

3. `MISSING`: find the module whose `_policy_json` has it, and add it to `inline_policies` of the role. **Never write a policy by hand** when a module offers it, and never take
   over the policy of the tool: it is wider than ours.
4. "not needed by the code": tell the user, and take a right away only when they agree. The code may use it somewhere else.
5. Then look at the other three gates, which no tool compares: the network ([security groups](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-security-groups.html) let it through), the key policy, and the
   policy of the bucket, queue or topic.
