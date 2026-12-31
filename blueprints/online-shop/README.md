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
2. **The project:** make it with [`new.py`](../new.py), and set the values that it lists. `company_login` in `project.hcl` takes the SAML metadata of your company login.
3. `cd envs/dev/network && terragrunt apply --backend-bootstrap`. The option makes the bucket for the state, once for each account. Click the link in the mail,
   if there is an `alarm_email`. Then `cd ../access && terragrunt apply`.
4. **Fill the secrets** that `access` made. They are in the output `secret_arns`, and the description of each one says what belongs in it.
5. `cd ../data && terragrunt apply`. Add its output `key_arn` to `lake_key_arns` in the project `account`, and apply that one again.
   Then make the [database user](#your-code) once in the query editor of RDS.
6. `terragrunt apply` in the other layers, in this order: `dns`, `search`, `functions`, `assistant`, `api`, `reports`, `platform`, `servers`, `monitoring`.
7. **Release your code:** see [the next part](#your-code).
8. **Turn on the second steps** in `env.hcl`, each when it is ready, and apply all layers again in the same order:

   | Setting | Ready when |
   | --- | --- |
   | `code_released` | Your functions and jobs are released |
   | `mail_ready` | AWS verified the domain and [let you write to real addresses](../../modules/aws/integration/ses/sending/README.md#leave-the-sandbox) |
   | `connect_warehouse` | The secret `warehouse` has the two keys of the VPN, and the people there know about it. They enter the same keys in their device, and the output `inbound_addresses` of `dns` in their DNS server |

9. **Load the first products** into the table `products`, the pictures into their bucket, and the manuals into the output `manuals_bucket` of `assistant`.

## Your code

This blueprint has no programs, only what they run on. Your team writes and releases them: [functions](../../modules/aws/compute/lambda/README.md#who-releases-the-code), with a role for your
pipeline in `pipeline_role_arns`. Until then each function has a starter that fails on purpose.

| Program | It gets | It must |
| --- | --- | --- |
| Function `payment` | A message of the payment company over the API, and `{"action": "refund", "order": "<number>"}` from the workflow of the returns | **Check the signature with the key in `PAYMENT_SECRET_ARN` before it reads anything.** Change the order, then send `OrderPaid` or `OrderRefunded`. The same message may come twice |
| Function `invoice` | Messages of a queue, each with an event `OrderPaid` in `detail` | Write the invoice into `INVOICES_BUCKET`, mail a link to the shop and never to the bucket, tell the browser. Return `batchItemFailures`, so that one bad order does not stop the others |
| Function `order_status` | A call of the phone app with the token of the customer, or `order_id` and `postcode` from the assistant | **Ask Verified Permissions for the app, and compare the postcode for the assistant.** Give the same answer for "wrong" and "not found" |
| Function `stock` | A start by the schedule | Ask `STOCK_URL` with the login in `STOCK_SECRET_ARN`, and write `id`, `pieces` and `level` into `STOCK_TABLE`. `level` is `low` below `LOW_BELOW`, else `ok`: a change to `low` sends the mail |
| Function `prices` | Messages of a queue, each a list of `id` and `price` | Change the price in `PRODUCTS_TABLE`, and never add a product |
| Function `best_sellers` | A start at the end of the nightly pipeline | Read `gold.best_sellers` with Athena, and write the item `today` into `BEST_SELLERS_TABLE` |
| Spark jobs `bronze.py`, `silver.py` in `code/glue/` of the files bucket | `--landing` and `--quarantine` | Keep each record in `bronze.events` and `bronze.clicks`. Fill the tables `silver` of `project.hcl` with yesterday, and put wrong rows into quarantine. A second run makes no copies |
| Website check, `code/canaries/home.zip` in the files bucket | The address of the shop | Open the home page |
| Image `tax_export_image` | `EXPORT_BUCKET`, `EXPORT_PATH` | Write the paid orders of last month into one file |
| Label program, on the server `labels` | The folder `/labels` | Listen on `label_port` |

- **An event** has in `detail`: `type`, `order_id`, `customer_id`, `email`, `lines` (`product_id`, `name`, `pieces`, `price`), `total` and `day`.
- **The live channel** is `/orders/<ID of the customer>` at `LIVE_HOST`. Only roles of AWS publish, and each customer hears only the own channel.
- **The database:** run once as main user `CREATE USER shop; GRANT rds_iam TO shop;` and give it rights on your tables. All programs log in as `shop` with a token of IAM.

What the shop itself does:

| It must | How |
| --- | --- |
| Know the addresses | Read all parameters below the output `settings_path` of `platform` when it starts. No address is in an image or in the files for Kubernetes |
| Answer `GET /health` | On port 8080. Both are in `project.hcl` |
| Send what happens | To the event bus, with `type` in `detail`: `OrderPlaced` |
| Send clicks | To the stream: `click_id`, `session_id`, `product_id`, `time` |
| Count orders | The metric `OrdersPlaced` in the namespace `Shop`, with the dimension `Environment`. An alarm rings when nobody orders any more |
| Take back a parcel | Read order and token from `returns-queue`. When the warehouse scans the parcel on `/warehouse`, send the token back with `SendTaskSuccess` |

**In Kubernetes**, all in the namespace `shop`:

- The service account `shop` for the app, and `search` for the only pods that reach OpenSearch. Pod Identity gives them their rights: `apps` in [`platform`](stacks/platform/main.tf).
- A `TargetGroupBinding` with `load_balancer.shop_target_group_arn` of `platform`. For it your pipeline installs the
  [AWS Load Balancer Controller](https://kubernetes-sigs.github.io/aws-load-balancer-controller/latest/deploy/installation/) once, with `region` and `vpcId` as settings. Its role may only enter
  pods into this target group, so an `Ingress` makes no new load balancer. That is on purpose.
- The [Cluster Autoscaler](https://github.com/kubernetes/autoscaler/tree/master/charts/cluster-autoscaler), and a `HorizontalPodAutoscaler` for the app. The servers have ARM processors.
- For the labels a volume with the driver `efs.csi.aws.com` and the handle `<id>::<access_point_id>` of `labels` of `data`, read only.

## Take away what you do not need

**First the layers on which nothing depends:** `api`, `reports`, `servers` and `monitoring`. Delete the folder in `stacks/` and in each environment, the
file in `layers/`, and their settings in `project.hcl` and `env.hcl`.

**Turned off, or gone?** A switch is enough for a while. If you never need a part, take it out everywhere:

| You have no | Turned off | Gone |
| --- | --- | --- |
| Warehouse | `warehouse = null` in `project.hcl` | The layer `servers`. In `network` the groups `servers` and `files` with their rules, in `dns` both endpoints and the rule, in `access` the VPN and two secrets, in `data` the files `labels`, in `platform` the add-on `efs`, `labels-url` and the rule `warehouse`. In `monitoring` the probes |
| Assistant | The switch `assistant` stays off. While nobody asks, it costs nearly nothing | The layer `assistant`. In `platform.hcl` its dependency and input, in `platform` the variable, the setting and the policy. In `project.hcl` `system_prompt` and the switch, in `env.hcl` `model` and `assistant_limits`. |
| Search | - | The layer `search`, and the same places in `platform`, with its entry in `apps`. |
| VPN for the team | `team_vpn = false` in `env.hcl`. People then reach the network with Session Manager over a server of the cluster | In `access` the three modules of it, in `network` the group `team`, and `company_login` in `project.hcl` |

- **The load balancer keeps the rule `only-warehouse`** until your app has no path `/warehouse` any more. Without the rule everybody on the internet could confirm a parcel.
- **Without a warehouse nobody tells how many pieces are left.** Let the function `stock` ask your own system, and turn on its schedule in `functions`.
- The check `python3 <terraform-modules>/tests/verify_blueprints.py --project .` finds variables, settings and invented outputs that nobody uses, and wires that lead to nothing. **It does not find** a
  security group, an output or a file system that nobody needs: search for those by name.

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
| Pods, then servers | CPU above 60 percent, then pods without room | `nodes.max`, and `maxReplicas` in Kubernetes |
| Database, cache, search, data warehouse | Load | `database.max_capacity`, `cache`, `search.max_units`, `finance.max_capacity` |
| Functions | Messages in the queue | `functions.max_copies` |
| Tables, stream, event bus | Requests | `table_limits` |

## What differs

Only what is in `env.hcl`: [dev](envs/dev/env.hcl), [uat](envs/uat/env.hcl), [preprod](envs/preprod/env.hcl), [prod](envs/prod/env.hcl). Every environment runs one server, one database instance
and one NAT gateway. dev has two zones, no VPN for the team, no data warehouse, and no alarms. prod has three zones, higher limits, ways to AWS inside the network, and checks from outside.

**The same everywhere:** encryption with your keys, private networks, the three filters (web firewall, names, security groups), login and rights for each
request, HTTPS, and logs.

## What costs money while nobody uses it

By the hour, the big ones first. Look up the prices of your Region in the [calculator](https://calculator.aws/).

| What | To save |
| --- | --- |
| One server of the cluster, and the cluster itself | `spot = true`. `nodes.min` is already 1. Or ECS |
| Aurora instances that do not pause, and the proxy | `min_capacity = 0`, `proxy = false` |
| The way that brings each change of a product into the search | `follow_changes = false`: the products then come into the search with a script of yours |
| VPN for the team, in one zone | `team_vpn = false` |
| The NAT gateway, private ways to AWS (`private_endpoints`), the load balancer | `private_endpoints = []` |
| The warehouse: VPN, four or six addresses for DNS, the label server | `connect_warehouse = false` |
| Resilience Hub, the website check, the monitor for the internet | `check_resilience = false`, `alarms = false` |

13 keys and the alarms cost by the month. All else is paid by use.

## High availability and speed

Every environment, also prod, starts small: nothing of this is on until somebody asks for it. All of it costs more.

| prod lacks by default | Turn it on |
| --- | --- |
| A second server: the shop is down while AWS replaces the only one | `nodes.min = 2` or 3, and `replicas` of the app in Kubernetes |
| A second database instance that takes over | `database.copies = 2` or 3 |
| A database that answers quicker under load | A higher `database.min_capacity` |
| A search that answers at once after quiet times | `search.always_ready = true` |
| A NAT gateway in each zone | `network.nat_mode = "regional"` |
| Private endpoints, the VPN for the team and DNS to the warehouse in more than one zone | `network.endpoint_zones = 2` or 3 |
| Faster servers, functions, jobs and finance queries | `nodes.instance_types`, `functions.memory_size`, `finance.base_capacity` |
| Fast pages far from Europe and North America | `edge_locations = "most"` |

## Good to know

- After the first start `terragrunt run --all plan` in `envs/dev` shows what changes in all layers. **`run --all apply` asks nobody before it changes something:** add
  `--no-auto-approve`, or apply one layer after the other.
- **Policies written by hand** are only where no module has one: the pods of the load balancer controller enter only our target group, the shop asks only our store of
  rights, the token of a return, and one model for the search.
- **Security groups let apps talk to every address on port 443** (`trivy:ignore` `AWS-0104` in `network`), for partners and AWS. The filter for names stops the bad ones.
- **Lake Formation decides who sees a table**, also for jobs: a new job needs a grant in `reports`. `personal_columns` in `project.hcl` is what analysts do not see.
- **The assistant asks for the postcode** before it says where an order is, because a model must never decide who may see something.
- `lose-a-zone` in `monitoring` takes one zone away for 30 minutes. **Only a person starts it.** It ends by itself when customers feel it. With one
  server the shop can go down in this test, and the zonal autoshift with its weekly practice is off. The check of Resilience Hub names the single zone as a weak point. That is expected until you turn
  [high availability](#high-availability-and-speed) on.
- The VPN needs one free address range: `network.cidr_block`, `team_cidr_block` and the warehouse must not overlap.

## Try it with the skill

Ask the skill [`aws-tf-module-consumer`](https://github.com/grootan-devops/ai-skills/tree/main/aws-tf-module-consumer) in this project:

- "We have no warehouse any more."
- "We need no assistant."
- "Add a second warehouse in Spain."
- "Why can the shop not find `erp.warehouse.example.net`?"
- "What may the invoice function do?"

## What is not here

- **A second Region or a second account.** All parts are ready for it: see
  [one account or several](../../docs/terragrunt.md#one-account-or-several-one-region-or-several).
- Programs and files for Kubernetes, and the pipeline that releases them: see [your code](#your-code).
- What nobody in this story needs, such as [`network/transit-gateway`](../../modules/aws/network/transit-gateway/hub/README.md) for many networks. The
  [module index](../../modules/aws/README.md) has all modules.

Nothing of this has run in AWS yet. The check applies every layer of every environment with mock answers, and gives each layer the rights of the layers before.
