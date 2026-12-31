# Many accounts and Regions blueprint

**One company, five AWS accounts, two Regions, and everything works together.** The shop has customers in Europe and America. dev and prod are apart, networks
are shared, and nobody who breaks into one account can delete the logs and backups. 14 modules exist only for connections like these, and all of them have a job here.

> **For one account and one Region you need nothing of this.** Take [`web-app`](../web-app/README.md) or [`online-shop`](../online-shop/README.md): all environments may live side by side
> in one account. Take this blueprint when several teams or accounts must share something, or when one Region is not enough.

## The four cases

| Case | In this company | Where to look | Modules |
| --- | --- | --- | --- |
| **Same account, same Region** | The shop and the back office are two networks in prod. Only these two meet | [`office`](stacks/office/main.tf) | `vpc-peering` |
| **Same account, two Regions** | prod runs in Europe and America with the same data. Customers reach the nearest one | [`data`](stacks/data/main.tf), [`database`](stacks/database/main.tf), [`entrance`](stacks/entrance/main.tf) | `kms` with a copy, `dynamodb` and `aurora` in two Regions, `s3/multi-region-access-point`, `global-accelerator` |
| **Several accounts, same Region** | dev and prod use the hub, addresses, names, images and an app of the network account. **They never see each other** | [`hub`](stacks/hub/main.tf), [`services`](stacks/services/main.tf), [`base`](stacks/base/main.tf) | `transit-gateway/hub`, `vpc-attachment`, `ipam`, `ram`, `route53/profile`, `vpc-lattice`, `ecr` |
| **Several accounts, two Regions** | Two hubs are connected, and the security account gets logs and copies of backups from everywhere | [`hub`](stacks/hub/main.tf), [`watch`](stacks/watch/main.tf), [`central`](stacks/central/main.tf) | hub with `peerings`, `backup`, `cross-account-observability`, `security-lake`, `cloudtrail` |

One more door leads **outside**: a partner company with its own AWS account reaches the shop over [`vpc-endpoint-service`](../../modules/aws/network/vpc-endpoint-service/README.md), and sees nothing else.

```mermaid
flowchart TB
  subgraph company[company account]
    org["organization, identity-center"]
    trail[cloudtrail]
  end
  subgraph network[network account]
    hub1["hub, Europe"] <-->|peering| hub2["hub, America"]
    ipam["ipam: who uses which addresses"]
    shared["DNS, private ways to AWS, images, check of addresses"]
  end
  subgraph security[security account]
    archive[("trail, security-lake")]
    vaults[("backup copies, both Regions")]
    look[look at all metrics and logs]
  end
  subgraph dev[dev account]
    devshop[shop]
  end
  subgraph prod[prod account]
    office[back office] <-->|vpc-peering| shop1["shop, Europe"]
    shop1 <-->|same data| shop2["shop, America"]
    entrance[global-accelerator] --> shop1 & shop2
  end
  customers((Customers)) --> entrance
  partner((Partner company)) -->|PrivateLink| shop1
  devshop --> hub1
  shop1 --> hub1
  shop2 --> hub2
  hub1 --> shared
  trail --> archive
  dev & prod -.->|logs, backups| security
  org -.->|makes| network & security & dev & prod
```

## The places

Here a folder in `envs/` is a **place**: one account in one Region. Its `env.hcl` says in `layers` what this place has.

| Folder | Account | Region | Layers |
| --- | --- | --- | --- |
| [`company`](envs/company/env.hcl) | company | Europe | `organization`, `central` |
| [`network`](envs/network/env.hcl) | network | Europe, and the hub, DNS and images of America | `hub`, `services`, `names` |
| [`security`](envs/security/env.hcl) | security | Europe, and the vault of America | `watch` |
| [`dev`](envs/dev/env.hcl) | dev | Europe | `base`, `data`, `database`, `app` |
| [`prod`](envs/prod/env.hcl) | prod | Europe | `base`, `office`, `data`, `database`, `app`, `entrance` |
| [`prod-us-east-1`](envs/prod-us-east-1/env.hcl) | prod | America | `base`, `database`, `app` |

**How a value crosses accounts:** a layer names the folder that it reads, such as `config_path = "${local.root}/envs/network/hub"` in [`layers/base.hcl`](layers/base.hcl). Terragrunt
takes the role of that folder, reads its outputs, and goes on with your own.

**One state for two Regions, or two?** Both are here on purpose:

| | One state with a second provider | One state for each Region |
| --- | --- | --- |
| Here | `hub`, `services`, `watch`, `data` | `base`, `database`, `app` |
| Take it when | The two parts need each other, such as two buckets that copy to each other | Each part must be changed alone, also when the other Region is down |

## One login for all accounts

You log in to the company account. Each other `env.hcl` names a role in `deploy_role_arn`, and Terragrunt takes it by itself. AWS makes `OrganizationAccountAccessRole` with each new account.

**This role may do everything.** Later make a smaller one for the pipeline in each account, with [`account`](../account/README.md), and write it here.

## Start

You need: an AWS account that becomes the company account and has nothing else in it, one mail address for each new account, and the domain of the company.

1. **Make the project** with only the company account: `python3 blueprints/new.py many-accounts ../first --application shop --region eu-west-1 --second-region us-east-1 --accounts company=<ID>
   --version 4.0.0`. Set the mail addresses.
2. **Make the accounts:** `cd ../first/envs/company/organization && terragrunt apply --backend-bootstrap`. The output `account_ids` has the new IDs.
3. **Make the project again** in another folder, with the same values and all five IDs in `--accounts`. The state is the same, so nothing is made twice. Create the public zone of the
   domain in the network account, and set `parent_zone`.
4. A person does two things in the company account that Terraform cannot: turn on IAM Identity Center in the console, and
   `aws securitylake register-data-lake-delegated-administrator --account-id <security account>`.
5. Apply `security/watch`, `company/central`, `network/hub` and `network/services`, in this order. The first one in each account needs `--backend-bootstrap`.
6. Apply `dev/base`, `prod/base`, `prod-us-east-1/base` and `prod/office`. The networks now ask the hub to let them in.
7. **Connect them:** set `members_ready = true` in each `env.hcl` that has it. Apply `network/hub` first, then `network/services` and the three `base`.
   **Do not go on before this works:** the names of AWS already lead to the shared endpoints, so without the hub no image and no secret is found.
8. Apply `network/names`. From now on the domains of dev and prod work.
9. Push the image of the shop to `shop/web` in the network account. AWS copies it to the second Region.
10. dev: apply `data`, fill the secrets `database` and `app`, then `database` and `app`.
11. prod: apply `prod/data` and fill the secrets. Then `prod/database` **twice**, because AWS gives the common address of both databases only after the first time. Then
    `prod-us-east-1/database`, `prod/app`, `prod-us-east-1/app` and `prod/entrance`.
12. Set `people_ready = true` and `lake_ready = true`, and apply `company/organization` and `security/watch`.

In each new database run once: `CREATE USER shop; GRANT rds_iam TO shop;` and give it rights on your tables.

**This blueprint has no programs.** Your team writes and releases them:

| Program | Where it runs | What it does |
| --- | --- | --- |
| The shop | ECS in `app`, from the image `shop/web` | Listens on the port in `project.hcl` |
| Back office | The server in [`office`](stacks/office/main.tf). Start it with `user_data`, or with an image of your own | Takes orders of the shop on `office_port` |
| Check of addresses | The function `check_address` in [`services`](stacks/services/main.tf) | Answers calls of all accounts over VPC Lattice. Until you release it, a starter fails on purpose |

## Which connection when?

| You want to | Take | Why |
| --- | --- | --- |
| Connect two networks, and it stays at two | `vpc-peering` | No price by the hour. Each new network needs a peering with every other one |
| Connect three or more networks or offices | `transit-gateway/hub` | One place decides who meets whom |
| Offer one app to other accounts | `vpc-lattice` | No network is connected. Each caller proves who it is |
| Offer one app to **another company** | `vpc-endpoint-service` | The same, with your yes for each caller, and no address can collide |
| Use AWS services without the internet | The endpoints in `services` | Paid once for all accounts of a Region |
| Never use an address twice | `ipam` | A network with a wrong range is refused before it is made |
| Let other accounts use something | `ram`, or the policy of the resource, such as for images | Most things of networks go through `ram` |

## When a Region fails

| Part | What happens |
| --- | --- |
| Customers | The accelerator sends them to the other Region by itself, in less than a minute |
| Carts, pictures, settings | Each Region has its own copy and goes on. The last seconds before the failure can be missing |
| Orders | Reading goes on. **Writing needs a decision by a person**, because the last orders can be lost: `aws rds failover-global-cluster --allow-data-loss ...`, see [Several Regions](../../modules/aws/database/rds/aurora/README.md#several-regions) |
| Check of addresses, back office, partner | Only in the first Region. The shop must go on without them |

To work on a Region, set `home_traffic = 0` or `second_traffic = 0` in `envs/prod/env.hcl`, apply `prod/entrance`, and wait until nobody is left.

## What costs money while nobody uses it

By the hour, the big ones first. Prices: [calculator](https://calculator.aws/).

- One small database in each Region of prod, and one in dev that pauses.
- The hubs: each connected network and the connection of both hubs, six in all.
- NAT gateways in four networks, shared private ways to AWS in one zone, load balancers, copies of the app, the accelerator, the shared app.
- `ipam` for each address in use, in all accounts. Security Lake and the shared logs by size.

**To save:** begin with `dev` and `prod` in one Region. Delete the folder `envs/prod-us-east-1` and the layer `entrance` everywhere, with its two settings in `envs/prod/env.hcl`. There set also
`two_regions = false`, `global_database = "none"` and `behind_accelerator = false`. Everything else stays as it is.

## High availability and speed

The two Regions are what this blueprint is for, so they stay. Inside a Region prod starts small: nothing of this is on until somebody
asks for it. All of it costs more.

| prod lacks by default | Turn it on |
| --- | --- |
| A second database instance in a Region: a failed one is down until AWS replaces it | `database.copies = 2` in `envs/prod` and `envs/prod-us-east-1` |
| A second copy of the shop in a Region | `service.min_copies = 2` or more, in both |
| A bigger copy | `service.vcpus` and `service.memory_mib`, in both |
| A NAT gateway in each zone | `network.nat_mode = "regional"`, in both |
| Shared private endpoints in more than one zone | `network.endpoint_zones = 2` or 3 in `envs/network` |

## Good to know

- **dev and prod can never reach each other.** The hub drops this traffic, also when somebody opens a security group.
- **The security account trusts nobody.** The others may only add trail files and backups. `lock` keeps each backup at least 7 days.
- **Rules for all accounts** are in `organization`: nobody leaves, nobody stops the trail, and only two Regions are open. They do not count in the company account itself, so nothing else lives there.
- **The partner** gives you the ID of its endpoint. Write it into `partner_endpoint_ids`, and only then it gets in.
- **In America the shop writes over the hubs into the database in Europe.** Each question to that database takes about a tenth of a second longer. Carts and pictures are written near by.
- After a failover the shop in Europe needs the right to log in to the database in America: put its `connect_policy_json` into `connect_policies_json` of `database`.
- **Policies written by hand:** the keys and the bucket of the security account name the organization, because modules cannot know who else is in the company.
- `trivy:ignore` in `base` and `office`: the shop is public, and apps may call every address on port 443.

## Take away what you do not need

| You have no | Do |
| --- | --- |
| Second Region | See "To save" above. The hub, DNS and vault there cost little, and are ready when you need them |
| Back office | Delete the layer `office` and its two settings, and the record `office` in `names` |
| Partner | `partner_account_ids = {}` |
| Shared app | The modules `check_address` and `shared_apps` in `services`, the endpoint in `base`, and its address in `app` |

A new account: add it in `organization`, `hub` (its table and who it meets) and `names`, and copy the folder `dev`.

## What is not here

- Settings that every account needs, and services such as GuardDuty: [`account`](../account/README.md), once for each of the five accounts. The rules here close `us-east-2`, so set `alert_regions = ["us-east-1", "us-west-2"]` there.
- One firewall for all traffic: [`central-firewall`](../central-firewall/README.md) goes in front of the hub.
- A move of the database to the other Region without a person: [`network/arc`](../../modules/aws/network/arc/README.md) with a Region switch plan.

Nothing of this has run in AWS yet. The check applies every layer of every place with mock answers, and gives each layer the rights of the layers before.
