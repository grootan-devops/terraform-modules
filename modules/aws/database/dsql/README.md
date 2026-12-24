# AWS Aurora DSQL Module

Creates one Aurora DSQL cluster: a serverless SQL database for apps that speak PostgreSQL. It has no instances, no password and no
maintenance window. Two calls of the module make one database in two Regions, and both Regions can write.

With only the required inputs you get a cluster in one Region over three zones, encrypted with your key, protected against deletion, and
closed for the internet. Backups, streams, alarms and alerts are off.

> **A new cluster has no backup.** The provider cannot turn on point-in-time recovery yet. Turn it on once after the first apply, with one command:
> see [Backup and restore](#backup-and-restore). Or use `backup`.

You pay for work (DPU) and for storage, not for time. An idle cluster costs only its storage. See
[prices](https://aws.amazon.com/rds/aurora/dsql/pricing/).

### Architecture & Managed Resources

```mermaid
flowchart LR
  app[App in the VPC] -->|"private_endpoint, port 5432, IAM"| vpce["network/vpc-endpoint"] --> cluster[aws_dsql_cluster.this]
  approle[security/iam/role of the app] -->|"connect_policy_json"| cluster
  key["security/kms"] -->|kms_key_arn| cluster
  policy["aws_dsql_cluster_policy.this[0]"] -->|"public_access, vpc_ids"| cluster
  cluster --> peering["aws_dsql_cluster_peering.this[0]"] <-->|peer| other["Second call, in the other Region"]
  cluster --> stream["aws_dsql_stream.this[label]"] -->|"module.role[0]"| kinesis[Kinesis stream]
  plan[AWS Backup plan] -->|backup| cluster
  cluster --> alarms[module.alarms]
  cluster -->|CloudTrail| rule["aws_cloudwatch_event_rule.alert[label]"] --> topic[SNS topic]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_dsql_cluster.this` | Always | `encryption`, `kms_key_arn`, `deletion_protection`, `witness_region` |
| `terraform_data.created` | Always. It remembers the first `witness_region`, so that the plan stops when it changes. Nothing in AWS | `witness_region` |
| `aws_dsql_cluster_policy.this[0]` | By default | `public_access`, `vpc_ids`, `policy_statements` |
| `aws_dsql_cluster_peering.this[0]` | With `peer` | `peer`, `witness_region` |
| `aws_dsql_stream.this["<label>"]` | One for each entry | `streams` |
| `module.role[0]` ([`security/iam/role`](../../security/iam/role/README.md)) | With `streams`, unless you set `role` | `streams`, `managed_policy_arns`, `permissions_boundary_arn` |
| `terraform_data.region` | Always. It remembers the Region for the name of the role, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `aws_backup_selection.this[0]` | With `backup` | `backup` |
| `module.alarms` ([`observability/cloudwatch/alarm`](../../observability/cloudwatch/alarm/README.md)) | With `alarms.create` | `alarms` |
| `aws_cloudwatch_event_rule.alert["<label>"]`, `aws_cloudwatch_event_target.alert["<label>"]` | One for each entry | `alerts` |

- The policy and the streams wait until both Regions are connected (`depends_on`), because AWS finishes the cluster only then. The streams also wait for the
  whole role.
- With the first cluster of an account, AWS also makes the role `AWSServiceRoleForAuroraDsql`. Whoever runs Terraform needs
  `iam:CreateServiceLinkedRole` for that.
- **The cluster has no name in AWS**, only an ID that AWS chooses. The name is the tag `Name`.

#### Is DSQL right for you

| Good | Not good |
| --- | --- |
| Many short transactions, traffic that comes and goes, no wish to look after servers | Long transactions: 5 minutes, 3,000 changed rows and 10 MiB are the limit |
| Two Regions that both write, with the same data in both | Apps that need PostgreSQL extensions, or everything that PostgreSQL can do. AWS supports a [part of it](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/working-with-postgresql-compatibility.html) |
| Apps that try again when a transaction fails with SQLSTATE `40001` | Apps that cannot: DSQL has no row locks that wait, the later transaction fails |

#### Connect an app

1. **Network.** Make a VPC endpoint with [`network/vpc-endpoint`](../../network/vpc-endpoint/README.md): `service_name` is the output `vpc_endpoint_service_name`, with private
   DNS. Its security group lets the app in on port 5432. Each cluster has its own service name.
2. **Role of the app.** Give it `connect_policy_json`. It can connect as every database user **except** `admin`.
3. **User in the database.** Connect once as `admin`, with a role that has `admin_connect_policy_json`, and run:

```sql
CREATE ROLE orders_app WITH LOGIN;
AWS IAM GRANT orders_app TO 'arn:aws:iam::111122223333:role/shop-prod-orders-app';
GRANT USAGE ON SCHEMA shop TO orders_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA shop TO orders_app;
```

4. **App.** Host `private_endpoint`, port 5432, database `postgres`, TLS with `sslmode=verify-full`. The password is a token that the
   [connectors of AWS](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/SECTION_connectors.html) make from the role. A connection ends after 60 minutes.

- **Two policies for a reason:** `admin` may do everything in the database. Give `admin_connect_policy_json` only to the role that makes tables and users.
- The policy decides who may connect. **What a user may read is decided in the database**, with `GRANT`.
- Apps outside the VPC but in a connected network need their own DNS record, see
  [PrivateLink for DSQL](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/privatelink-managing-clusters.html).

#### Who can reach the cluster

AWS makes every cluster with an address on the internet. That cannot be changed. The policy of the cluster decides from where a connection is allowed:

| You want | Inputs | Policy |
| --- | --- | --- |
| Only from a VPC (default) | None | Denies connections without `aws:SourceVpc` |
| Only from these VPCs | `vpc_ids` | Denies connections from every other place |
| Also from the internet | `public_access = true` | No rule for the network. IAM is still needed |

- **IAM is always needed**, also with `public_access = true`. There is no password and no anonymous access.
- By default nobody can connect from a laptop, and probably not with the query editor in the console either. For that use a VPC with a VPN, or `public_access`.
- The rule covers only connections. Terraform and the console still manage the cluster from everywhere.
- Two more things protect the cluster: AWS refuses a policy that lets everybody in (Block Public Access, always on), and AWS refuses a policy that would lock you out.
  The module never turns off the second check.
- The policy comes some seconds after the cluster, with two Regions some minutes. Until then only IAM protects it, and it is empty.
- The root user of the account is never limited by this policy.
- `policy_statements` adds your own rules, for example that only one role may be `admin`, as in the complete example.

#### Two Regions

One database, with an address in each Region. A transaction is finished when both Regions have it, so no data is lost when one Region fails.

```hcl
module "orders" {
  source         = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dsql?ref=<version>"
  application    = "shop"
  environment    = "prod"
  name           = "orders"
  kms_key_arn    = module.kms.arn
  witness_region = "us-west-2"
  peer           = { arn = module.orders_ohio.arn }
}

module "orders_ohio" {
  source         = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dsql?ref=<version>"
  providers      = { aws = aws.ohio }
  application    = "shop"
  environment    = "prod"
  name           = "orders"
  kms_key_arn    = module.kms_ohio.arn
  witness_region = "us-west-2"
  peer           = { arn = module.orders.arn }
}
```

- **Both calls belong into the same apply.** Each one waits until AWS has both, up to 30 minutes. With two separate states you would have to run both at the
  same time.
- The three Regions must be different. The witness keeps only a part of the log, for the case that one Region fails. Nobody can connect there.
- Each Region has its own key, policy, VPC endpoint, backup, alarms and streams. Set these inputs in both calls. One stream in one Region already has the changes
  of both.
- **Failover:** there is nothing to switch. When a Region fails, send the apps to the other address. Terraform has nothing to do and undoes nothing.
- Not every Region can do it: see the [list of AWS](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/what-is-aurora-dsql.html#region-availability).

> **Decide at the start.** AWS cannot turn a cluster in one Region into one in two Regions, or back.
>
> | Change later | What happens |
> | --- | --- |
> | `witness_region` set, changed or removed | The plan stops. AWS would need a new, empty cluster |
> | `peer.arn` changed | The apply fails with "not supported". Nothing changes in AWS. Put the old ARN back |
> | `peer` removed | Nothing in AWS, the clusters stay connected. To put it back, set it again and import it: `terraform import 'module.orders.aws_dsql_cluster_peering.this[0]' <id>` |
> | `encryption` or `kms_key_arn` changed | The apply fails, nothing changes. Use the AWS CLI, see below |
> | One of the two calls removed | The delete waits for the other cluster and fails after 30 minutes. Remove both together |
>
> To move data, make a new cluster with another module call, copy the data, and then remove the old one.

**Another key with two Regions.** AWS refuses the way in which the provider asks for it ([issue](https://github.com/hashicorp/terraform-provider-aws/issues/51257)). Do it by hand
in each Region, and then write the same `kms_key_arn` in the call. The plan is then empty:

```bash
aws dsql update-cluster --region us-east-1 --identifier <output id> --kms-encryption-key <ARN of the new key>
```

For `encryption = "aws_key"` the value is `AWS_OWNED_KMS_KEY`. Wait until the status of the encryption is `ENABLED` before you turn off the old key.

#### Backup and restore

| | Point-in-time recovery | `backup` (AWS Backup) |
| --- | --- | --- |
| Goes back to | Every moment of the last 1 to 35 days | The time of a backup |
| After the cluster was deleted | Yes, until the days are over | Yes |
| Other accounts and Regions | No | Yes, with the plan |
| Default | **Off** | Off |
| Turn it on | AWS CLI, see below | `backup` |

Point-in-time recovery, for each cluster once:

```bash
aws dsql update-cluster --region us-east-1 --identifier <output id> --recovery-period-in-days 7
```

- Terraform does not know this setting: it neither shows it nor changes it, also when it changes other settings. It costs money for the storage and for each restore.
- With it, a deleted cluster stays restorable. It also still costs money and counts for the quota until the days are over.
- **`backup`** adds the cluster to a plan of yours. Turn on Aurora DSQL once in the settings of AWS Backup in the Region ("Service opt-in").
- **AWS Backup fails for an idle cluster:** it must be active. Let something connect shortly before the backup, or use point-in-time recovery.
- For two Regions, AWS Backup needs a copy of the backup in both Regions to restore.

**Restore:** it always makes a new cluster with another ID and address, by `aws dsql create-cluster --source ...` or in AWS Backup. Then:

1. Import it into a new call of the module: `terraform import module.orders_restored.aws_dsql_cluster.this <new id>`. For a cluster in two Regions
   do it for both, and for `aws_dsql_cluster_peering.this[0]` too.
   Two Regions: first give both new clusters the right key and protection with `aws dsql update-cluster --deletion-protection-enabled --kms-encryption-key <ARN>`, because
   Terraform cannot change them.
2. Apply. This sets the key, the policy, deletion protection, streams and alarms again.
3. Turn on point-in-time recovery for it, make a new VPC endpoint, and give the apps the new `private_endpoint`. Give the roles of the apps the new policy.

#### Streams

A stream sends every change of every table to a Kinesis stream of yours, as JSON.

- **A change can come twice and in the wrong order.** The app that reads must handle both: sort by `source.ts_ns`, and give each table a primary key.
- The module makes one role for all streams. It may write only to the named Kinesis streams, and use the key of a stream only for that stream. The role can be used only by the
  streams of this cluster.
- Raise `max_record_size_in_kib` of the Kinesis stream to 10240, or one large row stops the stream.
- **A broken stream keeps changes for a week.** Then it is lost, and only a new one helps. Turn on the alarm `<label>_impaired`.
- `kms_key_arn` in `streams` is the key of the Kinesis stream, not the key of the cluster.

#### Audit log

DSQL can write every SQL statement to an S3 bucket, and only there. It has no log group, so the module has no `logs` input. Two steps, the first is in the complete example:

1. Send `AUDIT_LOGS` of the output `arn` to your bucket with [`observability/cloudwatch/export`](../../observability/cloudwatch/export/README.md). The policy of the bucket must let `delivery.logs.amazonaws.com`
   write. With a KMS key of yours, the key policy needs the two statements `dsql-audit` and `audit-delivery` of the example.
2. Choose what is written, as `admin`: `SELECT sys.set_audit_config('admin', 'dsql_audit.log', 'ddl,role,write');`

The records can have values from the SQL statements in them. Delete the setting in the database before you remove the export.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | A role in this account with `connect_policy_json` that the other account may assume. AWS does not yet let another account in with the policy of the cluster, so the plan refuses it. The app must also reach a VPC endpoint here, or `public_access` must be on |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. Not every Region has DSQL |
| Copy it to other Regions | `witness_region` and `peer`, see [Two Regions](#two-regions). Backups go to other Regions with your AWS Backup plan |

If both clusters of two Regions may be in different accounts is not confirmed. All examples of AWS use one account.

#### Lifecycle and recreation

| Change | What happens |
| --- | --- |
| `witness_region` | Never. The plan stops, see [Two Regions](#two-regions) |
| `encryption`, `kms_key_arn` | In place, without downtime. Keep the old key until the change is done. With two Regions only by hand, see [Two Regions](#two-regions) |
| `deletion_protection`, `public_access`, `vpc_ids`, `policy_statements`, `backup`, `tags` | In place. AWS needs up to a minute for the policy |
| `application`, `environment`, `name` | The cluster stays. The role, the streams, the alarms and the alerts are made again |
| `role`, `streams[*].kinesis_stream_arn` | **New stream.** The changes between the two are not sent |

**To delete a cluster:** set `deletion_protection = false`, apply, and only then destroy. For two Regions in both calls.

- In AWS the protection is **always** on. `deletion_protection = false` only lets Terraform turn it off, in the moment when it deletes the cluster. Somebody in the console or
  with the AWS CLI must still turn it off first.
- The reason: AWS refuses every change of the protection by the provider when the cluster is in two Regions.

> **After a refused `terraform destroy`, run `terraform apply` at once.** Terraform removes the policy, the streams and the alarms before AWS refuses to delete the protected
> cluster. The data is safe, but until that apply the cluster has no rule against the internet, only IAM.

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_dsql_cluster` | `kms_encryption_key` | `kms_key_arn`, or `AWS_OWNED_KMS_KEY` with `encryption = "aws_key"` |
| | `deletion_protection_enabled` | Always true |
| | `force_destroy` | `deletion_protection = false` |
| | `multi_region_properties.witness_region` | `witness_region` |
| | `multi_region_properties.clusters` | Not used: `aws_dsql_cluster_peering` does it, so that both clusters can be made in one run |
| | `tags` | `tags` plus the governance tags |
| `aws_dsql_cluster_peering` | `identifier`, `clusters`, `witness_region` | `peer`, `witness_region` |
| `aws_dsql_cluster_policy` | `policy` | `public_access`, `vpc_ids`, `policy_statements` |
| | `bypass_policy_lockout_safety_check` | Always false |
| `aws_dsql_stream` | `target_definition` | `streams`, `role` |
| | `format`, `ordering` | Always `JSON` and `UNORDERED`, AWS has only these |
| `aws_backup_selection` | `plan_id`, `iam_role_arn`, `resources` | `backup`, and this cluster |
| All | `region`, `timeouts` | Not inputs: the Region of the provider, and its waiting times |

#### Not covered

| Left out | Reason |
| --- | --- |
| The VPC endpoint | `network/vpc-endpoint` makes it, also for several clusters |
| The Kinesis stream, the KMS key, the backup plan | They belong to other modules. This one takes the ARN or ID |
| Users and rights in the database | SQL, see [Connect an app](#connect-an-app) |

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-24).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Point-in-time recovery | `aws dsql update-cluster --identifier <id> --recovery-period-in-days 7` | **Turn it on**, 7 days or more. Without it and without `backup`, deleted data is gone |
| Three Regions without a witness | `aws dsql create-cluster --multi-region-properties multiRegionEnabled=true` | Use two Regions and a witness |
| Restore from a point in time | `aws dsql create-cluster --source ...`, then import | See [Backup and restore](#backup-and-restore) |
| Advanced monitoring, such as statistics for each statement (metric groups) | The console, or `aws dsql update-cluster --metric-groups` | Off: it costs money |
| Preview versions and clusters that delete themselves | The console | Never for real data |

#### What Terraform does not show

- Point-in-time recovery, metric groups and the rights in the database.
- If a stream works: `aws dsql get-stream --cluster-identifier <id> --stream-identifier <stream id>`.
- If a cluster sleeps: its status is then `IDLE` or `INACTIVE`. The first connection wakes it and is slower.

#### What can fail

| What | How you notice it | What to do |
| --- | --- | --- |
| The app gets "access denied" | Error when connecting | Is the app in a VPC with an endpoint, and in `vpc_ids`? Does the role have `connect_policy_json`? Is it linked with `AWS IAM GRANT`? |
| The app cannot reach the host | Timeout, or no DNS name | Use `private_endpoint` and not `endpoint`, private DNS in the VPC endpoint, and port 5432 in its security group |
| A transaction fails with `40001` | Error in the app, alarm `conflicts` | The app must try again. That is normal for DSQL |
| `unexpected state 'IDLE'` when a setting is changed | The apply fails, although AWS probably made the change | The provider waits for `ACTIVE`, and a sleeping cluster stays asleep. Connect once, and apply again |
| The key cannot be used | Nobody can connect. Status `KMS_KEY_INACCESSIBLE` | Repair the key or its policy. The cluster comes back within 15 minutes |
| The key policy does not allow DSQL | The first apply fails | See [Encryption](#encryption) |
| The other Region is not ready | The apply waits 30 minutes at `aws_dsql_cluster_peering` | Both calls in one apply, the same `witness_region`, and Regions that support it |
| "not in a valid state to create a peering", and `ACTIVE` | The apply fails | The clusters are already connected, for example after a timeout. Import the peering, see [Two Regions](#two-regions) |
| "Cluster isn't in the PENDING_SETUP state" | The apply fails after a change of the key with two Regions | Change the key by hand, see [Two Regions](#two-regions) |
| A cluster waits for its peer (`PENDING_SETUP`) | Changes of the key fail | Set `peer` first |
| A stream is impaired | Alarm `<label>_impaired` | Read the reason with `aws dsql get-stream`, and repair it within a week |

#### Quotas

| Quota | Value | Can be raised |
| --- | --- | --- |
| Clusters in one Region, for each account and Region | 20 | Yes |
| Clusters in several Regions, for each account and Region | 5 | Yes |
| Storage of a cluster | 10 TiB | Yes, to 256 TiB |
| Open connections | 10,000 | Yes |
| New connections in a second | 100, for a short time 1,000 | No |
| Streams of a cluster | 5 | No |
| Databases in a cluster | 1, named `postgres`. Use schemas | No |
| Changed rows and data in a transaction | 3,000 rows, 10 MiB, 5 minutes | No |
| Policy of the cluster | 20,480 characters. The plan or apply stops above it | No |

See [quotas](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/CHAP_quotas.html).

### Security & Compliance Guardrails

- **Closed for the internet by default**, by the policy of the cluster. `public_access = true` is a visible choice.
- **No passwords and no secrets.** Every connection needs IAM and a token that ends after 15 minutes, unless the app asks for more.
- **Admin is separate** from the normal users, in the outputs and in IAM.
- **Deletion protection is on by default**, and in AWS always.
- In the policy of the cluster the resource is `*`. There it means only this cluster, and AWS wants it so: a restore refuses a policy with an ARN.
- The scanner `trivy` has no skipped finding.

#### Encryption

- **At rest** always, with your key by default or with `encryption = "aws_key"`. You can change between them without downtime. Backups have the key of the backup vault.
- **In transit** always TLS. AWS has no other way to connect.
- The key policy must allow DSQL, as in the complete example:

| Principal | Actions | Condition |
| --- | --- | --- |
| `dsql.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:DescribeKey` | `aws:SourceArn` like `arn:aws:dsql:<Region>:<account>:cluster/*` |
| `dsql.amazonaws.com`, only for the audit log | `kms:GenerateDataKey` | `kms:EncryptionContext:SourceArn` like `arn:aws:logs:<Region>:<account>:*` |
| `delivery.logs.amazonaws.com`, only for the audit log | `kms:Decrypt`, `kms:GenerateDataKey` | The same |

- **Write `cluster/*` and not the output `arn` of this module.** The ID of the cluster is not known before, and the key would wait for the cluster while the cluster waits
  for the key.
- Each Region needs a key in this Region. It can be a replica of a multi-Region key.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | On by default. In AWS always on: `false` only lets Terraform delete |
| Backup and recovery | Point-in-time recovery only by AWS CLI, because the provider cannot set it. `backup` for AWS Backup, off by default |
| KMS encryption | Your key by default, or the key of AWS |
| Encryption in transit | Always TLS |
| Logs | The audit log goes only to S3, with `observability/cloudwatch/export`. CloudTrail records changes, and connections as data events |
| Alarms and alerts | `alarms` and `alerts`, off by default |
| IAM | Outputs with one right each. One role for streams with only the named streams and keys, `managed_policy_arns`, `permissions_boundary_arn` or an own `role` |
| Public access | Off by default |
| High availability | Three zones always. Two Regions with `witness_region` and `peer` |
| Secrets | None |
| Cost | No price for time. DPU for work, storage for data. A cluster in two Regions also pays for the second copy and its writes |

#### Alarms

Off by default. `create = true` turns on every alarm with a default.

| Key | Metric | Fires when | Default |
| --- | --- | --- | --- |
| `connections` | `ClusterConnectionCount` | More open connections for 15 minutes | 8000, of 10,000 |
| `query_timeouts` | `QueryTimeouts` | More queries reached the time limit in 5 minutes | 0 |
| `storage` | `ClusterStorageSize` | More GiB are stored | 8192, of 10 TiB |
| `<label>_impaired` | `IsImpaired` | The stream cannot write to Kinesis, or it sends no data any more, because it is lost. Can fire for some minutes after a new stream was made | 0 |
| `<label>_lag` | `BehindSourceLag` | The stream is more seconds behind, for 5 minutes | 60 |
| `conflicts` | `OccConflicts` of `TotalTransactions` | More than this percent of the transactions failed, for 15 minutes | Only with a threshold |
| `dpu` | `TotalDPU` | More DPU in one hour. Use it to watch the cost: [how to calculate it](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/cloudwatch-monitoring.html) | Only with a threshold |

- The thresholds are our choice. AWS gives a number only for the lag, as an example. If you raise a quota, raise the threshold too.
- **Check once that `connections` shows data.** AWS describes this metric with the dimensions `ClusterId` and `DSQLVersion`, and says that all metrics also exist
  with only `ClusterId`.

#### Alerts

Events of CloudTrail on the `default` bus of EventBridge. **They need a CloudTrail trail in this Region.**

| Event | API call | Means |
| --- | --- | --- |
| `deleted` | `DeleteCluster` | Somebody deletes the cluster |
| `policy_changed` | `PutClusterPolicy`, `DeleteClusterPolicy` | The rule for the internet may be gone |
| `stream_deleted` | `DeleteStream` | Changes are no longer sent |
| `changed` | `UpdateCluster` | The key, deletion protection or recovery was changed. Not in the default, because an apply can send it |

- Calls that AWS refused send no message.
- **Test an alert once**, for example by changing the policy. The names `identifier` and `clusterIdentifier` are those of the API, which CloudTrail normally uses, but AWS shows no
  example of such an event.
- **Not confirmed:** `policy_changed`. AWS says that it logs all calls that manage a cluster, but does not name these two in its list.
- The topic and its key must allow `events.amazonaws.com`, as in the complete example.

#### Sandbox test

- Needs `us-east-1`, `us-east-2` and `us-west-2`. It takes about 30 minutes. It creates empty clusters, a Kinesis stream and a key, and costs little.
- It checks that AWS accepts the key policy, the policy of the cluster, a stream with its role, every alarm and a change of the key, and that two Regions work in one run with an
  empty second plan, and that Terraform can delete them after `deletion_protection = false`.
- If the test stops before that step, delete both clusters by hand: first turn off their protection.
- **It does not connect to the database**, and it does not test `backup` and the events, because these need a plan, a trail and time.
- The key stays in "Pending deletion" for 7 days. The role `AWSServiceRoleForAuroraDsql` stays in the account and costs nothing.

#### AWS references

- [What DSQL is](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/what-is-aurora-dsql.html), [users and IAM](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/using-database-and-iam-roles.html), [encryption](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/data-encryption.html), [states of a cluster](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/cluster-lifecycle.html)
- [Policy of the cluster](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/resource-based-policies.html), [examples](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/rbp-examples.html), [Block Public Access](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/rbp-block-public-access.html), [PrivateLink](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/privatelink-managing-clusters.html)
- [Several Regions](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/multi-region-topologies.html), [point-in-time recovery](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/point-in-time-recovery.html), [AWS Backup](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/aws-backup.html)
- [Streams](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/cdc-streams.html), [role for streams](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/cdc-iam.html), [audit log](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/audit-logging.html), [metrics](https://docs.aws.amazon.com/aurora-dsql/latest/userguide/cloudwatch-monitoring.html)

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-24 Aurora DSQL was in none of the AWS
lists of retired services, and none of the arguments in use was deprecated in the provider.

## Usage Examples

### Minimal Working Example

```hcl
module "orders_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dsql?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}
```

### Complete Production Example

1. `orders_database` and `orders_database_ohio` are one database in two Regions, with the witness in Oregon. The first call uses every input except `role`.
2. The app reaches it through `vpc_endpoint`, and only from this VPC. In Ohio every VPC with an endpoint may connect; the network there is not part of the example.
3. Only `migrations_role` may connect as `admin`. The policy of the cluster denies it to everybody else.
4. `audit_logs` sends the audit log of the first Region to a bucket.
5. `test_database` is the small one: one Region, the key of AWS, open for the internet with IAM, may be deleted by Terraform, and a stream with a role that you made yourself.

Before you apply it, the Kinesis streams and the key of the first one, the bucket `shop-prod-audit-logs` with its policy, the backup plan with its role, the policies
`company-baseline` and `company-boundary` and the role `products-changes` must exist. After it, turn on point-in-time recovery for both clusters. All IDs are
placeholders.

These cannot be combined: `vpc_ids` with `public_access`, `kms_key_arn` with `encryption = "aws_key"`, `role` with `managed_policy_arns` or `permissions_boundary_arn`,
and `streams` with `witness_region` without `peer`.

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

provider "aws" {
  alias  = "ohio"
  region = "us-east-2"
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-database-alerts"

  key_actions = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"
  subnets     = { app = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" } } }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-app"
  description = "Functions of the orders app"
  vpc_id      = module.vpc.id
  egress      = { database = { security_group_id = module.database_security_group.id, from_port = 5432 } }
}

module "database_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-database"
  description = "VPC endpoint of the orders database"
  vpc_id      = module.vpc.id
  ingress     = { app = { security_group_id = module.app_security_group.id, from_port = 5432 } }
}

module "vpc_endpoint" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-database"
  vpc_id      = module.vpc.id
  subnet_ids  = module.vpc.subnet_ids["app"]

  endpoints = {
    orders = {
      service_name       = module.orders_database.vpc_endpoint_service_name
      security_group_ids = { database = module.database_security_group.id }
      private_dns        = { enabled = true }
    }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-database"

  service_principals = {
    dsql = {
      service     = "dsql.amazonaws.com"
      actions     = local.key_actions
      source_arns = ["arn:aws:dsql:${local.region}:${local.account_id}:cluster/*"]
    }

    cloudwatch = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
  key_policy_statements = {
    dsql-audit = {
      principals = { Service = ["dsql.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:aws:logs:${local.region}:${local.account_id}:*"] }]
    }

    audit-delivery = {
      principals = { Service = ["delivery.logs.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:aws:logs:${local.region}:${local.account_id}:*"] }]
    }
  }
}

module "kms_ohio" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = { aws = aws.ohio }

  application = "shop"
  environment = "prod"
  name        = "orders-database"

  service_principals = {
    dsql = {
      service     = "dsql.amazonaws.com"
      actions     = local.key_actions
      source_arns = ["arn:aws:dsql:us-east-2:${local.account_id}:cluster/*"]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "database-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "orders_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dsql?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders"
  tags                = { Team = "orders" }
  encryption          = "customer_key"
  kms_key_arn         = module.kms.arn
  deletion_protection = true
  witness_region      = "us-west-2"
  peer                = { arn = module.orders_database_ohio.arn }
  public_access       = false
  vpc_ids             = [module.vpc.id]

  policy_statements = {
    OnlyMigrationsAsAdmin = {
      effect     = "Deny"
      actions    = ["dsql:DbConnectAdmin"]
      principals = ["*"]
      conditions = [{ test = "StringNotEquals", variable = "aws:PrincipalArn", values = ["arn:aws:iam::${local.account_id}:role/shop-prod-orders-migrations"] }]
    }
  }

  streams = {
    search = {
      kinesis_stream_arn = "arn:aws:kinesis:${local.region}:${local.account_id}:stream/shop-prod-order-changes"
      kms_key_arn        = "arn:aws:kms:${local.region}:${local.account_id}:key/22222222-2222-4222-8222-222222222222"
    }
  }

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/company-boundary"

  backup = {
    plan_id  = "33333333-3333-4333-8333-333333333333"
    role_arn = "arn:aws:iam::${local.account_id}:role/aws-backup"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["storage"]
    thresholds    = { conflicts = 5, dpu = 13699, search_lag = 120 }
  }

  alerts = {
    team = {
      sns_topic_arn = module.alerts.arn
      events        = ["deleted", "policy_changed", "stream_deleted"]
      enabled       = true
    }
  }
}

module "orders_database_ohio" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dsql?ref=<version>"

  providers = { aws = aws.ohio }

  application    = "shop"
  environment    = "prod"
  name           = "orders"
  kms_key_arn    = module.kms_ohio.arn
  witness_region = "us-west-2"
  peer           = { arn = module.orders_database.arn }
}

module "audit_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/export?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders-audit"
  log_sources      = { database = { resource_arn = module.orders_database.arn, log_type = "AUDIT_LOGS" } }
  log_destinations = { bucket = { arn = "arn:aws:s3:::shop-prod-audit-logs", output_format = "json" } }
  log_deliveries   = { audit = { source = "database", destination = "bucket" } }
}

module "orders_app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders-app"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"]
  inline_policies     = { connect = { json = module.orders_database.connect_policy_json } }
}

module "migrations_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders-migrations"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"]
  inline_policies     = { connect-as-admin = { json = module.orders_database.admin_connect_policy_json } }
}

module "test_database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dsql?ref=<version>"

  application         = "shop"
  environment         = "dev"
  name                = "products"
  encryption          = "aws_key"
  deletion_protection = false
  public_access       = true
  streams             = { changes = { kinesis_stream_arn = "arn:aws:kinesis:${local.region}:${local.account_id}:stream/shop-dev-product-changes" } }
  role                = { arn = "arn:aws:iam::${local.account_id}:role/products-changes" }
}

output "orders_host" {
  description = "Host name for the orders app in the VPC."
  value       = module.orders_database.private_endpoint
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | First part of the name. Lowercase letters, digits and `-`. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. | `string` | `**Required**` | Yes |
| `kms_key_arn` | Your KMS key. Needed with the default `encryption`. | `string` | `null` | No |
| `encryption` | `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `deletion_protection` | `true`: Terraform cannot delete the cluster. `false`: it may. In AWS the protection is always on. | `bool` | `true` | No |
| `public_access` | `true` allows connections from the internet, with IAM. | `bool` | `false` | No |
| `vpc_ids` | Only connections from these VPCs. Empty: from every VPC with an endpoint. | `set(string)` | `[]` | No |
| `policy_statements` | Own rules: label to `{ effect, actions, principals, conditions }`. | `map(object({...}))` | `{}` | No |
| `witness_region` | Third Region for a cluster in two Regions. **Can never change later: the plan stops.** | `string` | `null` | No |
| `peer` | The cluster in the other Region, as `{ arn }`. | `object({ arn = string })` | `null` | No |
| `streams` | Changes to Kinesis: label to `{ kinesis_stream_arn, kms_key_arn }`. At most 5. | `map(object({...}))` | `{}` | No |
| `role` | Your own role for `streams`, as `{ arn }`. | `object({ arn = string })` | `null` | No |
| `managed_policy_arns` | More policies for the role of the module. | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Boundary for the role of the module. | `string` | `null` | No |
| `backup` | An existing AWS Backup plan: `{ plan_id, role_arn }`. | `object({...})` | `null` | No |
| `alarms` | `{ create, sns_topic_arn, disabled, thresholds }`, see [Alarms](#alarms). | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events, enabled }`, see [Alerts](#alerts). | `map(object({...}))` | `{}` | No |
| `tags` | Additional tags, at most 46. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | ID of the cluster, which AWS chooses. | No |
| `arn` | ARN of the cluster. For `peer` of the other call, and for `log_sources` of `observability/cloudwatch/export`. | No |
| `private_endpoint` | Host name for apps in a VPC with an endpoint. For the environment variables of `compute/lambda` or `compute/ecs`. | No |
| `endpoint` | Public host name, for `public_access = true`. | No |
| `port` | 5432. For the rules in `network/security-group`. | No |
| `vpc_endpoint_service_name` | For `service_name` in `network/vpc-endpoint`. | No |
| `connect_policy_json` | IAM policy to connect as a normal user. For `inline_policies` of `security/iam/role`. | No |
| `admin_connect_policy_json` | IAM policy to connect as `admin`. For `inline_policies` of `security/iam/role`. | No |
| `role_arn` | Role that writes to Kinesis. For the policy of the Kinesis stream. `null` without streams. | No |
| `stream_arns` | Label to ARN of each stream. | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm. | No |
