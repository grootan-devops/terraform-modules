# AWS Neptune Module

Creates one Neptune cluster: a graph database that you ask with Gremlin, openCypher or SPARQL. The size is serverless or fixed. It also gives a
private endpoint, IAM policies and alarms to graphs of Neptune Analytics, which you make with the AWS CLI.

With only the required inputs you get two instances in two zones, one that writes and one that reads and takes over when the first one fails.
The data is encrypted with your KMS key, every query needs an IAM identity, backups are kept for 7 days, and AWS refuses to delete the cluster.
Logs, alarms, graphs for analysis and copies in other Regions are off.

> **You pay for every instance and every hour, also when nobody sends a query.** A serverless instance goes down to `min_capacity`, never to
> zero. For tests use `instances = { a = {} }` with `db.t4g.medium` or a small serverless range. See
> [prices](https://aws.amazon.com/neptune/pricing/).

**A graph for analysis needs a cluster here.** The module always makes the cluster, so a graph of Neptune Analytics alone is not possible with it.

### Architecture & Managed Resources

```mermaid
flowchart LR
  app[App] -->|"endpoint, reader_endpoint, TLS port 8182"| instances
  approle[security/iam/role of the app] -->|"reader_policy_json, writer_policy_json, loader_policy_json"| cluster
  subnets["network/vpc"] -->|subnet_ids| group[aws_neptune_subnet_group.this] --> cluster
  sg["network/security-group"] -->|security_group_ids| cluster
  kms["security/kms"] -->|kms_key_arn| cluster[aws_neptune_cluster.this]
  parameters["parameters, logs"] --> groups[two parameter groups] --> cluster
  cluster --> instances[aws_neptune_cluster_instance.this]
  scaling[reader_auto_scaling] -->|adds readers| cluster
  instances --> endpoints[aws_neptune_cluster_endpoint.this]
  cluster -->|associated_roles| s3[S3 files to load]
  cluster --> logs[observability/cloudwatch/log-group]
  cluster --> alarms[observability/cloudwatch/alarm]
  cluster -->|alerts| topic[integration/sns]
  cluster -->|global.create| global[aws_neptune_global_cluster.this]
  global -->|global.id| other[Module call in another Region]
  app -->|"analytics_endpoints, TLS port 443"| private[aws_neptunegraph_private_graph_endpoint.analytics]
  private -->|"id of analytics_graphs"| analytics["Neptune Analytics graph, made with the AWS CLI"]
  importrole["module.analytics_import_role[0]"] -.->|"import that you start with the AWS CLI"| analytics
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_neptune_cluster.this` | Always | Most inputs |
| `aws_neptune_cluster_instance.this["<label>"]` | One for each entry | `instances`, `instance_class`, `public_access`, `updates` |
| `aws_neptune_subnet_group.this` | Always | `subnet_ids` |
| `aws_neptune_cluster_parameter_group.this`, `aws_neptune_parameter_group.this` | Always | `parameters`, `logs`, `engine_version` |
| `terraform_data.encryption` | Always. Not in AWS | It remembers `encryption`, so that a change is refused |
| `aws_neptune_cluster_endpoint.this["<label>"]` | One for each entry | `endpoints` |
| `aws_appautoscaling_target.readers[0]`, `aws_appautoscaling_policy.readers[0]` | With `reader_auto_scaling` | `reader_auto_scaling` |
| `aws_appautoscaling_scheduled_action.readers["<label>"]` | One for each schedule | `reader_auto_scaling.schedules` |
| `terraform_data.scaling_limits[0]` | With `reader_auto_scaling`. It makes the scaling new when its limits change. Nothing in AWS | - |
| `aws_neptune_global_cluster.this[0]` | With `global.create` | `global`, `deletion_protection` |
| `module.log_group["<type>"]` ([`observability/cloudwatch/log-group`](../../observability/cloudwatch/log-group/README.md)) | With `logs.create` | `logs` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` | `alarms` |
| `aws_neptune_event_subscription.alert["<label>-cluster"]` and `["<label>-instances"]` | Up to two for each entry | `alerts` |
| `aws_neptunegraph_private_graph_endpoint.analytics["<label>"]` | One for each entry, without `private_endpoint = false` | `analytics_graphs`, `subnet_ids`, `security_group_ids` |
| `module.analytics_import_role[0]` ([`security/iam/role`](../../security/iam/role/README.md)) | With `analytics_import` | `analytics_import` |

- The cluster waits for the log groups (`depends_on`). Otherwise Neptune makes them itself, without an end date and without your key.
- The endpoints and auto scaling wait for the instances, because AWS needs them first.

#### Choosing inputs

| You need | Use |
| --- | --- |
| Production with steady traffic | `instance_class = "db.r8g.large"` or larger, two or three instances |
| Traffic that goes up and down, or that you do not know yet | `instance_class = "db.serverless"` with `serverless` |
| A test | `instances = { a = {} }` with `db.t4g.medium`, or `serverless = { max_capacity = 2.5 }` |
| More reads | More entries in `instances`, or `reader_auto_scaling` |
| More writes | A larger `instance_class`. Only one instance writes |
| Reports that must not slow down the app | An own instance with `promotion_tier = 15` and an entry in `endpoints` |
| Files from S3 in the graph | `associated_roles`, `loader_policy_json` and an S3 gateway endpoint in the VPC |
| A record of every change | `parameters = { neptune_streams = "1" }` |
| Algorithms over the whole graph, or vector search | `analytics_graphs`, see [Neptune Analytics](#neptune-analytics) |
| A copy in another Region | `global`, see [Global database](#global-database) |
| A bill without a price for each read and write | `io_optimized = true`, see [Storage](#storage) |

#### Instances

- **AWS decides which instance writes.** At the start it is the one that is ready first, later the one that took over. Use the output
  `endpoint`: it always points to the writer. If one instance is much smaller, check after the first apply which one writes, and change it with
  `aws neptune failover-db-cluster --db-cluster-identifier <name> --target-db-instance-identifier <instance>`. The next plan does not undo this.
- **Zones:** the module puts the instances into the zones of `subnet_ids`, one after the other in the order of their labels. This happens only when an
  instance is made. A new subnet or label never moves an existing one.
- **One instance is cheaper and riskier.** When it fails, AWS makes a new one, which usually takes less than 10 minutes. With a second one, it usually
  takes less than 2 minutes. The data is safe in both cases: AWS keeps six copies in three zones.
- **Removing a label deletes that instance**, also with `deletion_protection`. If it was the writer, another one takes over with a short outage.
- Use the same size for all instances that may take over. A reader that is too small falls behind and restarts.
- Serverless and fixed sizes can be in one cluster. All serverless instances share one range.

| Family | For |
| --- | --- |
| `db.serverless` | 1 to 128 units of 2 GiB. **Not in every Region**: see the [list](https://docs.aws.amazon.com/neptune/latest/userguide/neptune-serverless.html) |
| `r8g`, `r7g`, `r6g` | ARM, the best price for most graphs |
| `r7i`, `r6i`, `r5` | Intel |
| `r5d`, `r6gd` | With a local disk. `r5d` has the lookup cache |
| `x2g`, `x2gd`, `x2iedn`, `x2iezn` | Much memory for a graph with few hits in the cache |
| `db.t4g.medium`, `db.t3.medium` | Tests only. **Above the CPU baseline they cost extra money**: the alarm `surplus_credits` tells you |

`db.r4` and `db.x1e` are old and refused. Which sizes a Region has is on the price page.

#### Auto scaling

- It adds a reader when the average CPU of all readers is above `cpu_percent`, and removes one when it is below, at most one step in 5 minutes. `max_readers` counts your
  own readers too.
- It only removes readers that it made. Your entries in `instances` stay and are the minimum: add an entry for a higher one.
- **The new readers are not in Terraform.** Their names start with `autoscaled-reader`, their size is the one of the writer, and they have the lowest priority to take over. No
  plan changes or removes them. Size, window and tags can be set with the parameter `neptune_autoscaling_config`.
- **Before you delete the cluster:** set `reader_auto_scaling = null` and apply, so that no new one comes. Then delete the readers `autoscaled-reader...` of this cluster by hand:
  `aws neptune delete-db-instance --db-instance-identifier <name>`. The provider does not delete them, and AWS keeps a cluster that still has an instance. If you forget it, your own
  instances are gone, the delete stops, and that reader goes on and costs money.
- **By time:** `schedules` set another `min` and `max` at a time, such as more in the morning and less at night. They stay until the next schedule. A higher `min` works at once, without waiting for load,
  and a lower `max` takes readers that AWS made away. `expression` is `cron(...)` with six fields, `rate(...)` or `at(...)` for one time.
- Terraform does not set back what a schedule changed. A new `max_readers`, or another number of `instances`, makes the scaling again with the normal limits, until the next schedule runs. No reader is removed by that.
- `alerts` do not include them. Alarms do.
- With serverless, set `max_capacity` high enough first: a larger instance comes faster than a new one.
- Not in every Region, and not in the joined Regions of a global database.
- With the first use in an account, AWS makes the role `AWSServiceRoleForApplicationAutoScaling_NeptuneCluster`. Whoever runs Terraform needs
  `iam:CreateServiceLinkedRole`.

#### Connect an app

1. The security group of the cluster allows the output `port` from the app. The complete example shows both sides.
2. The role of the app gets one of the policies below.
3. The app connects to `endpoint` for writes and to `reader_endpoint` for reads, always with TLS, and signs each request with
   [Signature Version 4](https://docs.aws.amazon.com/neptune/latest/userguide/iam-auth-connecting.html).

| Output | Rights on this cluster |
| --- | --- |
| `reader_policy_json` | Read the graph, its summary, and the state of queries |
| `writer_policy_json` | The same, and write and delete data and cancel queries. One policy is enough for an app that reads and writes |
| `loader_policy_json` | Start, watch and cancel a load from S3 |

- They name the cluster by its resource ID. The `/*` at the end is part of the format of AWS: Neptune has no right for a part of the graph.
- Not included: emptying the whole database (`ResetDatabase`), reading the change stream (`GetStreamRecords`), exports, Neptune ML and rebuilding
  an index. Write a policy of your own with the output `resource_id` for these.
- **Neptune has no users and no passwords.** With `iam_login = false`, everybody who reaches the port can read, change and delete everything. Changing it
  restarts the cluster.
- A change of an IAM policy can take 10 minutes.

#### Load files from S3

1. Make a role that trusts `rds.amazonaws.com` and can read the bucket, and put it into `associated_roles`. For files with a KMS key it also needs
   `kms:Decrypt`.
2. The VPC needs a gateway endpoint for S3 (`gateway_endpoints` in `network/vpc`), and the security group of the cluster must allow HTTPS to S3.
   The complete example does it with the prefix list of S3, so nothing else is open.
3. The app starts the load with `loader_policy_json` and names the role. The bucket must be in the same Region.
4. Make the first big load **before** you add other Regions: it is faster and cheaper.

For files in another account, let your role take on a role there
([chained roles](https://docs.aws.amazon.com/neptune/latest/userguide/bulk-load-tutorial-chain-roles.html)). AWS documents no condition such as `aws:SourceAccount`
for this trust.

#### Versions and upgrades

| Version | State on 2026-12-24 | In this module |
| --- | --- | --- |
| 1.5.0.1, 1.5.0.0 | Current, no end date | Yes |
| 1.4.8.1 | No end date | Yes |
| 1.4.8.0 | Ends 2027-10-27 | Refused |
| 1.4.6.2 to 1.4.7.1 | End 2027-06-03 | Refused |
| 1.3.0.0 to 1.4.6.1 | End 2027-03-06 | Refused |
| 1.2 and older | Ended | Refused |

- `engine_version` is required. A default would get old, and a change of it would restart your database.
- **AWS installs patches by itself** in the maintenance window, such as from 1.5.0.0 to 1.5.0.1, whatever you set. It also upgrades a version that has ended. The next
  plan then shows a change of `engine_version` back to the value in your code. **Do not apply it: raise `engine_version` to the running version**, and the plan is empty again. After a
  forced step to a new major version, it brings only the new parameter groups.
- New minor versions come by themselves only with `updates.auto_minor = true`, and then you raise `engine_version` in the same way. In a global database AWS never
  installs them by itself.
- A higher `engine_version` starts the upgrade **with the apply**, not in the window. All instances restart, for 20 seconds to several minutes.
- **A new major version** (1.4 to 1.5) also needs `updates.allow_major = true` for that apply. Make a manual snapshot and test on a clone first: Gremlin in 1.5
  gives other results for some queries. The module makes new parameter groups that fit, and removes the old ones.
- There is no paid extended support. When a version ends, AWS upgrades the cluster itself. See the
  [dates](https://docs.aws.amazon.com/neptune/latest/userguide/engine-releases.html).

#### Parameters

`parameters` takes the names of [Neptune](https://docs.aws.amazon.com/neptune/latest/userguide/parameters.html). The module puts each one into the group of the cluster or of the instances.

| Parameter | Values | Default of AWS |
| --- | --- | --- |
| `neptune_query_timeout` | 10 to 2147483647 ms | 120000 |
| `neptune_streams`, `neptune_streams_expiry_days` | 0 or 1, 1 to 90 days | 0, 7 |
| `neptune_slow_query_log_threshold` | Milliseconds | 5000 |
| `neptune_result_cache`, `neptune_lookup_cache`, `neptune_enable_inline_server_generated_edge_id` | 0 or 1 | 0 |
| `neptune_dfe_query_engine` | `enabled`, `viaQueryHint` | `viaQueryHint` |
| `neptune_lab_mode`, `neptune_autoscaling_config`, `neptune_ml_iam_role`, `neptune_ml_endpoint` | Text | Empty |

- **All but `neptune_slow_query_log_threshold` start only after a restart of every instance.** For a new cluster they count from the start. For a running one, restart
  each instance: `aws neptune reboot-db-instance --db-instance-identifier <name>`.
- Adding or removing the name of a **cluster** parameter makes a new parameter group, and the cluster switches to it. This way a removed parameter really goes back to the
  default: the provider does not reset one there. Restart the instances after it, also for the threshold.
- `neptune_result_cache` and `neptune_dfe_query_engine` are **instance** parameters. Their group stays inside a major version, and the provider resets a removed one.
- `neptune_enforce_ssl` is deprecated and refused: Neptune takes only TLS.
- When streams go off, their data is gone after the restart.

#### Storage

- Storage grows by itself, up to 128 TiB, and **you pay for the largest size that it ever had**. Only a load into a new cluster makes it smaller.
- By default you pay for each read and write. With `io_optimized = true`, storage and instances cost more, reads and writes nothing.
- A change of `io_optimized` works on the running cluster. **AWS allows one change in 30 days.** The guide does not say if instances restart:
  not confirmed.

#### Public access

Off by default. Neptune has public endpoints since version 1.4.6. With `public_access = true`:

- `iam_login` must be on. The plan stops without it.
- The subnets need a route to an internet gateway, and your security group must allow the port. **Name your own addresses, never `0.0.0.0/0`.**
- Inside the VPC the host name still gives the private address.
- It counts for all instances of the module. If readers from auto scaling get it too is not confirmed.
- **A change replaces every instance**, with an outage: the provider does it this way. To avoid it, first run
  `aws neptune modify-db-instance --db-instance-identifier <name> --publicly-accessible` for each one, then change the input.

#### Global database

One cluster writes, up to five others in other Regions read. The delay is usually below one second. Make each cluster with one call of the module:

```hcl
module "graph" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/neptune?ref=<version>"

  global = { create = true }
}

module "graph_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/neptune?ref=<version>"
  providers = { aws = aws.ireland }

  global = { id = module.graph.global_id }
}
```

The complete example has all inputs. Both calls can be in one apply: the second one waits for the instances of the first.

| Rule | |
| --- | --- |
| Instances | AWS asks for `r5` or `r6g`, and says that `db.t3` and `db.t4g` do not work. The plan refuses the last two. Other sizes and serverless: **not confirmed** |
| Version | The same in all Regions |
| Regions | Not all. See the [list](https://docs.aws.amazon.com/neptune/latest/userguide/neptune-global-database.html) |
| Readers | 15 in the writing Region, one fewer for each other Region. 16 in the others |
| Encryption | Each Region has its own key. For a joined Region take `customer_key` with a key of that Region: if AWS accepts `aws_key` there is **not confirmed**, because its pages differ |
| Parameters | Set the same ones in all Regions, or the graph behaves differently after a failover |
| No instances | `instances = {}` in a joined Region keeps only the data there. Add instances before you need it |

- **An existing cluster can become the first one** with `global.create = true`. **It cannot join another one**: `global.id` works only for a new cluster. If you set it
  later, nothing changes and the plan shows a warning.
- **Planned failover:** `aws neptune failover-global-cluster --region <writing Region> --global-cluster-identifier <id> --target-db-cluster-identifier <ARN of the other cluster>`. The roles
  change, no data is lost, and **the next plan changes nothing**. Then point the writers of the app to `endpoint` of the other call. Set `reader_auto_scaling = null` in the
  old writing Region: AWS has no auto scaling in a joined one.
- **When a Region is down:** `aws neptune remove-from-global-cluster` for the cluster that takes over. It then stands alone and can write. The next plan does not join it again, but shows
  a warning until you remove `global.id`.
- **Upgrade inside a major version:** first raise `engine_version` in the joined Regions and apply, then in the writing one. AWS refuses the other order.
- **Upgrade to a new major version:** `aws neptune modify-global-cluster --global-cluster-identifier <id> --engine-version <version> --allow-major-version-upgrade`, then raise
  `engine_version` in all calls. Do not start it with one call of the module. The Neptune guide has no full steps for this: test it first.
- **During that upgrade AWS does not take your parameter groups.** Until you raise `engine_version`, apply **and restart every instance**, your `parameters` and the audit log
  are off, and so are streams. AWS does not describe the effect on streams, so **read the change stream to its end first**.
- **Taking `global.create` away ends the global database.** The clusters stay and stand alone, and the others no longer get new data. The provider takes the clusters
  out **before** AWS checks `deletion_protection`. So never remove it by accident.
- **Before you remove a call or run `terraform destroy`:** set `deletion_protection = false` in the calls and apply. Then delete the joined Regions first. In one
  `terraform destroy` this is the order. After a failover, switch back first: AWS removes the writing cluster last.
- **`deletion_protection` does not keep a cluster in the global database.** The provider first takes it out, and only then AWS refuses the delete. The data is safe, but the cluster stands
  alone, gets no new data, and AWS cannot add it again. For a joined Region the next plan shows a warning: make a new call with another `name`. For the first cluster no plan shows it: look with
  `aws neptune describe-global-clusters`. If it was taken out, every Region stands alone: delete the empty global database (`aws neptune modify-global-cluster --no-deletion-protection`, then `delete-global-cluster`), apply the first call, which makes it again, and
  make new clusters for the other Regions.

#### Neptune Analytics

A graph of Neptune Analytics holds its data in memory, for PageRank, communities, shortest paths, similar nodes and vector search. It is separate from the cluster, and only speaks openCypher.

**You make the graph with the AWS CLI, and give its ID to the module.** The module adds the private endpoint, the IAM policies, the alarms and the role for an import. Terraform does not make the graph yet, because
the provider only has the old size setting that AWS deprecated on 2026-11-27, and not the new `computeConfiguration`
([issue 51456](https://github.com/hashicorp/terraform-provider-aws/issues/51456)). When it has it, a later version can make the graph itself, and entries with an `id` stay as they are.

| | Provisioned graph | Graph session |
| --- | --- | --- |
| `type` in the module | `provisioned` (default) | `session` |
| For | Steady work, large graphs, the same speed for each query | Work now and then, tests, many small graphs |
| Size | 16 to 24576 units (m-NCU) of 1 GiB, as far as AWS offers it | 4 or 8 units (s-NCU) of 1 GiB. Grows to the double for a while |
| You pay | For its size in every hour, also when nobody asks | For the memory in use while it runs, and for the storage. It stops after 15 minutes without a query |
| After a stop | You start it by hand | The next query starts it, in under 20 seconds. The app needs `neptune-graph:StartGraph`: the policies of the module have it for `session` |
| Standby copies (`--replica-count`) | 0 to 2 | None. AWS starts a session again by itself |
| Private endpoint, own key, deletion protection, vector search | Yes | Yes |
| Snapshots | By hand, and one at the delete | **None** |
| Import task | Yes | **No.** Load with a query. `analytics_import_policy_json` leaves sessions out |
| Alarms | Always | Only while it runs. A stopped session sends no metrics, and no alarm fires |

See [graph types](https://docs.aws.amazon.com/neptune-analytics/latest/userguide/gettingStarted-graph-types.html). **A standby copy costs as much as the graph itself:** with one you pay double, with two three times. It takes over
from another zone when the graph fails. Without `--replica-count`, AWS makes one.

##### 1. Make the graph

You need an AWS CLI from 2026-11-27 or later, because older ones do not know `--compute-configuration`. The first graph of an account also needs `iam:CreateServiceLinkedRole` for `neptune-graph.amazonaws.com`.
Take `<cluster name>-<label>` as the name. It has at most 63 lowercase letters, digits and single `-`, and does not start with `g-`.

**A provisioned graph:**

```bash
aws neptune-graph create-graph \
  --region eu-central-1 \
  --graph-name shop-prod-graph-similar \
  --compute-configuration '{"provisionedGraph":{"memory":32}}' \
  --replica-count 1 \
  --vector-search-configuration '{"dimension":384}' \
  --kms-key-identifier arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111 \
  --deletion-protection \
  --no-public-connectivity \
  --tags Application=shop,Environment=prod,Name=shop-prod-graph-similar,ManagedBy=AWS-CLI \
  --query id --output text

aws neptune-graph wait graph-available --region eu-central-1 --graph-identifier g-0123456789
```

**A graph session** is the same, without `--replica-count`, and with another size:

```bash
aws neptune-graph create-graph \
  --region eu-central-1 \
  --graph-name shop-prod-graph-fraud \
  --compute-configuration '{"graphSession":{"minMemory":4}}' \
  --vector-search-configuration '{"dimension":384}' \
  --kms-key-identifier arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111 \
  --deletion-protection \
  --no-public-connectivity \
  --tags Application=shop,Environment=prod,Name=shop-prod-graph-fraud,ManagedBy=AWS-CLI \
  --query id --output text
```

- The name, the key, the number of standby copies and the vector dimension can never change. Leave out `--vector-search-configuration` when you do not search by vectors.
- Without `--kms-key-identifier`, AWS uses a key that it owns.
- Sessions are not in every Region: see the [limits](https://docs.aws.amazon.com/neptune-analytics/latest/userguide/analytics-limits.html).

##### 2. Give the ID to the module

```hcl
analytics_graphs = {
  similar = { id = "g-0123456789" }
  fraud   = { id = "g-9876543210", type = "session" }
}
```

- **The graph must be in the account and Region of the cluster.** The module does not look it up. A wrong ID fails when the private endpoint is made. Without one, nothing notices it.
- The private endpoint is in the subnets of the cluster and has its security groups, or its own `subnet_ids` and `security_group_ids`. For a public graph, set `private_endpoint = false`.
- The security group must allow **TCP port 443** from the app. The cluster needs only 8182, so add it.
- It takes 1 to 6 subnets. An interface endpoint of AWS takes one subnet in each zone: if yours has two in a zone, set `subnet_ids` of the graph.
- Every change of the endpoint makes a new one, with an outage of some minutes. Subnets of another VPC also work in one apply.
- There is one private endpoint for each graph in a VPC. Several graphs in one VPC are fine. If somebody has already made it by hand, see [What can fail](#what-can-fail).
- Whoever runs Terraform needs `ec2:CreateVpcEndpoint`, `ec2:ModifyVpcEndpoint`, `ec2:DescribeVpcEndpoints`, `ec2:DescribeVpcs`, `ec2:DescribeVpcAttribute`, `ec2:DescribeSubnets`, `ec2:DescribeSecurityGroups`,
  `ec2:DescribeAvailabilityZones` and `route53:AssociateVPCWithHostedZone`. The VPC needs `enableDnsSupport` and `enableDnsHostnames`, or the host name does not lead to the endpoint.
- The role of the app gets `analytics_reader_policy_json["<label>"]`, or `analytics_writer_policy_json["<label>"]` to read and write. A graph always wants IAM: `iam_login` is only for the cluster.
- The app uses the AWS SDK for `neptune-graph` with the ID, or the host name in `analytics_endpoints`.

##### 3. Fill it

| You have | Way | Graph |
| --- | --- | --- |
| Some files in S3, about 2.5 GB for each 128 units in one request, or changes from time to time | `CALL neptune.load(...)` in a query | Both types |
| Many files in S3 | `start-import-task` into the empty graph | Provisioned |
| A Neptune cluster or snapshot with more than 25 GB | `create-graph-using-import-task`. It makes a **new** graph, so do this in place of step 1 | Provisioned |
| A smaller cluster | [Export](https://docs.aws.amazon.com/neptune/latest/userguide/neptune-data-export.html) it to files, then one of the first two ways | |

`analytics_import` makes the role for the second way. It costs nothing, and can go after the import. The third way needs a role of your own, see below.

**Files from S3 into the empty graph.** The bucket must be in the same Region. The graph answers no query until the import is done:

```bash
aws neptune-graph start-import-task \
  --region eu-central-1 \
  --graph-identifier g-0123456789 \
  --source s3://shop-prod-graph-files/similar/ \
  --format CSV \
  --role-arn <analytics_import_role_arn>

aws neptune-graph get-import-task --region eu-central-1 --task-identifier <task ID>
```

Whoever runs this needs `analytics_import_policy_json`. `neptune.load` needs no such role: it reads S3 with the rights of the caller, and the role of the caller must also trust `neptune-graph.amazonaws.com`.

**From a cluster or snapshot.** AWS makes a clone, writes it to your bucket, and makes a new provisioned graph from it. The cluster goes on as before. Only property graphs work, not RDF.

```bash
aws neptune-graph create-graph-using-import-task \
  --region eu-central-1 \
  --graph-name shop-prod-graph-similar \
  --source <arn of the cluster or snapshot> \
  --role-arn <ARN of your role> \
  --min-provisioned-memory 32 --max-provisioned-memory 32 \
  --replica-count 1 \
  --vector-search-configuration '{"dimension":384}' \
  --kms-key-identifier arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111 \
  --deletion-protection \
  --no-public-connectivity \
  --tags Application=shop,Environment=prod,Name=shop-prod-graph-similar,ManagedBy=AWS-CLI \
  --import-options '{"neptune":{"s3ExportPath":"s3://shop-prod-graph-files/export/","s3ExportKmsKeyId":"<ARN of the key of the bucket>"}}' \
  --query '[taskId,graphId]' --output text
```

- This command has no `--compute-configuration`. Its size settings are not deprecated.
- When `get-import-task` says that it is done, put the graph ID into the module as in step 2.
- **Make a role for this one move**, with `security/iam/role`, and delete it afterwards. `analytics_import` is not enough. AWS wants:
  - Trust for `export.rds.amazonaws.com` and `neptune-graph.amazonaws.com`.
  - The policies `AmazonS3FullAccess`, `NeptuneFullAccess` and `AmazonRDSFullAccess`. AWS gives no smaller list.
  - On the key of the bucket and the key of the cluster: `kms:DescribeKey`, `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey`, `kms:CreateGrant`, `kms:ListGrants` and `kms:RevokeGrant`.
- Whoever runs this needs `neptune-graph:CreateGraphUsingImportTask`, `neptune-graph:TagResource`, and `iam:PassRole` for this role. `analytics_import_policy_json` is only for `start-import-task`.
- Delete the exported files afterwards.

**The role of `analytics_import`:**

| Statement | With | Actions | On |
| --- | --- | --- | --- |
| `ListFiles`, `ReadFiles` | Always | `s3:ListBucket`, `s3:GetBucketLocation`, `s3:GetObject` | This bucket |
| `DecryptFiles` | `kms_key_arn` | `kms:Decrypt` | This key |

The trust has no `aws:SourceAccount` condition: AWS shows none for this role.

##### 4. Change its size, or delete it

**Another size**, or from one type to the other. The graph keeps its ID and data. AWS refuses a size that is too small for the data:

```bash
aws neptune-graph update-graph --region eu-central-1 --graph-identifier g-0123456789 \
  --compute-configuration '{"provisionedGraph":{"memory":64}}'
```

After a change of the type, also change `type` in the module, so that the apps may start a session.

**Delete:** first remove the entry from `analytics_graphs` and apply, because AWS keeps a graph that has a private endpoint. Then:

```bash
aws neptune-graph update-graph --region eu-central-1 --graph-identifier g-0123456789 \
  --compute-configuration '{"provisionedGraph":{"memory":64}}' --no-deletion-protection

aws neptune-graph wait graph-available --region eu-central-1 --graph-identifier g-0123456789

aws neptune-graph delete-graph --region eu-central-1 --graph-identifier g-0123456789 --no-skip-snapshot
```

- The graph is busy for a while after `update-graph`, so wait before you delete it.
- `update-graph` always wants `--compute-configuration`, also when you change something else. Give the size that the graph has.
- `--no-skip-snapshot` keeps a last snapshot, which costs money until you delete it. A session has none: take `--skip-snapshot`, and its data is gone.
- **Removing the entry, or `terraform destroy`, never deletes the graph.** It goes on and costs money until you delete it.
- **There are no automatic backups.** For a provisioned graph: `aws neptune-graph create-graph-snapshot --graph-identifier <id> --snapshot-name <name>`.
- AWS does its maintenance when it wants, once or twice in a month, with some seconds of outage. There is no window.

#### Backup and restore

- Automatic backups are always on, 7 days by default, 1 to 35. **They are deleted together with the cluster.** The final snapshot stays.
- **From a snapshot:** make a new call of the module with another `name` and `restore = { snapshot_id = "..." }`, then point the app to it. The backup and maintenance windows
  come only with the second apply, because the provider does not send them with a restore.
- With `encryption = "aws_key"`, the new cluster keeps **the key of the snapshot**. A snapshot without encryption needs `customer_key`; otherwise
  the apply stops with a message.
- A snapshot of another account that is encrypted must be copied first.
- **To a point in time:** the provider cannot do it for Neptune. Use `aws neptune restore-db-cluster-to-point-in-time`, make a snapshot of the result, and restore that one with the module.
- **The final snapshot is `<cluster name>-final`.** If one with this name exists from an earlier delete, AWS refuses the delete, after the instances are gone. Delete or copy the old
  one first, or set `final_snapshot = false` and apply.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Connect the networks, with `network/vpc-peering` or `network/transit-gateway/hub`, and allow the port. Make a role in this account with one of the policies that the other account may assume. See `partner_role` in the complete example |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | `global`: one more call in each Region, see [Global database](#global-database) |

A Neptune cluster has no resource policy, so another account always comes through a role. The same is true for a graph of `analytics_graphs`. From another VPC it also needs a private hosted zone:
see the [steps](https://docs.aws.amazon.com/neptune-analytics/latest/userguide/gettingStarted-connecting-different-VPC.html). A graph cannot be copied to another Region.

#### Lifecycle and recreation

| Change | What happens |
| --- | --- |
| `cluster_name`, `port`, `encryption`, `kms_key_arn`, and `application`, `environment` or `name` without `cluster_name` | **The plan stops with a message, and nothing is touched.** AWS or the provider would need a new, empty cluster |
| `application`, `environment` or `name`, with `cluster_name` set to the old name | The cluster stays. Tags change in place, and alarms, alerts and the scaling policy are made new. This is the way to change `name` |
| `subnet_ids` of another VPC | AWS refuses it |
| `restore`, `global.id` for a running cluster | Ignored. For `global.id` the plan shows a warning |
| `public_access` | **Every instance is replaced**, the data stays |
| Label in `instances` | The old instance is deleted, a new one is made |
| Label or `id` in `analytics_graphs` | A new private endpoint, new policies and alarms. The graph itself is never touched |
| Private endpoint of a graph | Any change makes a new one |
| Label or `type` in `endpoints` | A new endpoint with a new host name |
| `instance_class` | In the maintenance window, or at once with `updates.immediately`. Each instance has a short outage. Until the window, each plan shows the change again |
| `engine_version`, `iam_login` | At once, with a restart |
| `parameters`, audit log | After you restart the instances |
| From serverless to a fixed size | In place. Keep `serverless` in the code, or set `serverless = {}` if you had none: AWS does not forget the range, and each plan would show it |
| Everything else | In place, at once |

**How to move to another name, key, port or VPC:** make a snapshot of the old cluster, restore it with a new call of the module, move the apps, and delete the old call. Writes after the snapshot are lost, so
stop them first. The new call can have another `kms_key_arn` than the snapshot.

Why the plan stops: `deletion_protection` keeps the cluster, but Terraform deletes the instances first, and AWS allows that. A small change of the name would be an
outage. For this check the module ignores changes of these arguments in the provider and compares them itself.

**Import:** give `encryption` and `kms_key_arn` as the cluster has them. A cluster with your own key that you import with `encryption = "aws_key"` is not noticed.

#### Argument coverage

Every argument of the Neptune resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_neptune_cluster` | `cluster_identifier` | `application`, `environment`, `name`, or `cluster_name` |
| | `engine_version`, `port`, `kms_key_arn`, `deletion_protection` | Same name |
| | `allow_major_version_upgrade`, `storage_type` | `updates.allow_major`, `io_optimized` |
| | `apply_immediately` | Always `true`: AWS changes the cluster at once anyway, and the provider would wait for the window |
| | `backup_retention_period`, `preferred_backup_window`, `preferred_maintenance_window` | `backup_retention_days`, `backup_window`, `maintenance_window` |
| | `skip_final_snapshot`, `final_snapshot_identifier` | `final_snapshot` |
| | `snapshot_identifier` | `restore` |
| | `global_cluster_identifier` | `global.id` |
| | `iam_database_authentication_enabled`, `iam_roles` | `iam_login`, `associated_roles` |
| | `enable_cloudwatch_logs_exports` | `logs` |
| | `vpc_security_group_ids` | `security_group_ids` |
| | `network_type` | Always `IPV4`, see [Not covered](#not-covered) |
| | `serverless_v2_scaling_configuration` | `serverless` |
| | `storage_encrypted`, `copy_tags_to_snapshot`, `engine` | Always on, always on, always `neptune` |
| | `neptune_*_parameter_group_name`, `neptune_subnet_group_name` | The groups of the module |
| | `availability_zones`, `replication_source_identifier`, `cluster_identifier_prefix`, `timeouts` | Not used, see [Not covered](#not-covered) |
| `aws_neptune_cluster_instance` | `identifier`, `instance_class`, `promotion_tier` | `instances`, `instance_class` |
| | `publicly_accessible`, `auto_minor_version_upgrade`, `apply_immediately`, `preferred_maintenance_window`, `port` | `public_access`, `updates.auto_minor`, `updates.immediately`, `maintenance_window`, `port` |
| | `availability_zone` | The zones of `subnet_ids`, only when the instance is made |
| | `engine_version`, `preferred_backup_window`, `skip_final_snapshot`, `identifier_prefix`, `timeouts` | Not used, see [Not covered](#not-covered) |
| `aws_neptune_cluster_endpoint` | All | `endpoints` |
| `aws_neptune_cluster_parameter_group`, `aws_neptune_parameter_group` | `family`, `parameter` | `engine_version`, `parameters`, `logs` |
| `aws_neptune_subnet_group` | `subnet_ids` | Same name |
| `aws_neptune_global_cluster` | `source_db_cluster_identifier`, `deletion_protection` | This cluster, `deletion_protection` |
| | `engine`, `engine_version`, `storage_encrypted` | Not used: they come from the cluster |
| `aws_neptune_event_subscription` | `sns_topic_arn`, `event_categories`, `enabled`, `source_type`, `source_ids` | `alerts`, only for the own cluster and instances |
| `aws_neptunegraph_private_graph_endpoint` | `graph_identifier`, `vpc_id`, `subnet_ids`, `vpc_security_group_ids` | `analytics_graphs`, `subnet_ids`, `security_group_ids` |
| All | `tags` | `tags` plus the governance tags. The global database and private endpoints have none |
| All | `region` | Not an input: the Region of the provider |

#### Not covered

| Left out | Reason |
| --- | --- |
| `aws_neptune_cluster_snapshot` | A manual snapshot is an action, not a setting. The final snapshot and `restore` are covered |
| A graph for analysis without a cluster | The module always makes the cluster |
| `aws_neptunegraph_graph` | It can only send a size setting that AWS has deprecated. See [Neptune Analytics](#neptune-analytics) |
| `timeouts` of `aws_neptunegraph_private_graph_endpoint` | The provider waits 30 minutes |
| Export of a graph to S3 | An action, not a setting: `aws neptune-graph start-export-task` |
| `aws_neptune_engine_version`, `aws_neptune_orderable_db_instance` | Lookups that are not needed. A version that has ended is no longer in them, and every plan would stop |
| IPv6 (`network_type = "DUAL"`) | Apps in a VPC reach the cluster with IPv4. A second kind of address needs its own ranges and rules |
| Other pauses for auto scaling | Few need it. The pause between two steps is 300 seconds, the default of AWS. Neptune can only follow the CPU |
| `availability_zones` | The provider makes a new cluster for a change, and AWS spreads the storage itself |
| `replication_source_identifier` | A copy from another cluster. `global` does this and stays in sync |
| `engine_version`, `preferred_backup_window` of an instance | AWS says that they have no effect: the cluster decides |
| `skip_final_snapshot` of an instance | The data belongs to the cluster |
| `*_prefix` | Names are fixed, so that you recognize them |
| `timeouts` | The provider waits 90 to 120 minutes |
| The `debug` level of the slow query log | `info` has the query and its times. `debug` adds counters of the storage |
| A role for S3 | It belongs to your bucket. The complete example makes one with `security/iam/role` |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Restore to a point in time, clone | `aws neptune restore-db-cluster-to-point-in-time` | See [Backup and restore](#backup-and-restore) |
| Restart, failover, stop and start | `aws neptune reboot-db-instance`, `failover-db-cluster`, `stop-db-cluster`, `start-db-cluster` | A stopped cluster starts again after 7 days. A cluster of a global database cannot stop alone |
| New name for a cluster | `aws neptune modify-db-cluster --new-db-cluster-identifier` | The provider makes a new cluster instead, so the plan stops |
| Serverless platform version | AWS picks the default for a new cluster | Nothing to do |
| Delete a cluster together with its readers of auto scaling | Delete them by hand first, see [Auto scaling](#auto-scaling) | The provider deletes only what it made |
| A graph of Neptune Analytics, its size, standby copies, key and deletion protection | The commands in [Neptune Analytics](#neptune-analytics) | Deletion protection on, not public |
| Snapshot of a graph, restore | `aws neptune-graph create-graph-snapshot`, `restore-graph-from-snapshot` | Make one before a large change |
| Stop and start a provisioned graph | `aws neptune-graph stop-graph`, `start-graph` | A stopped one costs 10 percent |
| Blue/green upgrade | The [CloudFormation solution](https://docs.aws.amazon.com/neptune/latest/userguide/neptune-BG-deployments.html) of AWS | For a major upgrade with little downtime. Afterwards the new cluster is not in Terraform |

#### What Terraform does not show

- Readers of auto scaling, and which instance writes.
- Security groups of the private endpoint of a graph that somebody changed by hand.
- Parameters that wait for a restart: `aws neptune describe-db-clusters`, field `DBClusterParameterGroupStatus`.
- The state of loads, imports, streams and queries, and what is in a graph.

#### What can fail

| What | How you notice it | What to do |
| --- | --- | --- |
| The app cannot connect | Timeout | Allow the port in both security groups. From the internet also `public_access` |
| The app is refused | `AccessDeniedException` | Give the role one of the policies, and sign the request for the Region of the cluster |
| The first cluster in the account | Error about a service-linked role | `iam:CreateServiceLinkedRole` for the role that runs Terraform |
| The size is not in this Region or zone | The apply fails | Another `instance_class`, or subnets in other zones |
| The key is disabled or its policy changes | **The cluster stops, and only a backup brings it back** | Never disable the key. Keep the deletion window of the key long |
| The app cannot reach a graph for analysis | Timeout | Allow port **443** in the security group of the private endpoint |
| The apply fails when it makes the private endpoint of a graph | Error of the apply | Check the ID, that the graph is in this account and Region, and the rights in [step 2](#2-give-the-id-to-the-module) |
| The private endpoint exists already: somebody made it by hand, or an apply stopped after AWS had started it | Error of the apply | `aws neptune-graph delete-private-graph-endpoint --graph-identifier <id> --vpc-id <vpc>`, then apply. An import into Terraform does not help: AWS does not return the security groups, so the next plan replaces it |
| The first query to a stopped session is slow or times out | Timeout after a pause | Let the client wait at least 20 seconds, and try again in the app: AWS refuses the automatic retry of its SDK |
| An import into a graph fails | `aws neptune-graph get-import-task`, and the log group `/aws/neptune/import-task-logs/` | AWS makes this log group without an end date and without your key. Set both by hand |
| An instance fails | Alarms, `alerts` with `failover` | With a reader AWS switches over. Apps must connect again and look up the host name again |
| Memory of a query runs out | `OutOfMemoryException` in the app | A larger instance, or a smaller query |
| Replica lag | Alarm `replica_lag` | The same size for all instances. For serverless, a higher `min_capacity` or `promotion_tier` 0 or 1 |
| The log group is there again after logs are off | Costs in CloudWatch | Neptune wrote once more before it stopped. Delete the group `/aws/neptune/<name>/<type>` |
| `terraform destroy` stops | `deletion_protection`, readers of auto scaling, or an old final snapshot | **Your instances are already gone then.** Set `deletion_protection = false` and apply first. See [Auto scaling](#auto-scaling), [Global database](#global-database) and [Backup and restore](#backup-and-restore) |

#### Quotas

| Quota | Value | Can be raised |
| --- | --- | --- |
| Clusters in a Region, together with RDS | 40 | Yes |
| Instances in a Region, together with RDS | 40, fewer in some Regions | Yes |
| Readers in a cluster | 15 | No |
| Own endpoints in a cluster | 5 | Not confirmed |
| Cluster parameter groups, parameter groups, subnet groups in a Region, together with RDS | 50 each, fewer in some Regions. Each call needs one of each | Yes |
| Roles of a cluster | 5 | The plan stops above 5 |
| Event subscriptions in a Region, together with RDS | 20. Each alert needs up to two | Yes |
| Size of a cluster | 128 TiB | No |
| Subnets, security groups of a private endpoint of a graph | 6, 10 | No |
| Provisioned graphs in a Region | 10 | Yes |
| Graph sessions in a Region, and running at the same time | 25, and 10 | Yes |

See [Neptune limits](https://docs.aws.amazon.com/neptune/latest/userguide/limits.html) and [RDS quotas](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_Limits.html).

### Security & Compliance Guardrails

- **Every query needs an IAM identity** with a right on this cluster.
- **Encryption cannot be off**, at rest or in transit.
- **Never public by default**, and never public without IAM login. The module opens no port and makes no security group.
- **Deletion protection and a final snapshot** are on.
- **The audit log has the whole query**, also the values in it. Think about who may read the log group.
- The scanner `trivy` reports `AWS-0075` (audit log) for the cluster, and the code skips it: logs are off by default in every module. Turn them on with `logs`.

#### Encryption

| `encryption` | Key | `kms_key_arn` |
| --- | --- | --- |
| `customer_key` (default) | Yours | Needed |
| `aws_key` | `aws/rds` of the account | Must be left out |

- `encryption` counts for the data, backups, snapshots and the log groups. There is no `off`.
- A graph of Neptune Analytics has the key that you give to the AWS CLI. This setting does not reach it.
- **Your key can never change** for a running cluster. See [Lifecycle and recreation](#lifecycle-and-recreation).
- Whoever runs Terraform needs these rights on the key: `kms:DescribeKey`, `kms:CreateGrant`, `kms:Encrypt`, `kms:Decrypt`, `kms:GenerateDataKey`,
  `kms:GenerateDataKeyWithoutPlaintext`, `kms:ReEncryptFrom` and `kms:ReEncryptTo`. A key of `security/kms` lets IAM policies of the account decide.
- The key policy needs more statements only for these. The complete example has all of them:

| For | Principal | Actions |
| --- | --- | --- |
| `logs` | `logs.<region>.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:DescribeKey`, with the encryption context of the log group |
| The key of the topic for `alarms` | `cloudwatch.amazonaws.com` | `kms:Decrypt`, `kms:GenerateDataKey` |
| The key of the topic for `alerts` | `events.rds.amazonaws.com` | `kms:Decrypt`, `kms:GenerateDataKey` |

- **In transit:** Neptune and Neptune Analytics take only TLS 1.2 and newer. There is nothing to set.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | `deletion_protection`, on by default, also for the global database. A graph for analysis has its own, in the command that makes it. It does not protect single instances |
| Backup and recovery | Automatic backups for 7 days, and a final snapshot. They cannot be off. A restore makes a new cluster. A graph for analysis has none: make snapshots by hand |
| KMS encryption | Your key by default, or the AWS key. Never off |
| Encryption in transit | Always TLS |
| Logs | `logs` for audit and slow queries, off by default, 3 days, with the key of the module |
| Alarms and alerts | `alarms` and `alerts`, off by default |
| IAM | IAM login on by default, with policies for readers, writers and loads. The module makes a role only for `analytics_import` |
| Public access | `public_access`, off by default. For a graph for analysis, the commands here have `--no-public-connectivity` |
| High availability | Two instances in two zones by default. The storage is always in three zones. `global` for other Regions. A provisioned graph for analysis can have standby copies |
| Secrets | None: Neptune has no passwords |
| Cost | Each instance costs money for each hour. Storage never gets smaller. Logs end after 3 days. A graph for analysis costs money until you delete it with the AWS CLI |

#### Logs

- `audit` has every query, who sent it and from where. `slowquery` has queries that take longer than `neptune_slow_query_log_threshold`, 5 seconds by default.
- The log groups are `/aws/neptune/<cluster name>/audit` and `/slowquery`.
- **On a running cluster, the audit log starts only after a restart of every instance.** The slow query log starts at once.
- Neptune cannot send logs to CloudWatch in China. The plan stops there.

#### Alarms

Off by default. `create = true` turns on every alarm with a default. Each one fires after 15 minutes.

| Key | Metric | Fires when | Default |
| --- | --- | --- | --- |
| `cpu` | `CPUUtilization` | The busiest instance is above it, in percent | 80 |
| `queued_requests` | `MainRequestQueuePendingRequests` | More requests wait | 100 |
| `replica_lag` | `ClusterReplicaLagMaximum` | A reader is more milliseconds behind | 1000 |
| `server_errors` | `TotalServerErrorsPerSec` | More errors inside Neptune in a second | 0 |
| `storage_left` | `VolumeBytesLeftTotal` | **Fewer** bytes are left | 10 TiB |
| `capacity` | `NCUUtilization` | More percent of `max_capacity`. Only with `db.serverless` | 90 |
| `surplus_credits` | `CPUSurplusCreditsCharged` | Extra CPU credits cost money. Only with `db.t3` and `db.t4g` | 0 |
| `cache_hit_ratio` | `BufferCacheHitRatio` | **Less** percent of reads come from memory. AWS names 99.9 | Only with a threshold |
| `client_errors` | `TotalClientErrorsPerSec` | More errors of the callers in a second | Only with a threshold |
| `free_memory` | `FreeableMemory` | **Fewer** bytes are free on one instance | Only with a threshold |
| `global_lag` | `GlobalDbProgressLag` | A Region is more milliseconds behind the writing one | Only with a threshold |

For each entry in `analytics_graphs`, the key starts with its label:

| Key | Metric | Fires when | Default |
| --- | --- | --- | --- |
| `<label>_storage` | `GraphStorageUsagePercent` | More percent of the memory for data is in use | 80 |
| `<label>_queued_requests` | `NumQueuedRequestsPerSec` | More requests wait. AWS: any value above zero means that the graph is at its limit | 0 |
| `<label>_throttled_requests` | `NumThrottledRequestsPerSec` | More requests are refused | 0 |
| `<label>_server_errors` | `NumOpenCypherServerErrorsPerSec` | More errors inside the service | 0 |
| `<label>_client_errors` | `NumOpenCypherClientErrorsPerSec` | More errors of the callers | Only with a threshold |
| `<label>_cpu` | `CPUUtilization` | More percent. AWS: high CPU alone is no problem | Only with a threshold |

- The defaults are our choice. AWS gives a number only for the cache.
- `global_lag` finds the metric by the name of the cluster, because two AWS pages name its dimensions differently.
- Neptune sends a metric only when it is not zero. No data means that all is well, except for `cpu`, `free_memory` and `storage_left`, which keep their last state.

#### Alerts

One entry sends events of AWS to an SNS topic, through a subscription of Neptune. The Neptune guide names no events on EventBridge.

| Source | `events` |
| --- | --- |
| Cluster | `failover`, `maintenance`, `notification` |
| Instances | `availability`, `backup`, `configuration change`, `creation`, `deletion`, `failover`, `failure`, `low storage`, `maintenance`, `notification`, `read replica`, `recovery`, `restoration` |

- Default: `availability`, `failover`, `failure`, `maintenance` and `notification`. A new minor version comes as `maintenance`.
- `failure` is the name that RDS uses. The Neptune page has the same events below `failover`.
- The topic must allow `events.rds.amazonaws.com`: with `integration/sns`, add the ARN of the cluster and of the instances to `publishers`. A FIFO topic does not work.
- AWS does not promise the order of the messages.
- There are no alerts for `analytics_graphs`: AWS documents no events of Neptune Analytics. CloudTrail records its changes.

#### Sandbox test

- Needs `us-east-1` with the zones `a`, `b` and `c`, and `us-west-2` with `a` and `b`. It takes hours and costs money: up to four clusters.
- It checks the defaults, an empty second plan, every optional part and back, the role for imports, a major upgrade, a public instance and a global database. It has no graph of Neptune Analytics, because Terraform cannot make one: make one by hand with the commands of the
  README, give its ID to `examples/complete`, and check the private endpoint, a query with the reader policy and the alarms. It sends no query, because that needs
  a client in the VPC.
- The KMS key is deleted after 7 days. The service-linked roles and the key `aws/rds` stay and cost nothing.

#### AWS references

- [Instances](https://docs.aws.amazon.com/neptune/latest/userguide/instance-types.html), [serverless](https://docs.aws.amazon.com/neptune/latest/userguide/neptune-serverless-capacity-scaling.html), [fault tolerance](https://docs.aws.amazon.com/neptune/latest/userguide/backup-restore-overview-fault-tolerance.html), [auto scaling](https://docs.aws.amazon.com/neptune/latest/userguide/manage-console-autoscaling.html), [endpoints](https://docs.aws.amazon.com/neptune/latest/userguide/feature-overview-endpoints.html)
- [Actions for queries](https://docs.aws.amazon.com/neptune/latest/userguide/iam-dp-actions.html), [resource format](https://docs.aws.amazon.com/neptune/latest/userguide/iam-data-resources.html), [encryption](https://docs.aws.amazon.com/neptune/latest/userguide/encrypt.html), [TLS](https://docs.aws.amazon.com/neptune/latest/userguide/security-ssl.html), [public endpoints](https://docs.aws.amazon.com/neptune/latest/userguide/neptune-public-endpoints.html)
- [Global database](https://docs.aws.amazon.com/neptune/latest/userguide/neptune-gdb-setup.html), [failover](https://docs.aws.amazon.com/neptune/latest/userguide/neptune-gdb-disaster-recovery.html), [deletion protection](https://docs.aws.amazon.com/neptune/latest/userguide/manage-console-instances-delete.html), [storage types](https://docs.aws.amazon.com/neptune/latest/userguide/storage-types.html)
- [Logs](https://docs.aws.amazon.com/neptune/latest/userguide/cloudwatch-logs.html), [metrics](https://docs.aws.amazon.com/neptune/latest/userguide/cw-metrics.html), [events](https://docs.aws.amazon.com/neptune/latest/userguide/event-lists.html), [topic policy](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_Events.GrantingPermissions.html), [encrypted topics](https://docs.aws.amazon.com/sns/latest/dg/sns-key-management.html)
- Neptune Analytics: [graph types](https://docs.aws.amazon.com/neptune-analytics/latest/userguide/gettingStarted-graph-types.html), [private endpoint](https://docs.aws.amazon.com/neptune-analytics/latest/userguide/gettingStarted-connecting-within-VPC.html), [import into a graph](https://docs.aws.amazon.com/neptune-analytics/latest/userguide/loading-data-existing-graph.html), [import from a cluster](https://docs.aws.amazon.com/neptune-analytics/latest/userguide/bulk-import-create-from-neptune.html), [load with a query](https://docs.aws.amazon.com/neptune-analytics/latest/userguide/batch-load.html), [IAM actions](https://docs.aws.amazon.com/service-authorization/latest/reference/list_amazonneptuneanalytics.html), [metrics](https://docs.aws.amazon.com/neptune-analytics/latest/userguide/monitoring-cw.html), [changes](https://docs.aws.amazon.com/neptune-analytics/latest/userguide/doc-history.html)

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 Neptune was in none of the AWS
lists of retired services, and none of the arguments in use was deprecated in the provider.

## Usage Examples

### Minimal Working Example

```hcl
module "graph" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/neptune?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "graph"
  engine_version     = "1.5.0.1"
  instance_class     = "db.serverless"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}
```

### Complete Production Example

1. `graph` uses every input except `serverless` and `restore`: two instances for the app, one for reports, readers that come and go, logs, alarms, alerts and a load from S3.
   It also has two graphs for analysis, `similar` and the session `fraud`, and the role to fill them. `import_operator_role` may start an import.
2. `graph_ireland` joins the global database from another Region.
3. `recommendations_role` is the app. `partner_role` lets a role of another account read. The networks must be connected for that, which is not part of the example.
4. `graph_test` is a small serverless cluster from a snapshot, public, but only for the address range of the office.

The bucket `shop-prod-graph-files`, the policies `company-baseline` and `company-boundary` and the snapshot `shop-test-graph` must exist before, and the two graphs `g-0123456789` and `g-9876543210`. All IDs are placeholders.

These cannot be combined: `global.create` with `global.id`; `global.id` with `restore` or `reader_auto_scaling`; `global` with `db.t3` or `db.t4g`; `public_access` with
`iam_login = false`.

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
  region = "eu-central-1"
}

provider "aws" {
  alias  = "ireland"
  region = "eu-west-1"
}

locals {
  account_id     = "111122223333"
  region         = "eu-central-1"
  engine_version = "1.5.0.1"
  graph_logs     = "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/neptune/shop-prod-graph"
  topic_arn      = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-graph-alerts"
}

data "aws_ec2_managed_prefix_list" "s3" {
  name = "com.amazonaws.${local.region}.s3"
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "main"
  cidr_block        = "10.20.0.0/16"
  encryption        = "aws_key"
  gateway_endpoints = { s3 = { enabled = true } }

  subnets = {
    public = { type = "public", cidr_blocks = { eu-central-1a = "10.20.0.0/24", eu-central-1b = "10.20.1.0/24", eu-central-1c = "10.20.2.0/24" } }
    app    = { type = "isolated", cidr_blocks = { eu-central-1a = "10.20.16.0/20", eu-central-1b = "10.20.32.0/20", eu-central-1c = "10.20.48.0/20" } }
    graph  = { type = "isolated", cidr_blocks = { eu-central-1a = "10.20.64.0/24", eu-central-1b = "10.20.65.0/24", eu-central-1c = "10.20.66.0/24" } }
  }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "recommendations"
  description = "Functions of the recommendations app"
  vpc_id      = module.vpc.id

  egress = {
    graph     = { security_group_id = module.graph_security_group.id, from_port = 8182 }
    analytics = { security_group_id = module.graph_security_group.id, from_port = 443 }
  }
}

module "graph_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "graph"
  description = "Neptune cluster of the recommendations app"
  vpc_id      = module.vpc.id

  ingress = {
    app       = { security_group_id = module.app_security_group.id, from_port = 8182 }
    analytics = { security_group_id = module.app_security_group.id, from_port = 443 }
  }

  egress = {
    s3 = { prefix_list_id = data.aws_ec2_managed_prefix_list.s3.id, from_port = 443 }
  }
}

module "fraud_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "graph-fraud"
  description = "Private endpoint of the fraud graph"
  vpc_id      = module.vpc.id

  ingress = {
    vpc = { cidr_ipv4 = "10.20.0.0/16", from_port = 443 }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "graph"

  service_principals = merge(
    {
      cloudwatch = {
        service            = "cloudwatch.amazonaws.com"
        actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
        encryption_context = { "aws:sns:topicArn" = local.topic_arn }
      }

      rds_events = {
        service            = "events.rds.amazonaws.com"
        actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
        encryption_context = { "aws:sns:topicArn" = local.topic_arn }
      }
    },
    {
      for type in ["audit", "slowquery"] : "logs_${type}" => {
        service            = "logs.${local.region}.amazonaws.com"
        actions            = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        encryption_context = { "aws:logs:arn" = "${local.graph_logs}/${type}" }
      }
    },
  )
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "graph-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms    = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:shop-prod-*"
    clusters  = "arn:aws:rds:${local.region}:${local.account_id}:cluster:shop-prod-graph"
    instances = "arn:aws:rds:${local.region}:${local.account_id}:db:shop-prod-graph-*"
  }
}

module "graph_load_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "graph-load"
  trusted_services = ["rds.amazonaws.com"]

  inline_policies = {
    read-graph-files = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          { Sid = "ListFiles", Effect = "Allow", Action = ["s3:ListBucket"], Resource = "arn:aws:s3:::shop-prod-graph-files" },
          { Sid = "ReadFiles", Effect = "Allow", Action = ["s3:GetObject"], Resource = "arn:aws:s3:::shop-prod-graph-files/*" },
        ]
      })
    }
  }
}

module "graph" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/neptune?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "graph-of-recommendations"
  cluster_name   = "shop-prod-graph"
  tags           = { Team = "recommendations" }
  engine_version = local.engine_version
  instance_class = "db.r6g.large"

  instances = {
    a       = {}
    b       = {}
    reports = { instance_class = "db.r6g.2xlarge", promotion_tier = 15 }
  }

  reader_auto_scaling = {
    max_readers = 6
    cpu_percent = 60

    schedules = {
      morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 3, max = 6 }
      evening = { expression = "cron(0 20 * * ? *)", timezone = "Europe/Berlin", min = 2, max = 3 }
    }
  }

  updates = {
    immediately = false
    auto_minor  = false
    allow_major = false
  }

  endpoints = {
    reports = { type = "any", instances = ["reports"] }
    apps    = { type = "reader", excluded_instances = ["reports"] }
  }

  subnet_ids            = module.vpc.subnet_ids["graph"]
  security_group_ids    = [module.graph_security_group.id]
  port                  = 8182
  public_access         = false
  encryption            = "customer_key"
  kms_key_arn           = module.kms.arn
  iam_login             = true
  associated_roles      = { load = module.graph_load_role.arn }
  io_optimized          = false
  backup_retention_days = 14
  backup_window         = "01:00-02:00"
  maintenance_window    = "sun:03:00-sun:04:00"
  deletion_protection   = true
  final_snapshot        = true
  global                = { create = true }

  parameters = {
    neptune_query_timeout            = "60000"
    neptune_slow_query_log_threshold = "2000"
    neptune_streams                  = "1"
    neptune_streams_expiry_days      = "3"
    neptune_result_cache             = "1"
  }

  logs = {
    create         = true
    types          = ["audit", "slowquery"]
    retention_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["queued_requests"]
    thresholds    = { cpu = 70, free_memory = 1073741824, global_lag = 60000 }
  }

  alerts = {
    operations = {
      sns_topic_arn = module.alerts.arn
      events        = ["failover", "failure", "maintenance", "notification", "recovery"]
      enabled       = true
    }
  }

  analytics_graphs = {
    similar = {
      id               = "g-0123456789"
      type             = "provisioned"
      private_endpoint = true
    }

    fraud = {
      id                 = "g-9876543210"
      type               = "session"
      subnet_ids         = module.vpc.subnet_ids["app"]
      security_group_ids = [module.fraud_security_group.id]
    }
  }

  analytics_import = {
    bucket_arn               = "arn:aws:s3:::shop-prod-graph-files"
    kms_key_arn              = module.kms.arn
    managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
    permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/company-boundary"
  }
}

module "vpc_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.30.0.0/16"
  encryption  = "aws_key"

  subnets = {
    graph = { type = "isolated", cidr_blocks = { eu-west-1a = "10.30.64.0/24", eu-west-1b = "10.30.65.0/24" } }
  }
}

module "graph_security_group_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "graph"
  description = "Neptune cluster of the recommendations app"
  vpc_id      = module.vpc_ireland.id

  ingress = {
    vpc = { cidr_ipv4 = "10.30.0.0/16", from_port = 8182 }
  }
}

module "kms_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "graph-ireland"
}

module "graph_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/neptune?ref=<version>"
  providers = { aws = aws.ireland }

  application        = "shop"
  environment        = "prod"
  name               = "graph-ireland"
  engine_version     = local.engine_version
  instance_class     = "db.r6g.large"
  subnet_ids         = module.vpc_ireland.subnet_ids["graph"]
  security_group_ids = [module.graph_security_group_ireland.id]
  kms_key_arn        = module.kms_ireland.arn
  global             = { id = module.graph.global_id }

  parameters = {
    neptune_query_timeout       = "60000"
    neptune_streams             = "1"
    neptune_streams_expiry_days = "3"
  }
}

module "recommendations_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "recommendations"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"]

  inline_policies = {
    use-graph  = { json = module.graph.writer_policy_json }
    load-graph = { json = module.graph.loader_policy_json }
    analyze    = { json = module.graph.analytics_reader_policy_json["similar"] }
    find-fraud = { json = module.graph.analytics_writer_policy_json["fraud"] }
  }
}

module "import_operator_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "graph-import"

  trusted_principals = {
    data-team = { arns = ["arn:aws:iam::${local.account_id}:role/data-team"] }
  }

  inline_policies = {
    import-graphs = { json = module.graph.analytics_import_policy_json }
  }
}

module "partner_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "partner-reads-graph"

  trusted_principals = {
    reports = { arns = ["arn:aws:iam::444455556666:role/reports"] }
  }

  inline_policies = {
    read-graph = { json = module.graph.reader_policy_json }
  }
}

module "office_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "graph-test"
  description = "Neptune test cluster, only from the office"
  vpc_id      = module.vpc.id

  ingress = {
    office = { cidr_ipv4 = "203.0.113.0/24", from_port = 8182 }
  }
}

module "graph_test" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/neptune?ref=<version>"

  application         = "shop"
  environment         = "dev"
  name                = "graph-test"
  engine_version      = local.engine_version
  instance_class      = "db.serverless"
  instances           = { a = {} }
  serverless          = { min_capacity = 1, max_capacity = 4 }
  subnet_ids          = module.vpc.subnet_ids["public"]
  security_group_ids  = [module.office_security_group.id]
  public_access       = true
  encryption          = "aws_key"
  deletion_protection = false
  final_snapshot      = false
  restore             = { snapshot_id = "shop-test-graph" }
}

output "graph_endpoints" {
  description = "Host names for the app: the writer, all readers and the own endpoints."
  value       = { writer = module.graph.endpoint, readers = module.graph.reader_endpoint, custom = module.graph.custom_endpoints }
}

output "analytics" {
  description = "Host name of each graph for analysis, and the role for an import."
  value       = { endpoints = module.graph.analytics_endpoints, import_role = module.graph.analytics_import_role_arn }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | First part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. Cannot change for a running cluster. | `string` | **Required** | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. Cannot change for a running cluster. | `string` | **Required** | Yes |
| `name` | Last part of the name `<application>-<environment>-<name>`. Lowercase letters, digits and -. Cannot change for a running cluster. | `string` | **Required** | Yes |
| `cluster_name` | Own name of the cluster, for when `<application>-<environment>-<name>` is too long. AWS allows 63 characters, and the label of each instance and endpoint is added to it. It is part of the host names. Cannot change for a running cluster. | `string` | `null` | No |
| `tags` | Additional tags of all resources. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `engine_version` | Version of Neptune with all four parts, such as 1.5.0.1. 1.4.8.1 or newer: AWS ends all older ones by 2027-10-27. A higher version starts the upgrade with the apply, with an outage of up to some minutes. AWS installs patches by itself: raise this value to the running version then, see the README. | `string` | **Required** | Yes |
| `updates` | immediately: change the instances at once, for example a new instance_class, with a short outage of each one; false waits for the maintenance window. Changes of the cluster itself always start at once. auto_minor: AWS installs new minor versions, such as from 1.4.8 to 1.4.9, in the maintenance window, and you raise engine_version after each one; not in a global database. Patches come in any case. allow_major: allows a step to a new major version, such as from 1.4 to 1.5, which AWS refuses without it. All off by default. | `object({...})` | `{}` | No |
| `instance_class` | Size of the instances: db.serverless, or a fixed size such as db.r8g.large. db.t3.medium and db.t4g.medium are for tests. You pay for each instance and hour, also without traffic. Serverless is not in every Region. | `string` | **Required** | Yes |
| `instances` | Instances of the cluster by your own label, 1 to 16. By default two, in two zones: one writes, the other reads and takes over when the first one fails. AWS decides which one writes. instance_class: another size than the others. promotion_tier: 0 to 15, the lowest takes over first; serverless readers in 0 and 1 (default) keep the size of the writer. {} only with global.id: a copy of the data without any instance. | `map(object({...}))` | `{ a = {}, b = {} }` | No |
| `serverless` | Smallest and largest size of each serverless instance, in capacity units (NCU) of 2 GiB of memory: min_capacity 1 to 128, max_capacity 2.5 to 128. 1 and 16 when an instance is db.serverless and you set nothing. You pay at least min_capacity for each instance, all the time. When you change back to fixed sizes, leave it here. | `object({...})` | `null` | No |
| `reader_auto_scaling` | AWS adds and removes readers by their CPU, off by default. max_readers counts all readers, also those in instances, which always stay. cpu_percent: the target for the average of all readers. Needs two instances. Not with global.id. New readers are not in Terraform: delete them before you delete the cluster, see the README. schedules: another min and max number of readers at the time in expression, such as cron(0 7 ? * MON-FRI *), in timezone, by a label of yours. | `object({...})` | `null` | No |
| `endpoints` | More host names by your own label, at most 5, each for a part of the instances. type: reader (default) or any. instances: only these labels of instances. excluded_instances: all but these, also new ones and those of auto scaling. A change of the label or type makes a new one. | `map(object({...}))` | `{}` | No |
| `subnet_ids` | Private subnets, all in one VPC and in at least two zones, better three. The instances spread over their zones in the order of the list. Subnets of another VPC need a new cluster. | `list(string)` | **Required** | Yes |
| `security_group_ids` | Your security groups for the cluster. They must allow the port from the apps, TCP 8182 by default, and TCP 443 for the private endpoints of analytics_graphs. The module opens nothing itself. | `list(string)` | **Required** | Yes |
| `port` | TCP port of the cluster, 1150 to 65535. Cannot change for a running cluster. | `number` | `8182` | No |
| `public_access` | Gives every instance a public address, off by default. Needs iam_login and subnets with a route to an internet gateway. Your security group still decides who can connect: never open it to 0.0.0.0/0. A change makes all instances new, with an outage. | `bool` | `false` | No |
| `encryption` | Encryption at rest of the cluster, its backups and its log groups: customer_key uses kms_key_arn, aws_key uses the AWS key aws/rds. Cannot be off, and cannot change for a running cluster. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key. Create it with security/kms. Cannot change for a running cluster. | `string` | `null` | No |
| `iam_login` | Every query needs an IAM identity with a right on this cluster, on by default. Neptune has no users and passwords: with false, everybody who reaches the port can do everything. A change restarts the cluster. | `bool` | `true` | No |
| `associated_roles` | Your IAM roles that the cluster may take on, by your own label, at most 5: for loads from S3, exports and Neptune ML. They must trust rds.amazonaws.com. | `map(string)` | `{}` | No |
| `io_optimized` | I/O-Optimized storage: no charge for reads and writes, but a higher price for instances and storage. Off by default. AWS allows one change in 30 days. | `bool` | `false` | No |
| `parameters` | Parameters of Neptune by name, such as { neptune_query_timeout = "60000", neptune_streams = "1" }. The module puts each one into the right group. All but neptune_slow_query_log_threshold need a restart of every instance, by hand. Not those for logs: use logs. | `map(string)` | `{}` | No |
| `backup_retention_days` | Days that AWS keeps the automatic backups, 1 to 35. They cannot be off. You can go back to any time in these days, into a new cluster. | `number` | `7` | No |
| `backup_window` | Daily time for the backup in UTC, at least 30 minutes, such as 01:00-02:00. By default AWS picks it. Removing it later keeps the last window. | `string` | `null` | No |
| `maintenance_window` | Weekly time for updates in UTC, 30 minutes to 24 hours, such as sun:03:00-sun:04:00. By default AWS picks it. Removing it later keeps the last window. | `string` | `null` | No |
| `deletion_protection` | AWS refuses to delete the cluster and its data, on by default. It does not protect single instances. To delete the cluster, set it to false and apply first: a refused delete still removes the instances, and takes a cluster out of its global database for good. | `bool` | `true` | No |
| `final_snapshot` | Makes the snapshot `<cluster name>-final` when the cluster is deleted, on by default. It stays and costs money. To change it, apply before the delete. | `bool` | `true` | No |
| `restore` | Makes the new cluster from a snapshot: { snapshot_id }, its name or ARN. Only for a new cluster: later changes are ignored. Not with global.id. | `object({ snapshot_id })` | `null` | No |
| `global` | Global database, off by default: the same graph in up to 6 Regions, one of them writes. create = true makes one from this cluster. id joins the one of another call in another Region, only for a new cluster. Not with db.t3 and db.t4g. | `object({...})` | `{}` | No |
| `logs` | Logs in CloudWatch, off by default. types: audit (every query and who sent it) and slowquery (queries over 5 seconds, see neptune_slow_query_log_threshold), default both. retention_days: 3 by default, 0 never ends. On a running cluster, audit starts after a restart of every instance. | `object({...})` | `{}` | No |
| `alarms` | CloudWatch alarms, off by default. disabled skips single keys, thresholds changes them. cache_hit_ratio, client_errors, free_memory and global_lag exist only with an entry in thresholds, because only you know what is normal. A graph in analytics_graphs has the keys `<label>_storage`, `<label>_queued_requests` and so on. The README lists all keys. | `object({...})` | `{}` | No |
| `alerts` | Messages about the cluster and its instances to an SNS topic, by your own label, off by default. events: categories of AWS, by default availability, failover, failure, maintenance and notification. The README lists all. enabled = false pauses it. The topic and its key must allow events.rds.amazonaws.com. | `map(object({...}))` | `{}` | No |
| `analytics_graphs` | Graphs of Neptune Analytics that you made with the AWS CLI, by your own label, none by default. The module adds the private endpoint, IAM policies and alarms; the README has the commands to make one. id: the ID of the graph, such as g-0123456789, in the same account and Region. type: provisioned (default) or session, which stops by itself: its policies may also start it. private_endpoint: access from the VPC, on by default; false for a public graph. It has the subnets and security groups of the cluster, or its own subnet_ids and security_group_ids. | `map(object({...}))` | `{}` | No |
| `analytics_import` | Role that lets Neptune Analytics read files for an import, off by default. bucket_arn: your existing bucket in this Region. kms_key_arn: its KMS key, if it has one. Not enough for an import straight from a Neptune cluster, see the README. Terraform starts no import. | `object({...})` | `null` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | Name of the cluster, which is its ID in AWS. | No |
| `arn` | ARN of the cluster. It names the cluster for the administration, not for queries: use the policy outputs for those. | No |
| `endpoint` | Host name of the writer, also after a failover. In a joined Region it takes no writes. Pass it to the environment variables of the app, for example in compute/lambda or compute/ecs. | No |
| `reader_endpoint` | Host name that picks one of the readers, or the writer when there is no reader. Pass it to the environment variables of apps that only read. | No |
| `custom_endpoints` | Label to host name of each entry in endpoints. Pass it to the environment variables of an app. | No |
| `port` | Port of the cluster. Pass it to the rule of the cluster in network/security-group. | No |
| `resource_id` | ID of the cluster in IAM policies for queries, such as cluster-ABCD1234. For a policy of your own. | No |
| `global_id` | ID of the global database, with global.create. Pass it to global.id of the call in the other Region. Ready when the instances of this cluster are. Null without a global database. | No |
| `reader_policy_json` | IAM policy that reads the graph. For inline_policies of security/iam/role. Null when iam_login is false. | No |
| `writer_policy_json` | IAM policy that reads, writes and deletes in the graph. For inline_policies of security/iam/role. Null when iam_login is false. | No |
| `loader_policy_json` | IAM policy that starts and stops loads from S3. The cluster also needs a role in associated_roles. For inline_policies of security/iam/role. Null when iam_login is false. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |
| `analytics_arns` | Label to ARN of each graph for analysis. | No |
| `analytics_endpoints` | Label to host name of each graph for analysis, with TLS on port 443. Pass it to the environment variables of the app. Ready when the private endpoint is. | No |
| `analytics_reader_policy_json` | Label to IAM policy that reads this graph for analysis, and starts it when it is a session. For inline_policies of security/iam/role. | No |
| `analytics_writer_policy_json` | Label to IAM policy that reads, writes and deletes in this graph for analysis, and starts it when it is a session. For inline_policies of security/iam/role. | No |
| `analytics_import_role_arn` | Role that reads your files for an import, for --role-arn of the AWS CLI. Pass it to the key policy of the bucket key in security/kms, if that key names each role. Null without analytics_import. | No |
| `analytics_import_policy_json` | IAM policy for whoever loads files from S3 into the empty graphs in analytics_graphs, with start-import-task. For inline_policies of security/iam/role. Null without analytics_import, and when no graph has the type provisioned. | No |
