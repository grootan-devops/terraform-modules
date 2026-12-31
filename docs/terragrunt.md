# Terragrunt architecture

How a project splits its infrastructure, so that an environment is one small file and a change in one part cannot reach another.
[`blueprints/`](../blueprints/README.md) has complete projects with this layout, and `blueprints/new.py` makes one for you. Do not start from nothing.

```text
infra-live/
├── project.hcl            # What all environments share: the application, and what belongs to the code
├── root.hcl               # Remote state and providers, the same for every layer
├── stacks/                # Terraform: what is built. One folder for each layer
│   ├── network/           # VPC, security groups, alarm topic. This is web-app: other blueprints have other layers
│   ├── secrets/           # Secrets without values
│   ├── data/              # Database, buckets, and their key
│   └── app/               # Load balancer, WAF, containers, DNS name
├── layers/                # How the layers are wired: outputs of one are inputs of the next
│   └── <layer>.hcl
└── envs/
    ├── dev/
    │   ├── env.hcl        # Every value that differs from the other environments
    │   └── <layer>/terragrunt.hcl   # The same two lines everywhere: root.hcl and layers/<layer>.hcl
    ├── uat/
    ├── preprod/
    └── prod/
```

## Why this way

- **One state for each layer of each environment**, such as `shop/envs/dev/app/terraform.tfstate`. A release of the app never plans the database.
- **`env.hcl` is the only file to compare.** `diff envs/dev/env.hcl envs/prod/env.hcl` shows everything that differs. All of them have the
  same settings in the same order, and none of them is about security: that is the same everywhere.
- **Secrets are a layer of their own**, because somebody must store the values before the database can be made.
- **What serves the whole account is not here.** GuardDuty, Config, CloudTrail, Security Hub and `account-settings/*` are a project of
  the platform team, once for each account and Region: the blueprint [`account`](../blueprints/account/README.md). See [layers of a project](module-standard/01-layers.md#layers-of-a-project).

## State and accounts

```hcl
config = {
  bucket       = local.env.state_bucket
  key          = "${local.project.application}/${path_relative_to_include()}/terraform.tfstate"
  region       = local.env.state_region
  encrypt      = true
  use_lockfile = true
}
```

- `terragrunt apply --backend-bootstrap` makes the bucket at the first apply, with versions, encryption and no public access.
- **Each project has its own `application`.** Names and states start with it, so two projects with the same one would overwrite each other.
- `use_lockfile` locks in S3 itself. The DynamoDB table of older guides is not needed.
- `allowed_account_ids` in `root.hcl` stops a run with the credentials of another account.

## One account or several, one Region or several

`env.hcl` of each environment has its `account_id` and `region`, so every mix works:

| You want | `blueprints/new.py` |
| --- | --- |
| Everything in one account and one Region | `--envs dev,uat,prod --region eu-west-1 --accounts 111122223333` |
| One account, each environment in its own Region | `--envs dev@eu-west-1,prod@eu-central-1 --accounts 111122223333` |
| One environment in two Regions | `--envs dev,prod@eu-west-1,prod@us-east-1`. The second one gets the folder `envs/prod-us-east-1` and its own domain name |
| An account for each group of environments | `--accounts dev=111122223333,prod=444455556666` |
| Accounts and Regions **that work together**: a shared network, one place for logs and backups, the same data in two Regions | The blueprint [`many-accounts`](../blueprints/many-accounts/README.md), with `--second-region` |

The first four are separate copies: they share no network and no data.

**How you log in:**

| You have | Do |
| --- | --- |
| One account, or a profile for each | `AWS_PROFILE=shop-prod terragrunt apply`. Make the profiles once with `aws configure sso` |
| One login for several accounts | `deploy_role_arn = "arn:aws:iam::<account>:role/<role>"` in `env.hcl`. Terragrunt takes this role first, also to read outputs of a folder in another account. The role must trust your login |
| A pipeline | A role without keys: `pipelines` of the blueprint [`account`](../blueprints/account/README.md) |

Never write an access key into a file: it never expires, and the file is in Git.

**Names never collide**, because each one has the application, the environment and, for global things such as IAM roles, the Region in it. The
gate proves it: it puts all environments into one account and prod into two Regions, and compares all names.

**Several accounts are safer.** In one account a mistake, a limit or a leaked key of dev reaches prod, and services that watch the account
cannot leave dev out. Start with one when that is simpler: later you make the project again with another `--accounts`, and move the data.

## Sharing between environments

Lower environments may share a network, and so may preprod and prod. **Never lower with higher.** Then the network layer lives once, in
`shared/nonprod` or `shared/prod`, and the `config_path` of the other layers points there. Give each environment its own security groups,
roles and keys, and let no rule name a group of another environment.

## Without Terragrunt

The folders in `stacks/` are normal Terraform. For each layer of each environment make a folder with a `main.tf` that calls the stack, a
backend with its own `key`, and the providers of `root.hcl`. Pass the outputs of the layers before with `terraform_remote_state`.

The rules for sources, versions, state, providers and secrets are in [Consuming modules](consumption.md).

[Documentation index](../README.md#documentation)
