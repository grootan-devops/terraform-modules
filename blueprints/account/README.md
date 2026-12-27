# Account blueprint

What every AWS account needs **once**, before the first app: settings that close what AWS leaves open, services that watch the account, a
zone for names, a registry for images, and roles for pipelines without keys. The platform team has this project; the projects of the apps
come after it.

```mermaid
flowchart LR
  subgraph settings[settings layer]
    s["account-settings/*: iam, s3, ec2, ssm, ecr, api-gateway, backup"]
    catalog["account-settings/data-catalog, only with data_lake"]
    uses["only with uses: resource-explorer, resilience, ses, cloudwatch, bedrock"]
  end
  subgraph watch[watch layer]
    trail["security/cloudtrail"] --> history["storage/s3/standard"]
    config["security/config"] --> history
    guard["security/guardduty, inspector, detective, macie"] --> hub["security/security-hub"]
    guard -->|findings| topic["integration/sns"] --> people((Security mailbox))
  end
  subgraph shared[shared layer]
    zone["network/route53/zone"]
    images["compute/ecr"]
    roles["security/iam/role for pipelines"]
  end
  shared --> apps[Projects of the apps]
```

**A folder in `envs/` is an account and a Region here, not an environment of an app.** With one account for everything you have one folder:
`envs/prod`, which `new.py` makes by default. All your environments then live in this account.

| You have | `blueprints/new.py account ...` |
| --- | --- |
| One account, one Region | `--accounts 111122223333` |
| One account, two Regions | `--envs prod@eu-west-1,prod@us-east-1`. The second one gets `main_region = false`: what the whole account shares is made once |
| Two accounts, one for the lower environments | `--envs dev,prod --accounts dev=111122223333,prod=444455556666` |

## Start

1. Make the project with [`new.py`](../new.py), and set the values that it lists.
2. In `env.hcl` decide what watches the account. See the question below.
3. Set `pipelines`: which repository may do what. **`ReadOnlyAccess` can only plan.** A pipeline that applies needs more rights: give them
   to the environment `prod` of the repository alone, and let a person approve it there.
4. `cd envs/prod/settings && terragrunt apply --backend-bootstrap`. The option makes the bucket for the state, once for each account.
   **Before you apply in an account with apps, look for buckets that are public today:** see
   [`account-settings/s3`](../../modules/aws/account-settings/s3/README.md).
5. `cd ../watch && terragrunt apply`, and click the link in the mail.
6. `cd ../shared && terragrunt apply`. Give `name_servers` to whoever owns the parent domain, and `hosted_zone` to the projects of the
   apps.

## Which accounts are watched?

These services watch a **whole account and know no dev or prod**. So the question is for each account, not for each environment:

| Service | Leave it out when |
| --- | --- |
| `cloudtrail` | The organization has a trail for all accounts. A second one is paid again |
| `config` | The organization records for this account. In the account of dev `record_changes_every = "day"` is cheaper |
| `guardduty`, `inspector`, `security-hub` | The security account runs them for all accounts |

**If dev and prod share one account, dev cannot be left out.** To treat it in another way, give it its own account. With several accounts
watch the one of dev as well: many attacks start there, and the price follows the use, which is low in dev.

Two more are a choice, because they cost more and only help when somebody looks at them:

| Word in `watch` | What it does |
| --- | --- |
| `detective` | Shows what happened before and after a finding of GuardDuty: who, from where, and what else |
| `macie` | Looks once a week into a tenth of each bucket with the tag `PersonalData = "yes"`, and tells when it finds names, card numbers or passwords |

## What do your projects use?

Some services have settings that exist once for an account and Region. Name in `uses` of `project.hcl` what your projects use:

| Word | What it turns on | Price |
| --- | --- | --- |
| `inventory` | One search over all resources, in the console and with the AWS CLI | None |
| `zone-shifts` | An event when AWS moves traffic out of a broken zone, for `network/arc` | None |
| `mail` | The list of dead addresses, so that nobody writes to them twice | None |
| `traces` | Traces of functions and workflows in CloudWatch, with a search over all of them | By size, in place of X-Ray |
| `ai` | A log of each call of a model in Bedrock: who, which model, question and answer. **They can hold personal data**, so they stay 7 days | By size |

`data_lake = true` sets up the catalog for tables in S3. With `lake_admin_arns` in `env.hcl` **Lake Formation decides who sees which table and column, and every job then
needs a grant**: turn it on before the first lake, as [`online-shop`](../online-shop/README.md) needs it. Jobs of Glue may then read whole tables that they have a grant for. `lake_key_arns` has the key of each lake.

## What differs

Only what is in `env.hcl`: [dev](envs/dev/env.hcl), [prod](envs/prod/env.hcl). Images live in one account only, because the image that was
tested in uat is the one that runs in prod.

## What is not here

- Making the accounts, and rules for all of them: [`organization`](../../modules/aws/organization/README.md).
- Logins for people: [`security/iam/identity-center`](../../modules/aws/security/iam/identity-center/README.md).
- Services for every VPC, such as a transit gateway: [network modules](../../modules/aws/network/README.md).

Nothing of this has run in AWS yet. The gate applies all layers with mock answers.
