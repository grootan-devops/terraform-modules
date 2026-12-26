# Account pattern

What every AWS account needs **once**, before the first app: settings that close what AWS leaves open, services that watch the account, a
zone for names, a registry for images, and roles for pipelines without keys. The platform team has this project; the projects of the apps
come after it.

```mermaid
flowchart LR
  subgraph settings[settings layer]
    s["account-settings/*: iam, s3, ec2, ssm, ecr, api-gateway, backup"]
    catalog["account-settings/data-catalog, only with data_lake"]
  end
  subgraph watch[watch layer]
    trail["security/cloudtrail"] --> history["storage/s3/standard"]
    config["security/config"] --> history
    guard["security/guardduty, inspector"] --> hub["security/security-hub"]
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

| You have | `patterns/new.py account ...` |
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

## What differs

Only what is in `env.hcl`: [dev](envs/dev/env.hcl), [prod](envs/prod/env.hcl). Images live in one account only, because the image that was
tested in uat is the one that runs in prod.

## What is not here

- Making the accounts, and rules for all of them: [`organization`](../../modules/aws/organization/README.md).
- Logins for people: [`security/iam/identity-center`](../../modules/aws/security/iam/identity-center/README.md).
- Services for every VPC, such as a transit gateway: [network modules](../../modules/aws/network/README.md).

Nothing of this has run in AWS yet. The gate applies all layers with mock answers.
