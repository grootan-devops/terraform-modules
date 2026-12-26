# Online shop blueprint

**A whole company in AWS, from the first click to the tax office.** A shop sells outdoor gear on the internet. It has a team at home, and a
warehouse with its own network, its own DNS and one old program. 67 of our modules work together here (the database proxy comes with Aurora), and with
[`account`](../account/README.md) it is 88 of 125.

Use it in three ways: read how things connect, take single layers for your project, or start from all of it and take away what you do not need.

> **It is big, and it costs money by the hour.** For a normal shop take [`web-app`](../web-app/README.md), and copy single layers from here. What to
> take away first is in [What costs money](#what-costs-money-while-nobody-uses-it).

## What happens

| # | Story | Modules |
| --- | --- | --- |
| 1 | **Look and search:** a customer types "blue rucksack" and also sees similar products. Clicks are recorded | `cloudfront`, `waf`, `eks`, `opensearch/serverless`, `s3/vector`, `kinesis` |
| 2 | **Ask:** the assistant answers "Is it waterproof?" from the manuals, and "Where is my order?" with a tool | `ai/bedrock`, `knowledge-base`, `agentcore/agent`, `agentcore/gateway` |
| 3 | **Buy:** the customer logs in and pays, and sees only the own orders. The payment company reports back over an API | `cognito`, `verified-permissions`, `aurora`, `elasticache`, `api-gateway/http` |
| 4 | **React:** one event, `OrderPaid`. A function mails the invoice, and the screen of the customer changes by itself | `event-bus`, `sqs`, `lambda`, `ses/sending`, `appsync/events` |
| 5 | **Pack:** scanners in the warehouse open a private name over the VPN. The old label program runs on a server | `vpn`, `route53/resolver`, `ec2`, `ssm/patching`, `efs` |
| 6 | **Stock:** every hour a function asks the warehouse. Few pieces left: purchasing gets a mail | `scheduler`, `dynamodb`, `eventbridge/pipe`, `sns` |
| 7 | **Return:** a workflow waits until the warehouse has the parcel, then pays back | `step-functions` |
| 8 | **Suppliers** send price lists over an API, with a login, a key and a limit. The search has the new price seconds later | `api-gateway/rest`, `sqs`, `opensearch/ingestion` |
| 9 | **Understand:** every night orders and clicks become tables. Analysts see no names. Finance has its own reports, and the tax file comes once a month | `firehose`, `glue`, `pipeline`, `s3/table`, `athena`, `lake-formation`, `redshift`, `batch` |
| 10 | **Come back:** the best sellers of yesterday are on the home page | `lambda`, `dynamodb` |
| 11 | **Survive:** all is backed up, and a broken zone is left by itself. **Only CloudFront, the two APIs, the live channel, the login and the VPN are on the internet** | `backup`, `arc`, `resilience-hub`, `website-monitoring` |

```mermaid
flowchart LR
  customer((Customer)) --> cdn["cloudfront, waf"] -->|private| lb[load-balancer] --> eks["eks: shop, search"]
  eks --> aurora[(aurora)] & cache[(elasticache)] & search[("opensearch, s3/vector")]
  eks --> agent["agentcore: assistant"] --> manuals["knowledge-base"]
  payment((Payment company)) --> http[api-gateway/http] --> pay["lambda: payment"]
  eks & pay --> bus[event-bus]
  bus -->|OrderPaid| sqs --> invoice["lambda: invoice"] --> mail["ses, appsync/events"]
  bus --> firehose
  eks -->|clicks| kinesis --> firehose --> landing[(s3)] --> night["pipeline: glue, athena, lambda"] --> best[(dynamodb)] --> eks
  night --> lake[(s3/table)] --> people["athena, redshift"]
  supplier((Supplier)) --> rest[api-gateway/rest] --> prices["sqs, lambda: prices"] --> products[(dynamodb)] --> search
  warehouse((Warehouse)) -->|"vpn, resolver"| lb
  stock["lambda: stock"] -->|"resolver, vpn"| warehouse
  team((Team)) -->|client-vpn| eks
```

## The layers

Each layer has its own KMS key and its own state, and needs only layers above it. **One layer is one ability:** without it the others go on.

| Layer | What is in it | Needs |
| --- | --- | --- |
| [`network`](stacks/network/main.tf) | VPC, private ways to AWS, the topic for alarms, and **all security groups: one list says who may talk to whom** | - |
| [`dns`](stacks/dns/main.tf) | Private zone, names in both directions between AWS and the warehouse, and a filter for bad names | `network` |
| [`access`](stacks/access/main.tf) | Empty secrets that a person fills, the VPN to the warehouse, the VPN for the team | `network` |
| [`data`](stacks/data/main.tf) | Aurora, cache, tables, buckets, the lake, files, streams, event bus, mail, login, rights, backup | `access` |
| [`search`](stacks/search/main.tf) | OpenSearch, vectors for similar products, and the way that brings each change of a product there | `data` |
| [`functions`](stacks/functions/main.tf) | Five functions, schedules, the return workflow, the live channel, the tax export | `data` |
| [`api`](stacks/api/main.tf) | API for the phone app and the payment company, API for suppliers, web firewall | `functions` |
| [`assistant`](stacks/assistant/main.tf) | Model with guardrail, manuals, tools, agent | `functions` |
| [`reports`](stacks/reports/main.tf) | Spark jobs, the nightly pipeline, best sellers, rights on tables and columns, the data warehouse | `data` |
| [`platform`](stacks/platform/main.tf) | Kubernetes, load balancer, CloudFront, web firewall, switches, settings, logs | `dns`, `search`, `functions`, `assistant` |
| [`servers`](stacks/servers/main.tf) | The label server and its care. Empty without a warehouse | `dns`, `data` |
| [`monitoring`](stacks/monitoring/main.tf) | Dashboard, "the shop is down", checks from outside, weak points | `platform` |

## Start

You need: a domain in Route 53, a company login that speaks SAML, an image of your shop for ARM processors in ECR, and access to the model in Bedrock.

1. **The account**, once: the project [`account`](../account/README.md) with `data_lake = true` and `uses` with `inventory`, `mail`, `traces`, `zone-shifts` and `ai`
   in `project.hcl`. In `env.hcl` name the role that runs Terraform in `lake_admin_arns`, and add `macie` and `detective` to `watch` if you want them.
2. **The project:** make it with [`new.py`](../new.py), and set the values that it lists. Replace `code/company-login.xml` with the file of your company login.
3. `cd envs/dev/network && terragrunt apply --backend-bootstrap`. The option makes the bucket for the state, once for each account. Click the link in the mail,
   if there is an `alarm_email`. Then `cd ../access && terragrunt apply`.
4. **Fill the secrets** that `access` made. They are in the output `secret_arns`, and the description of each one says what belongs in it.
5. `cd ../data && terragrunt apply`. Add its output `key_arn` to `lake_key_arns` in the project `account`, and apply that one again.
   Then run [`code/database.sql`](code/database.sql) once in the query editor of RDS.
6. `terragrunt apply` in the other layers, in this order: `dns`, `search`, `functions`, `assistant`, `api`, `reports`, `platform`, `servers`, `monitoring`.
7. **Release your code:** see [the next part](#the-code).
8. **Turn on the second steps** in `env.hcl`, each when it is ready, and apply all layers again in the same order:

   | Setting | Ready when |
   | --- | --- |
   | `code_released` | The functions, the jobs and the label program are released |
   | `mail_ready` | AWS verified the domain and [let you write to real addresses](../../modules/aws/integration/ses/sending/README.md#leave-the-sandbox) |
   | `connect_warehouse` | The secret `warehouse` has the two keys of the VPN, and the people there know about it. They enter the same keys in their device, and the output `inbound_addresses` of `dns` in their DNS server |

9. **Load the first products** into the table `products`, and the pictures and manuals into their buckets.

## The code

[`code/`](code) is small, so that the example is real. The shop itself is your app.

| Folder | What | Goes to |
| --- | --- | --- |
| `functions/` | `invoice`, `payment`, `order_status`, `stock`, `prices`, `best_sellers`, and what they share in `common` | `build.sh` packs each one into `dist/`. Then [release it](../../modules/aws/compute/lambda/README.md#who-releases-the-code). With `pipeline_role_arns` your pipeline has a role for exactly that |
| `glue/` | The two Spark jobs | `s3://<files bucket>/code/glue/` |
| `servers/labels.py` | Stand-in for the old label program | `s3://<files bucket>/code/servers/` |
| `canaries/` | Opens the home page every five minutes | `dist/home.zip` to `s3://<files bucket>/code/canaries/` |
| `tax_export/` | Container for the monthly file | An image in ECR: `tax_export_image` in `env.hcl` |
| `manuals/` | Two short manuals to try the assistant | The output `manuals_bucket` of `assistant` |
| `kubernetes/` | [`shop.yaml`](code/kubernetes/shop.yaml) for your app, and [what the cluster needs once](code/kubernetes/controllers.md) | `kubectl`, over the VPN |

The values for `shop.yaml` are outputs: `SETTINGS_PATH` is `settings_path` and `TARGET_GROUP_ARN` is `load_balancer.shop_target_group_arn` of `platform`,
`SEARCH_ENDPOINT` and `VECTORS_BUCKET` are in `search` of `search`, and `LABELS_VOLUME` is `<id>::<access_point_id>` of `labels` of `data`.

What your app does:

| It must | How |
| --- | --- |
| Know the addresses | Read all parameters below `SETTINGS_PATH` when it starts. No address is in an image or in the files for Kubernetes |
| Answer `GET /health` | On port 8080. Both are in `project.hcl` |
| Log in to the database and the cache | As `shop`, with a token of IAM |
| Send what happens | To the event bus, with `type` in `detail`: `OrderPlaced`. The payment function sends `OrderPaid` and `OrderRefunded`. The fields are in [`payment`](code/functions/payment/lambda_function.py) |
| Send clicks | To the stream: `click_id`, `session_id`, `product_id`, `time` |
| Count orders | The metric `OrdersPlaced` in the namespace `Shop`, with the dimension `Environment`. An alarm rings when nobody orders any more |
| Take back a parcel | Read order and token from `returns-queue`. When the warehouse scans the parcel on `/warehouse`, send the token back with `SendTaskSuccess` |

## Take away what you do not need

**First the layers on which nothing depends:** `api`, `reports`, `servers` and `monitoring`. Delete the folder in `stacks/` and in each environment, the
file in `layers/`, and their settings in `project.hcl` and `env.hcl`.

**Turned off, or gone?** A switch is enough for a while. If you never need a part, take it out everywhere:

| You have no | Turned off | Gone |
| --- | --- | --- |
| Warehouse | `warehouse = null` in `project.hcl` | The layer `servers`. In `network` the groups `servers` and `files` with their rules, in `dns` both endpoints and the rule, in `access` the VPN and two secrets, in `data` the files `labels`, in `platform` the add-on `efs`, `labels-url` and the rule `warehouse`. In `monitoring` the probes. In `code/` `servers/` and the volume in `shop.yaml` |
| Assistant | The switch `assistant` stays off. While nobody asks, it costs nearly nothing | The layer `assistant`. In `platform.hcl` its dependency and input, in `platform` the variable, the setting and the policy. In `project.hcl` `system_prompt` and the switch, in `env.hcl` `model` and `assistant_limits`. In `code/` `manuals/`, and the second caller of `order_status` |
| Search | - | The layer `search`, and the same places in `platform`, with its entry in `apps`. In `code/` its pods in `shop.yaml` |
| VPN for the team | `team_vpn = false` in `env.hcl`. People then reach the network with Session Manager over a server of the cluster | In `access` the three modules of it, in `network` the group `team`, and `code/company-login.xml` |

- **The load balancer keeps the rule `only-warehouse`** until your app has no path `/warehouse` any more. Without the rule everybody on the internet could confirm a parcel.
- **Without a warehouse nobody tells how many pieces are left.** `sample_stock = true` writes invented numbers, only to try the shop. In prod let the function `stock` ask your own system.
- The check `python3 <terraform-modules>/tests/verify_blueprints.py --project .` finds variables, settings and invented outputs that nobody uses, and wires that lead to nothing. **It does not find** a
  security group, an output, a file system or code that nobody needs: search for those by name.

**Or take another part in its place:**

| Here | Also possible | When |
| --- | --- | --- |
| `eks` | [`compute/ecs`](../../modules/aws/compute/ecs/README.md), as in [`web-app`](../web-app/README.md) | Nobody in the team knows Kubernetes. Simpler and cheaper |
| `aurora` | [`rds/instance`](../../modules/aws/database/rds/instance/README.md) | A small database with a steady load |
| `elasticache` | [`memorydb`](../../modules/aws/database/memorydb/README.md) | It is the only place of the data |
| `opensearch/serverless` | [`opensearch/domain`](../../modules/aws/analytics/opensearch/domain/README.md) | A steady load all day |
| `api-gateway/http` | [`appsync/graphql`](../../modules/aws/integration/appsync/graphql/README.md) | The phone app wants to choose its fields |
| `efs` | [`s3/files`](../../modules/aws/storage/s3/files/README.md) | The files are in S3 anyway |

## What grows by itself

| What | When | Limit in `env.hcl` |
| --- | --- | --- |
| Pods, then servers | CPU above 60 percent, then pods without room | `nodes.max`, and `maxReplicas` in `shop.yaml` |
| Database, cache, search, data warehouse | Load | `database.max_capacity`, `cache`, `search.max_units`, `finance.max_capacity` |
| Functions | Messages in the queue | `functions.max_copies` |
| Tables, stream, event bus | Requests | `table_limits` |

## What differs

Only what is in `env.hcl`: [dev](envs/dev/env.hcl), [uat](envs/uat/env.hcl), [preprod](envs/preprod/env.hcl), [prod](envs/prod/env.hcl). dev has two zones, spare servers, one NAT gateway, a
database that pauses, no VPN for the team, no data warehouse, and no alarms. prod has three zones, a proxy and copies of the database, ways to AWS inside the network, and checks from outside.

**The same everywhere:** encryption with your keys, private networks, the three filters (web firewall, names, security groups), login and rights for each
request, HTTPS, and logs.

## What costs money while nobody uses it

By the hour, the big ones first. Look up the prices of your Region in the [calculator](https://calculator.aws/).

| What | To save |
| --- | --- |
| Servers of the cluster, and the cluster itself | `spot = true`, a smaller `nodes.min`. Or ECS |
| Aurora instances that do not pause, and the proxy | `min_capacity = 0`, `proxy = false` |
| Units of the search, and the way that follows each change | `always_ready = false`, `follow_changes = false`: the products then come into the search with a script of yours |
| VPN for the team, for each zone | `team_vpn = false` |
| NAT gateways, private ways to AWS (`private_endpoints`), the load balancer | `nat_mode = "single_zone"`, `private_endpoints = []` |
| The warehouse: VPN, four or six addresses for DNS, the label server | `connect_warehouse = false` |
| Resilience Hub, the website check, the monitor for the internet | `check_resilience = false`, `alarms = false` |

13 keys and the alarms cost by the month. All else is paid by use.

## Good to know

- After the first start `terragrunt run --all plan` in `envs/dev` shows what changes in all layers. **`run --all apply` asks nobody before it changes something:** add
  `--no-auto-approve`, or apply one layer after the other.
- **Policies written by hand** are only where no module has one: the pods of the load balancer controller enter only our target group, the shop asks only our store of
  rights, the token of a return, one model for the search, and the folder of the label program.
- **Security groups let apps talk to every address on port 443** (`trivy:ignore` `AWS-0104` in `network`), for partners and AWS. The filter for names stops the bad ones.
- **Lake Formation decides who sees a table**, also for jobs: a new job needs a grant in `reports`. `personal_columns` in `project.hcl` is what analysts do not see.
- **The assistant asks for the postcode** before it says where an order is, because a model must never decide who may see something.
- `lose-a-zone` in `monitoring` takes one zone away for 30 minutes. **Only a person starts it.** It ends by itself when customers feel it.
- The VPN needs one free address range: `network.cidr_block`, `team_cidr_block` and the warehouse must not overlap.

## Try it with the skill

Ask [`aws-ai-skill`](../../aws-ai-skill/README.md) in this project:

- "We have no warehouse any more."
- "We need no assistant."
- "Add a second warehouse in Spain."
- "Why can the shop not find `erp.warehouse.example.net`?"
- "What may the invoice function do?"

## What is not here

- **A second Region or a second account.** All parts are ready for it: see
  [one account or several](../../docs/terragrunt.md#one-account-or-several-one-region-or-several).
- The app of the shop, and the pipeline that releases all code.
- What nobody in this story needs, such as [`network/transit-gateway`](../../modules/aws/network/transit-gateway/hub/README.md) for many networks. The
  [module index](../../modules/aws/README.md) has all modules.

Nothing of this has run in AWS yet. The check applies every layer of every environment with mock answers, and gives each layer the rights of the layers before.
