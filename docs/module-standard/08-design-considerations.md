# 8. Design considerations for every module

Work through these before writing code. Service names here are only examples.

## 8.1 Resources and dependent resources

- List the main resource and everything it needs to work.
- **Owned**: a resource with no use outside this module. The module creates and destroys it.
- **Referenced**: a resource that is shared, holds data of its own, or belongs to another module. Take
  its ARN or ID as an input.
- Prefer the separate resource for a policy or attachment over an inline block when the provider
  recommends it, so Terraform detects drift. Never use both for the same thing.

## 8.2 Inputs and outputs (integration)

- Take what connects to the module as typed inputs, and check the format of every ARN and ID.
- Build the least-privilege policy from those inputs. The caller does not write it by hand.
- Use a map with stable keys for anything that can repeat. The key must be known at plan, so never use
  an ARN or ID as the key.
- **Never let `count` or `for_each` depend on whether an ARN or ID is null.** An ARN of something that is created in the same run is
  unknown at plan, and the plan fails. Take an object such as `role = { arn = ... }`: the object is known, even if the ARN is not.
  **`try()` and `can()` are unknown too, as soon as one value inside is:** write `var.x == null ? {} : var.x.y`, and not
  `try(var.x.y, {})`. The gate runs each example with all IDs and ARNs unknown.
- **Taking a setting away must turn it off.** Where an argument of the provider is optional and computed, `null` or a missing
  block keeps what AWS has, and the plan shows nothing. Send the value that means off, such as `enabled = false`, `""` or `[]`. If there is
  none, say so under Lifecycle in the README.
- **What another resource uses must go last:** `create_before_destroy = true` on a policy, key, address or trust store. AWS refuses to
  delete what is still in use, and then every later apply fails too.
  Test it once in the complete example, with a key and a role from the same run.
- Outputs: file 04.

## 8.3 Security

### Encryption and access

- Encryption at rest and IAM: file 03 sections 3.3 and 3.4.
- Encryption in transit is always on. Refuse plain-text connections, and set the newest TLS policy that
  the service offers as the default.
- **Nothing is public by default.** Public access is a separate, clearly named input, only where the service supports it. No other
  forced logic: the caller may turn it on. When a module is finished, list its public settings to the owner of the repository and ask.
  This is for services that can be private or public, such as S3. A service that is public by nature, such as Amplify Hosting, gets no
  extra switch: the README says that it is public.
- Security groups open no ports by default. Never default to `0.0.0.0/0` or `::/0`.
- A resource policy that lets an AWS service in always limits it by source account or source ARN.
- All logs are off by default and keep 3 days by default. The one exception: VPC flow logs are on by default.
  Logs that AWS always writes cannot be off.

### Secrets

- Never put a secret in a plain variable, a `default`, a tag, `user_data`, an environment variable or
  state.
- Take only the ARN of a secret that the caller owns, and an optional version. Do not let AWS create one in the account.
- If a value must pass through, use an `ephemeral` input with the `_wo` argument, plus a `_wo_version`
  number that the caller raises to rotate it.
- Never read a secret with a normal `data` source, because that saves it in state. Use an `ephemeral`
  resource.
- If the provider can only store the secret in state, leave the feature out.
- **A module never creates a secret in Secrets Manager.** Where it needs one, it takes the ARN as an input, from the output of
  `security/secrets-manager`, and gives its role the right to read only this ARN.

## 8.4 High availability

- Input and default: file 03 section 3.5.
- **Off unless somebody asks for it**, in every environment, also in prod: one copy of each resource, no standby, the smallest size.
- Require subnets in at least two Availability Zones when the service spreads across them. Subnets are free, and AWS often requires them,
  so they stay also with one copy.
- For a Regional service, say in the README what the recovery path is.
- Health checks are inputs, with the defaults AWS recommends.

## 8.5 Backup and recovery

- What is on by default: file 03 sections 3.2 and 3.8.
- The README says how to restore. Restoring usually creates a new resource, so say what the caller must
  repoint.

## 8.6 Resilience

- Set safe defaults for timeouts, retries and limits.
- The README lists what can fail, how you notice it and what to do.
- It also lists the AWS quotas a caller could reach, with a link, and says which can be raised.

## 8.7 Official AWS reference

Link the AWS page behind each decision that is not obvious. Sources and their order: file 09.

## 8.8 File layout

| File | Holds |
| --- | --- |
| `versions.tf` | `terraform` block, providers and aliases |
| `variables.tf` | Every `variable` |
| `outputs.tf` | Every `output` |
| `data.tf` | Every `data` source, including the KMS key check (file 03 section 3.3) |
| `locals.tf` | Every `locals` block |
| `<family>.tf` | The main resource, named after the service, such as `kms.tf` |
| `<concern>.tf` | Each other group of resources, such as `alarms.tf`, `iam.tf` or `replicas.tf` |

- No `main.tf` in a module. Examples do use `main.tf`.
- No empty files, and no comments (file 13 section 13.0).

## 8.9 Plan-time validation

- Every wrong input fails at plan with a clear message. Do not leave it for AWS to reject.
- Check combinations too, when one input limits another.
- The message gives the value received and the values allowed.
- List allowed combinations once, in the module README, with a link to the AWS page.
- Do not check account quotas: the module cannot see them. List them in the README.
- Every validation has a test with `expect_failures`.

Which kind of check to use: file 13 section 13.3.

## 8.10 Cost

- The default is the smallest setup that is still secure and recoverable.
- Anything that adds a fixed charge while idle, such as provisioned capacity or an extra copy, is off by
  default or named in the README.
- Give data that grows, such as logs, versions and backups, a retention period or lifecycle rule.

### One for many, or one each

Ask this for each paid resource, before you decide where it goes:

| The resource | Where it goes | Example |
| --- | --- | --- |
| Is the same AWS resource with another setting | An input | `limitless` in `database/rds/aurora` |
| Always serves exactly one thing | Its own module, turned on by an input there | `proxy` in `database/rds/aurora` calls `database/rds/proxy` |
| Can serve many things | Its own module, which takes a map of them. No input elsewhere, or each call would pay for one | `tables` in `database/dax` |
| Is another service that only sounds similar | Its own module | `database/dsql` and `database/rds/aurora` |

If one can serve many and has a fixed price, the README has a part "One for many, or one each?", and the [module guide](../aws-module-guide.md#what-to-create-only-once) lists it under
"What to create only once". It says what the sharing apps have in common: load, rights, restore and upgrades.

### Free and paid plans

Some services come in plans, tiers or editions, such as the free and the Essentials plan of Security Hub.

- **The default is the free plan**, or the cheapest one if none is free. Take a higher one only if the cheap one breaks
  a mandatory rule of file 03, and say why in the README.
- **One input chooses the plan**, named `plan`, or the name that AWS uses, such as `tier` or `edition`. A paid plan
  is always a visible choice in the caller's code.
- **Always send the plan to AWS**, also the default one. When it is left out, AWS sometimes picks the paid plan: read
  the default in the API reference (file 09).
- **An input that needs a higher plan fails at plan** on a lower one. The message names the input, the plan that it
  needs, and that it is paid. Never ignore the input, and never move to the paid plan by itself.
- A higher plan only allows its features. Each one keeps its own input and stays off until the caller sets it, unless
  AWS turns it on with the plan. The README says which.
- **Going back must work:** removing the plan and its inputs in one change returns to the free plan. The README says
  what stops and what is lost.
- If the provider cannot set the plan, use `aws_cloudcontrolapi_resource` when AWS has a CloudFormation type that can.
  If that is not possible either, list it under "What this module cannot set" with the plan that the caller gets.

The README shows what each plan allows: file 11. [`security/security-hub`](../../modules/aws/security/security-hub/README.md#plans)
is an example.

## 8.11 Changes after the first apply

- The README lists each input that replaces a resource, loses data or causes downtime.
- Where the provider can apply a change now or in the maintenance window, the window is the default.
- Setting an optional feature on and later off must work without a manual step. If it cannot, say so.

## 8.12 Accounts, partitions and Regions

- Never hardcode an account ID, Region or partition. Read them from data sources, so the module also works
  in the China and GovCloud partitions.
- Some features are missing in some Regions. Say so in the README.
- A setting that applies to a whole account or Region belongs in its own module, never as a side effect.
- If AWS lets another account use the resource, the module has an input for it. It is off by default, and the
  caller names each account, principal or organization. An input for organizations takes several:
  `organization_ids`, or `organization_id` in each entry of a map.
- **Both sides have a module.** When the other account must accept, connect or send something, the README names the
  module and the input for it there. Plain resources are only for what no module can do.
- **Two calls in two Regions of one account must not collide.** IAM, CloudFront and a few others are global, so a role
  that a module makes has the Region in its name. The gate checks it.
- If AWS can copy the resource to another Region, the module has an input for it, off by default. File 06 says how
  to pass the Region.
- The README says how the module works across accounts and Regions: file 11.
