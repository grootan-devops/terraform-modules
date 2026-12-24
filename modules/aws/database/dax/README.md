# AWS DynamoDB Accelerator (DAX) Module

Creates one DAX cluster: a cache in your VPC in front of DynamoDB tables. Apps use the DAX client in place of the DynamoDB client and
read items they already read before in microseconds, without a call to the table.

With only the required inputs you get three nodes over your subnets, encrypted at rest and in transit, and a role that can only read the
tables you name. Items and query results stay in the cache for 5 minutes. Alarms are off.

> **You pay for every node and every hour, also when nobody uses the cache.** DAX has no serverless or free plan and cannot be paused.
> For tests use `dax.t3.small` with `node_count = 1`, and delete the cluster when you are done. See
> [prices](https://aws.amazon.com/dynamodb/pricing/).

### Architecture & Managed Resources

```mermaid
flowchart LR
  app["App with the DAX client"] -->|"endpoint, TLS port 9111"| cluster[aws_dax_cluster.this]
  approle[security/iam/role of the app] -->|"reader_policy_json, writer_policy_json"| cluster
  subnets["network/vpc"] -->|subnet_ids| group[aws_dax_subnet_group.this] --> cluster
  sg["network/security-group"] -->|security_group_ids| cluster
  ttl["item_ttl_seconds, query_ttl_seconds"] --> parameters[aws_dax_parameter_group.this] --> cluster
  role["module.role[0]"] -->|iam_role_arn| cluster
  cluster -->|"tables, only what is not in the cache"| tables[DynamoDB tables]
  cluster --> alarms[observability/cloudwatch/alarm]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_dax_cluster.this` | Always | `cluster_name`, `node_type`, `node_count`, `security_group_ids`, `maintenance_window` |
| `aws_dax_subnet_group.this` | Always | `subnet_ids` |
| `aws_dax_parameter_group.this` | Always | `item_ttl_seconds`, `query_ttl_seconds` |
| `module.role[0]` ([`security/iam/role`](../../security/iam/role/README.md)) | Unless you set `role` | `tables`, `managed_policy_arns`, `permissions_boundary_arn` |
| `terraform_data.region` | Always. It remembers the Region for the name of the role, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` | `alarms` |

- The cluster waits for the whole role (`depends_on`), so that it can use the tables as soon as it runs.
- With the first cluster of an account, AWS also makes the role `AWSServiceRoleForDAX`. Whoever runs Terraform needs
  `iam:CreateServiceLinkedRole` for that.

#### Is DAX right for you

| Good | Not good |
| --- | --- |
| The same items are read again and again | Many writes, few reads |
| Reads may be some seconds or minutes old | Every read must be the newest value (strongly consistent) |
| Reads must be faster than DynamoDB | The app has no DAX client. AWS has one for Go, Java, .NET, Node.js and Python |

- **Strongly consistent reads and transactions are never answered from the cache.** DAX passes them on to DynamoDB.
- **Write through DAX too.** What an app writes directly to DynamoDB, DAX sees only when the item in the cache has expired.
- A write through DAX refreshes the item, but **not** the result of a query that has the item in it. This one stays old until
  `query_ttl_seconds` is over.
- DAX also remembers that an item does **not** exist, for the same time.

#### Connect an app

1. The security group of the cluster allows TCP port 9111 from the app. The complete example shows both sides.
2. The role of the app gets `reader_policy_json`, and `writer_policy_json` if it writes. It needs no right on the tables themselves.
3. The app gets the output `endpoint` and gives it to the DAX client. Only clients in the VPC, or in a connected network, reach it.

#### Choosing inputs

| You need | Use |
| --- | --- |
| Production | `node_type = "dax.r7i.large"` or larger, `node_count = 3`, subnets in three zones |
| A test or a small app | `node_type = "dax.t3.small"`, `node_count = 1` |
| More reads for each second | A higher `node_count`. The cluster keeps running |
| More memory, or many writes and cache misses | A larger `node_type`, in a new cluster: see [Larger nodes](#larger-nodes) |
| Apps that also write through DAX | `access = "read_write"` for the table |
| Queries on an index | The name of the index in `indexes` |
| A table with a KMS key of yours | `kms_key_arn` in the table |
| Fresher data | A shorter `item_ttl_seconds` and `query_ttl_seconds` |
| Teams that must not see the tables of each other | One cluster for each team, see [Who can read what](#who-can-read-what) |

**Node types:** `dax.r7i` is the newest for steady traffic, `dax.r5` the one before. `dax.t3` is small and shares its CPU. Above its
baseline **it goes on for extra money** (unlimited mode): the alarm `surplus_credits` tells you. `dax.r3`, `dax.r4` and `dax.t2` are older
and refused; `dax.r3` cannot even encrypt.

#### The name

AWS allows only **20 characters** for the name of a cluster. By default it is `<application>-<environment>-<name>`. If that is longer, the
plan stops, and you set `cluster_name`. The module never cuts a name itself, because it is part of the endpoint and you must recognize it.

- Tag, role and alarms keep the long name.
- **The name is public.** AWS makes a certificate for the TLS endpoint, and all public certificates are in a public list (Certificate
  Transparency). Never write a customer or a secret in the name.

#### Rights of the cluster on the tables

The role trusts only `dax.amazonaws.com`, and has one inline policy, `use-tables`:

| Statement | With | Actions | On |
| --- | --- | --- | --- |
| `ReadTables` | `access = "read"` | `DescribeTable`, `GetItem`, `BatchGetItem`, `Query`, `Scan` | These tables |
| `ReadAndWriteTables` | `access = "read_write"` | The same, and `PutItem`, `UpdateItem`, `DeleteItem`, `BatchWriteItem`, `ConditionCheckItem` | These tables |
| `QueryIndexes` | `indexes` | `Query`, `Scan` | These indexes, by name |
| `DecryptTables` | `kms_key_arn` | `kms:Decrypt`, only through DynamoDB (`kms:ViaService`) | These keys |

- There is no `*`.
- **When `kms_key_arn` is needed:** only for a table with a customer managed key. DynamoDB then decrypts with the rights of the caller, and
  the caller is the role of the cluster. A table with a key of AWS needs nothing.
- The key policy must let IAM policies of the account decide, as `security/kms` does. If not, add the output `role_arn` to it.
- A table with its own policy that denies unknown callers must allow the output `role_arn`.
- The trust has no `aws:SourceAccount` condition: AWS shows none for DAX and does not name the keys that DAX sends. Only somebody with
  `iam:PassRole` in this account can give the role to a cluster.
- `access`, `indexes` and tables can change at any time. The cluster stays.

#### Who can read what

> **Everybody who may use the cluster can reach every table of the cluster.** DAX does not check the rights of the caller on the table. A
> user without any right on a table can read it through DAX.

- `reader_policy_json` and `writer_policy_json` name the cluster. AWS has no right for a single table here.
- To separate tables, make one cluster for each group of apps.
- A table with `access = "read"` cannot be written by anybody through DAX, also not with `writer_policy_json`.

#### Cache times

| Input | For | Parameter in AWS | With 0 |
| --- | --- | --- | --- |
| `item_ttl_seconds` | `GetItem`, `BatchGetItem` | `record-ttl-millis` | Items stay until they are written through DAX or the memory is full |
| `query_ttl_seconds` | `Query`, `Scan` | `query-ttl-millis` | Results are not cached |

- Both are 300, like the default of AWS. When the memory is full, DAX removes what was not used for the longest time.
- **A change needs no restart** (AWS marks both parameters as `IMMEDIATE`). It counts only for data that is cached after it. What is in the
  cache keeps its old time.
- **Nothing empties the cache at once.** A restart of a node keeps the cache too. Only a new cluster starts empty.
- An older AWS page says that a parameter group in use cannot change. The newer page and the change notes of February 2026 say that it can.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }`. The tables must be in that account |
| Use it from another account | Connect the networks, with `network/vpc-peering` or `network/transit-gateway/hub`, and allow port 9111. Make a role in this account with `reader_policy_json` that the other account may assume. The app takes on this role. See `partner_role` in the complete example |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. The tables must be in that Region |
| Copy it to other Regions | Not possible. With a global table, make one cluster in each Region, for the replica there |

- **A cluster cannot use a table of another account.** AWS does not support it, and the plan stops. Put the cluster into the account of the
  table and let the app come over, as in the second row.
- **A cluster cannot use a table of another Region.** The plan stops too.
- With a global table, DAX does not see writes that come from the other Region until the item expires. Use a short TTL.
- Not every Region has DAX.

#### Lifecycle and recreation

| Change | What happens |
| --- | --- |
| `application`, `environment`, `name`, `cluster_name` | **New cluster, new endpoint** |
| `node_type` | **New cluster, new endpoint**. AWS cannot change the size of a node |
| Setting, changing or removing `role` | **New cluster**. AWS cannot change the role |
| `subnet_ids` of another VPC | Not possible for a running cluster. Make a new one with another `cluster_name` |
| `node_count`, `security_group_ids`, `maintenance_window`, `description`, `tags` | In place. Change `node_count` in an apply of its own: the provider does not wait between two changes |
| `subnet_ids` of the same VPC | In place. AWS probably refuses to remove a subnet that has a node |
| `item_ttl_seconds`, `query_ttl_seconds`, `tables` | In place, without a restart |

**A new cluster means an outage:** Terraform deletes the old one first, because both have the same name. AWS needs several minutes for a new one,
and the cache is empty after it. No data is lost: the data is in DynamoDB.

#### Larger nodes

Change the size without an outage like this:

1. Add a second call of the module with another `name`, and the larger `node_type`.
2. Give its `endpoint` to a few apps first, then to all. The new cache fills with the traffic, so DynamoDB gets more reads at the start.
3. Remove the old call.

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_dax_cluster` | `cluster_name` | `application`, `environment`, `name`, or `cluster_name` |
| | `node_type`, `security_group_ids`, `maintenance_window`, `description` | Same name |
| | `replication_factor` | `node_count` |
| | `iam_role_arn` | `tables`, or `role` |
| | `notification_topic_arn` | Not used, see [Not covered](#not-covered) |
| | `server_side_encryption`, `cluster_endpoint_encryption_type` | Always on, always `TLS` |
| | `subnet_group_name`, `parameter_group_name` | The groups of the module |
| | `tags` | `tags` plus the governance tags |
| | `availability_zones`, `timeouts` | Not used, see [Not covered](#not-covered) |
| `aws_dax_subnet_group` | `name`, `description` | The name of the cluster, and a fixed text |
| | `subnet_ids` | Same name |
| `aws_dax_parameter_group` | `name`, `description` | The name of the cluster, and a fixed text |
| | `parameters` | `item_ttl_seconds`, `query_ttl_seconds`. AWS has only these two |
| All | `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| `availability_zones` | AWS spreads the nodes over the zones itself. With a list, its length must be the same as the number of nodes, and the provider makes a new cluster for every change of it |
| A cluster without TLS or encryption at rest | No extra charge for either, only the usage of the AWS key. Both can never be turned on later |
| Messages about the cluster to SNS (`notification_topic_arn`) | They probably need a topic **without encryption**: AWS says so for ElastiCache, on which DAX seems to be built, and nothing for DAX. AWS would turn an encrypted topic off without a word, and `integration/sns` always encrypts. Use `alarms`, and `aws dax describe-events` |
| `timeouts` | The provider waits 45 minutes for a new cluster |
| An existing subnet group or parameter group | Each cluster has its own, so a change never touches another cluster |
| The table | [`database/dynamodb`](../dynamodb) makes it |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Network type: IPv4, IPv6 or both (`NetworkType`) | AWS takes it from the subnets. To choose it, create the cluster with the AWS CLI: `aws dax create-cluster --network-type` | IPv4 subnets for IPv4 only. It can never change later |
| Restart of a node | `aws dax reboot-node --cluster-name <name> --node-id <id>` | Not needed for any change here. It does not empty the cache |
| Own KMS key for the cluster | AWS does not support it | See [Encryption](#encryption) |

#### What Terraform does not show

- The events of the cluster: `aws dax describe-events --source-name <name> --source-type CLUSTER`.
- What is in the cache, and how old it is.

#### What can fail

| What | How you notice it | What to do |
| --- | --- | --- |
| The app cannot connect | Timeout in the client | Allow port **9111** in both security groups. 8111 is only for clusters without TLS |
| `AccessDeniedException` for a table | Error in the app | Add the table, `read_write` or the index to `tables` |
| The key of a table is not allowed | Reads fail with a KMS error | Set `kms_key_arn` in the table, and look at the key policy |
| No capacity in a zone (`InsufficientClusterCapacityFault`) | The apply fails | Another `node_type`, or more zones |
| The first cluster in the account | `ServiceLinkedRoleNotFoundFault` | `iam:CreateServiceLinkedRole` for the role that runs Terraform |
| Many new clusters in a month | `ServiceQuotaExceededException` | AWS limits the certificates for TLS in 30 days. Ask AWS support |
| A node fails | The alarms, and `aws dax describe-events` | With three nodes, AWS replaces it and another one takes over. With one node the cache is gone |
| The whole cluster is gone | Errors in the app | Let the app read from DynamoDB directly when DAX does not answer. Check that the table can take the traffic |
| Memory fills up over time | Alarm `memory` | Look for attribute names that are always new, such as IDs or dates. DAX never forgets the name of an attribute |
| The VPC has an endpoint for ElastiCache | Errors of the cluster | AWS warns about it: use another VPC |

The nodes need no route from their subnets to DynamoDB: an [AWS sample](https://github.com/aws-samples/amazon-dax-lambda-nodejs-sample) runs in
a VPC without any gateway or endpoint.

#### Quotas

| Quota | Value | Can be raised |
| --- | --- | --- |
| Nodes in a cluster | 11 | No |
| Nodes in an account and Region | 50 | Yes |
| **Parameter groups in a Region** | **20. Each call of this module needs one** | No |
| Subnet groups in a Region | 50 | No |
| Subnets in a subnet group | 20 | No |
| Tables for a cluster | 500, more makes it slow and unstable | No |
| Rights in the role of the module | 10,240 characters, about 100 tables. The plan stops above it | No. Use an own `role` |

See [DAX quotas](https://docs.aws.amazon.com/general/latest/gr/ddb.html#limits_dynamodb).

### Security & Compliance Guardrails

- **Encryption cannot be off**, at rest or in transit. A cluster with TLS refuses connections without it.
- **Only the tables you name**, read only by default. No `*` in any policy.
- **Never public:** the nodes have only private addresses in your VPC, and the module opens no port.
- **Name, description and tags are not encrypted**, and the name is public.
- The scanner `trivy` reports `AWS-0024` (point-in-time recovery) for the cluster, and the code skips it: DAX has no such setting. It
  belongs to the table.

#### Encryption

- **At rest** the cluster always uses the AWS managed key of the service in your account. AWS makes it when it is missing. **AWS does not
  support a key of yours for DAX**, so there is no `encryption` or `kms_key_arn` input for the cluster. The one in `tables` is the key of a table.
- DAX uses the key only when the cluster starts. If somebody takes away the right later, the running cluster still works.
- If data of a table must be encrypted only with your key, do not put DAX in front of it: the copy in the cache has the key of AWS.
- **In transit** the endpoint has only TLS (`daxs://`), and the client checks the certificate.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for DAX. A deleted cluster loses only the cache, the data is in DynamoDB |
| Backup and recovery | Not needed and not supported: it is a cache. Protect the table with `database/dynamodb` |
| KMS encryption | Always on, with the key of AWS. A key of yours is not supported by AWS |
| Encryption in transit | Always TLS |
| Logs | DAX writes no logs. CloudTrail records changes of the cluster |
| Alarms and alerts | `alarms`, off by default. No `alerts`: AWS documents no events of DAX on EventBridge |
| IAM | One role with only the named tables, indexes and keys. `managed_policy_arns`, `permissions_boundary_arn` or an own `role` |
| Public access | Never. AWS has no public endpoint for a cluster |
| High availability | Three nodes by default, over the zones of your subnets. Fewer is your choice |
| Secrets | None |
| Cost | Each node costs money for each hour, also without traffic. `dax.t3` can cost more above its CPU baseline |

#### Alarms

Off by default. `create = true` turns on every alarm with a default. Values are for the busiest node or the whole cluster.

| Key | Metric | Fires when | Default |
| --- | --- | --- | --- |
| `cpu` | `CPUUtilization` | Above it for 15 minutes, in percent. AWS says to grow at 70 to 80 | 80 |
| `memory` | `CacheMemoryUtilization` | Above it for 15 minutes, in percent. At 100, DAX slows down writes | 90 |
| `network_in`, `network_out` | `BaselineNetworkBytesInUtilization`, `...OutUtilization` | Above it for 15 minutes, in percent | 80 |
| `throttled` | `ThrottledRequestCount` | More refused requests in 5 minutes, three times in a row | 0 |
| `faults` | `FaultRequestCount` | More errors inside DAX in one minute, as in the AWS docs | 0 |
| `surplus_credits` | `CPUSurplusCreditsCharged` | Extra CPU credits cost money. Only with `dax.t3` | 0 |
| `errors` | `ErrorRequestCount` | More errors of callers in 5 minutes, three times in a row | Only with a threshold |
| `evicted_bytes` | `EvictedSize` | More bytes pushed out in 5 minutes, three times in a row | Only with a threshold |
| `connections` | `ClientConnections` | More clients on one node for 15 minutes | Only with a threshold |
| `hit_rate` | `ItemCacheHits`, `QueryCacheHits`, `ScanCacheHits` and the misses | **Less** than this percent of reads come from the cache, for 15 minutes | Only with a threshold |

- **Check once after the apply that `cpu` leaves the state "Insufficient data".** The alarms use the dimension `ClusterId` from the AWS page about
  metrics, as other monitoring tools do. One AWS example writes `ClusterID`.
- The thresholds for `memory` and the network are our choice, AWS gives no number.
- An encrypted topic must allow `cloudwatch.amazonaws.com`, also in its key policy. The complete example shows it.

#### Sandbox test

- Needs `us-east-1` with the zones `a`, `b` and `c`. It runs up to three `dax.t3.small` nodes, which cost money while the test runs.
- It creates a VPC and a security group, then a cluster, changes everything that works in place, and goes back.
- It checks that AWS accepts the role, the names, TLS, the endpoint, the parameters and the alarms. **It does not read a table**, because that
  needs a DAX client in the VPC.
- The role `AWSServiceRoleForDAX` and the AWS managed key stay in the account. They cost nothing.

#### AWS references

- [How a cluster is built](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/DAX.concepts.cluster.html), [consistency](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/DAX.consistency.html), [settings and scaling](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/DAX.cluster-management.html)
- [Access control](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/DAX.access-control.html), [another account](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/DAX.cross-account-access.html)
- [Encryption at rest](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/DAXEncryptionAtRest.html), [in transit](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/DAXEncryptionInTransit.html), [keys of tables](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/encryption.usagenotes.html)
- [Metrics](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/dax-metrics-dimensions-dax.html), [production monitoring](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/dax-production-monitoring.html), [T3 nodes](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/DAX.Burstable.html), [sizing](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/DAX.sizing-guide.html)

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 DAX was in none of the AWS
lists of retired services, and none of the arguments in use was deprecated in the provider.

## Usage Examples

### Minimal Working Example

```hcl
module "orders_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dax?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "orders"
  node_type          = "dax.r7i.large"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]

  tables = {
    orders = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders" }
  }
}
```

### Complete Production Example

1. `orders_cache` uses every input except `role`: the app reads and writes orders, and only reads customers. The full name would be too long, so
   it has a `cluster_name`.
2. `orders_app_role` is the app. `partner_role` lets a role of another account read. The networks must be connected for that, which is not
   part of the example.
3. `test_cache` is the small one: a single `dax.t3.small` node with a role that you made yourself.

The tables, the policies `company-baseline` and `company-boundary` and the role `products-cache` must exist before. All IDs are placeholders.

These cannot be combined: `role` with `tables`, `managed_policy_arns` or `permissions_boundary_arn`.

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = local.region
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  tables     = "arn:aws:dynamodb:${local.region}:${local.account_id}:table"
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app   = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20", us-east-1c = "10.20.48.0/20" } }
    cache = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24", us-east-1c = "10.20.66.0/24" } }
  }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-app"
  description = "Functions of the orders app"
  vpc_id      = module.vpc.id

  egress = {
    cache = { security_group_id = module.cache_security_group.id, from_port = 9111 }
  }
}

module "cache_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-cache"
  description = "DAX cluster of the orders app"
  vpc_id      = module.vpc.id

  ingress = {
    app = { security_group_id = module.app_security_group.id, from_port = 9111 }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "cache-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:shop-prod-*"
  }
}

module "orders_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dax?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "orders-and-customers"
  cluster_name       = "shop-prod-orders"
  description        = "Cache of the orders app"
  tags               = { Team = "orders" }
  node_type          = "dax.r7i.large"
  node_count         = 3
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]

  tables = {
    orders = {
      arn         = "${local.tables}/shop-prod-orders"
      access      = "read_write"
      indexes     = ["by-customer", "by-status"]
      kms_key_arn = module.kms.arn
    }

    customers = {
      arn    = "${local.tables}/shop-prod-customers"
      access = "read"
    }
  }

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/company-boundary"
  item_ttl_seconds         = 600
  query_ttl_seconds        = 30
  maintenance_window       = "sun:03:00-sun:04:00"

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["network_in"]
    thresholds    = { cpu = 70, hit_rate = 60 }
  }
}

module "orders_app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders-app"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"]

  inline_policies = {
    read-cache  = { json = module.orders_cache.reader_policy_json }
    write-cache = { json = module.orders_cache.writer_policy_json }
  }
}

module "partner_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "partner-reads-cache"

  trusted_principals = {
    reports = { arns = ["arn:aws:iam::444455556666:role/reports"] }
  }

  inline_policies = {
    read-cache = { json = module.orders_cache.reader_policy_json }
  }
}

module "test_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dax?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "products"
  node_type          = "dax.t3.small"
  node_count         = 1
  subnet_ids         = module.vpc.subnet_ids["cache"]
  security_group_ids = [module.cache_security_group.id]
  role               = { arn = "arn:aws:iam::${local.account_id}:role/products-cache" }
}

output "orders_cache_endpoint" {
  description = "Give it to the DAX client of the orders app."
  value       = module.orders_cache.endpoint
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | First part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. A change makes a new cluster. | `string` | **Required** | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. A change makes a new cluster. | `string` | **Required** | Yes |
| `name` | Last part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. A change makes a new cluster. | `string` | **Required** | Yes |
| `cluster_name` | Own name of the cluster, for when `<application>-<environment>-<name>` is longer than the 20 characters that AWS allows. It is part of the endpoint and of public certificate logs, so never write a secret or customer name in it. A change makes a new cluster. | `string` | `null` | No |
| `tags` | Additional tags of the cluster, the role and the alarms. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `description` | Text about the cluster, at most 255 characters. Not encrypted. | `string` | `null` | No |
| `node_type` | Size of every node: dax.r7i.* or dax.r5.* (large to 24xlarge) for steady traffic, dax.t3.small or dax.t3.medium for tests and small apps. A change makes a new, empty cluster. | `string` | **Required** | Yes |
| `node_count` | Number of nodes, 1 to 11: one for writes, the others for reads. You pay for each node for every hour, also without traffic. AWS wants at least 3 in production. 1 or 2 are for tests: a failure can stop the cluster. Can change at any time. | `number` | `3` | No |
| `subnet_ids` | Private subnets for the nodes, all in one VPC. AWS spreads the nodes over their zones: give three zones for three nodes. At least two subnets with more than one node. A change of the VPC needs a new cluster. | `list(string)` | **Required** | Yes |
| `security_group_ids` | Your security groups for the nodes. They must allow TCP port 9111 from the apps. The module opens nothing itself. | `list(string)` | **Required** | Yes |
| `tables` | DynamoDB tables that the cluster may use, by a label of yours. arn: a table in the same account and Region. access: read (default) or read_write. indexes: names of the indexes that apps query. kms_key_arn: the KMS key of the table, if it has one of yours. Required, except with role. Everybody who may use the cluster can reach all these tables. | `map(object({...}))` | `{}` | No |
| `role` | Your own role for the cluster, as { arn }. It must trust dax.amazonaws.com and allow the tables. By default the module makes one with rights only for tables. Setting or removing it makes a new cluster. | `object({ arn })` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module, as ARNs. | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | ARN of a policy that limits what the role of the module can do. | `string` | `null` | No |
| `item_ttl_seconds` | How long a single item stays in the cache, from GetItem and BatchGetItem. 0.5 is half a second. 0 keeps it until it is written through DAX or the memory is full. A change needs no restart and counts for items cached after it. | `number` | `300` | No |
| `query_ttl_seconds` | How long the result of a Query or Scan stays in the cache. A write does not refresh it, so this is how old a result can be. 0 turns off the cache for queries. A change needs no restart and counts for results cached after it. | `number` | `300` | No |
| `maintenance_window` | Weekly time for updates in UTC, 1 to 24 hours, such as sun:03:00-sun:04:00. AWS then replaces one node after the other. By default AWS picks an hour. Removing it later keeps the last window. | `string` | `null` | No |
| `alarms` | CloudWatch alarms, off by default. disabled skips single keys, thresholds changes them. connections, errors, evicted_bytes and hit_rate exist only with an entry in thresholds, because only you know what is normal. The README lists all keys. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | Name of the cluster, which is its ID in AWS. | No |
| `arn` | ARN of the cluster. | No |
| `endpoint` | Address for the DAX client, with TLS: `daxs://<host>`. Pass it to the environment variables of the app, for example in compute/lambda or compute/ecs. | No |
| `port` | Port of the cluster, 9111 with TLS. Pass it to the rule of the cluster in network/security-group. | No |
| `role_arn` | Role that the cluster uses for DynamoDB. Pass it to the key policy of a table key in security/kms, or to a table policy that names each caller. | No |
| `reader_policy_json` | IAM policy that reads through the cluster, from all its tables. For inline_policies of security/iam/role. | No |
| `writer_policy_json` | IAM policy that writes through the cluster, to all its tables with read_write. It cannot read: use both policies for that. For inline_policies of security/iam/role. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |
