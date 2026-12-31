# Amazon OpenSearch Service Module

A search engine for texts, logs and vectors, on servers that you choose, with dashboards.

With only the required inputs you get a private, encrypted domain with one small server in one zone. Nobody gets in but your admin role, and there is no password.

When this server or its zone fails, the search is down until AWS has a new one, and you may have to restore a snapshot, which AWS takes every hour.
`data_nodes.count = 3` with three subnets turns high availability on.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `data` |
| Create it | One for several small apps of an environment, each with its own indexes and role |
| Price while idle | Each server by the hour, and its disk |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `subnets` | `network/vpc` `subnet_ids_by_zone` | A private tier, one subnet for each zone. The domain takes one zone for each data node, so one server uses only the first |
| `security_group_ids` | `network/security-group` `id` | Only the groups of the apps may connect |
| `admin_role_arn` | `security/iam/role` `arn` | Who may do everything |
| `clients[*].principal_arns` | `security/iam/role` `arn` | Apps that read or write |
| `custom_domain.certificate_arn` | `security/acm` `arn` | HTTPS with your name |
| `packages[*].bucket` | `storage/s3/standard` `name` | Word lists for the search |
| `cognito.user_pool_id` | `security/cognito` `id` | Login to Dashboards |
| `cognito.identity_pool_id` | `security/cognito` `identity_pool_id` | Rights of these users |
| `identity_center.instance_arn` | `security/iam/identity-center` `instance_arn` | Login with the users of the company |
| `connections[*].domain_arn` | `analytics/opensearch/domain` `arn` | Search in two domains at once |
| `kms_key_arn` | `security/kms` `arn` | Encrypts data and logs |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a problem or an update |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | `ai/knowledge-base` `store.opensearch.domain_arn`, `analytics/firehose` `destination.opensearch.domain_arn`, `analytics/opensearch/domain` `connections[*].domain_arn`, `analytics/opensearch/ingestion` `sink.domain.arn`, `network/vpc-endpoint` `opensearch_endpoints[*].arn` |
| `endpoint` | `analytics/opensearch/ingestion` `sink.domain.endpoint` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `data_nodes.type` | `"m7g.medium.search"` | `"m7g.medium.search"` | `"m7g.medium.search"` | `"m7g.medium.search"` |
| `logs.create` | `true` | `true` | `true` | `true` |
| `logs.retention_in_days` | `3` | `14` | `30` | `90` |
| `alarms.create` | `false` | `true` | `true` | `true` |

Every environment starts with one server in one zone, so the search is down when the server or the zone fails. Only when somebody asks for high availability or speed: `data_nodes.count = 3` in three zones, `master_nodes`, `standby`, and a larger `data_nodes.type` such as `r7g.large.search`.

Keep the default type and disk at first: `m7g.medium.search`, an ARM (Graviton) server, with 10 GiB. Take a larger type when the load needs it, and raise `data_nodes.disk_gib` with your data, because a full disk blocks writes. `t3.small.search` sounds smaller, but in some Regions, such as Mumbai, it costs more than `m7g.medium.search`: compare both on the [price page](https://aws.amazon.com/opensearch-service/pricing/) for your Region. AWS [does not recommend T3 for production](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/supported-instance-types.html). T3 also takes at most 10 servers, and no `standby`, `warm_nodes`, Auto-Tune or `connections`. A domain cannot be paused: `analytics/opensearch/serverless` costs almost nothing in dev.

## Architecture & Managed Resources

```mermaid
flowchart LR
  vpc[network/vpc] -->|subnets| domain["aws_opensearch_domain.this"]
  group[network/security-group] -->|security_group_ids| domain
  key[security/kms] -->|kms_key_arn| domain
  admin[security/iam/role] -->|admin_role_arn, clients| domain
  saml["aws_opensearch_domain_saml_options.this"] --> domain
  packages["aws_opensearch_package.this[label]"] --> domain
  domain --> logs["module.logs[type]"]
  domain --> alarms[module.alarms]
  domain -->|arn| firehose[analytics/firehose]
  domain -->|arn, endpoint| kb[ai/knowledge-base]
  domain -->|writer_policy_json| apps[security/iam/role of an app]
  endpoint["aws_opensearch_vpc_endpoint.this[label]"] --> domain
  domain --> other["aws_opensearch_outbound_connection.this[label]"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_opensearch_domain.this` | Always | The inputs below |
| `terraform_data.fixed`, `terraform_data.region` | Always | Stop a change that would delete the domain, and keep the name of the role |
| `aws_opensearch_domain_saml_options.this` | Off | `saml` |
| `module.cognito_role` ([`security/iam/role`](../../../security/iam/role/README.md)) | Off | `cognito` |
| `aws_opensearch_package.this["<label>"]`, `aws_opensearch_package_association.this["<label>"]` | Off | `packages` |
| `aws_opensearch_vpc_endpoint.this["<label>"]` | Off | `vpc_endpoints` |
| `aws_opensearch_authorize_vpc_endpoint_access.this["<account>"]` | Off | `vpc_endpoint_accounts` |
| `aws_opensearch_outbound_connection.this["<label>"]` | Off | `connections` |
| `aws_opensearch_inbound_connection_accepter.this["<label>"]` | Off | `accept_connections` |
| `module.logs["<type>"]` ([`log-group`](../../../observability/cloudwatch/log-group/README.md)) | Off | `logs` |
| `module.alarms` ([`alarm`](../../../observability/cloudwatch/alarm/README.md)) | Off | `alarms.create` |
| `aws_cloudwatch_event_rule.alert["<label>"]`, `aws_cloudwatch_event_target.alert["<label>"]` | Off | `alerts` |

### Which one?

| You want | Use |
| --- | --- |
| The same load all day, plugins, SAML inside the domain, old data in cheap storage | This module |
| No servers to choose, load that comes and goes | [`analytics/opensearch/serverless`](../serverless) |
| Collect, change and load data into either of them, without own code | [`analytics/opensearch/ingestion`](../ingestion), next to this module |
| Only vectors for AI, at the lowest price | [`storage/s3/vector`](../../../storage/s3/vector/README.md) |

### One for many, or one each?

A domain has a fixed price per hour for its servers, also when nobody searches. Several small apps can share one: each gets its own indexes, and roles inside OpenSearch keep them apart. They then share the load, the version and the restarts. Take another domain for much load, or for data that another team must never reach.

### Before the first domain

A private domain needs the role `AWSServiceRoleForAmazonOpenSearchService`, once per account. The console makes it by itself, Terraform does not. If it is missing, run once:

```bash
aws iam create-service-linked-role --aws-service-name opensearchservice.amazonaws.com
```

### Servers

| You need | Set |
| --- | --- |
| To try it out | Nothing: one server of the default type with the smallest disk, 10 GiB |
| Production | A `data_nodes.type` that holds your load, such as from `large`. One server by default |
| High availability | `data_nodes = { count = 3 }` with three subnets, and `master_nodes = {}` |
| No break when a zone is lost | `standby = true` as well. It pays for a zone that waits |
| Very many writes, such as logs | Data nodes of the types `or2` or `om2`. They keep a copy in S3. Count on [no way back](#lifecycle-and-recreation) |
| Fast local disks | The types `i8g`, `i7i`, `r8gd` and similar. They take no disk settings |
| Heavy searches that sum up much | `coordinator_nodes` with at least the memory of a data node: `r7g.large.search` for `r7g.large.search` |
| Months of old logs | `warm_nodes`, with `cold = true` for the oldest |

- **Two zones without `master_nodes`** stop when the wrong zone is lost. `data_nodes.count = 2` gives two zones: take 1, or 3 and more.
- **With one server** an index cannot have a copy. Set `number_of_replicas` to 0 in your indexes, or the cluster [stays yellow](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/handling-errors.html#handling-errors-yellow-cluster-status).
- With two servers or more, copies protect the data only when the index has them: at least one for each index, and two with `standby`.
- Data moves to `warm_nodes` through a policy inside OpenSearch (Index State Management), not by itself.
- The price of a disk includes 250 MiB/s above 170 GiB, and 3 IOPS for each GiB above 1024 GiB. The module stays at 125 and 3000: set `mib_per_second` and `iops` yourself.

### Who gets in

A request passes three doors: the network, the policy of the domain, and the roles inside OpenSearch.

| Who | Policy of the domain | Inside OpenSearch |
| --- | --- | --- |
| `admin_role_arn` | Yes | All rights |
| A role of this account | `reader_policy_json` or `writer_policy_json` in the role, or `clients` | Map the role |
| A role of another account | `clients` | Map the role |
| People with a company login | `saml`: the policy then lets everybody reach the login | `admin_group` has all rights, map the other groups |
| Apps with a signed token | `jwt`: the same | Map the values of `roles_claim` |
| People of a user pool | `cognito`, and the role of the identity pool in `clients` | Map that role |
| People of IAM Identity Center | `identity_center`, through an OpenSearch UI application and its role in `clients` | Map the groups |

**Terraform cannot map roles inside OpenSearch.** The admin does it once, in the dashboards under Security, or with a signed request:

```bash
PUT _plugins/_security/api/rolesmapping/readall
{ "backend_roles": ["arn:aws:iam::111122223333:role/shop-prod-catalog"] }
```

Do the same for the role of `analytics/firehose` and `ai/knowledge-base`, with a role that may write their index. Until then they get "403".

- `access = "read"` may read everything and use the search paths. `write` may call every path. Both may also ask through another domain (`es:ESCrossClusterGet`). Rights for a single index belong inside OpenSearch.
- With `saml` or `jwt` the policy of the domain is open, as AWS asks for it. OpenSearch still checks every request, and in a VPC the security groups do too.
- For `saml` the identity provider wants two addresses. With `custom_domain` you know them before the first apply: the entity ID is its name, and the sign-on address is `<name>/_dashboards/_opendistro/_security/saml/acs`. Without it, take them from the console after the first apply.

### Dictionaries and plugins

`packages` takes a text file or a zip file from a bucket of this Region. Upload it before the apply. AWS cannot read a dictionary that is encrypted with a KMS key: take a bucket with `encryption = "aws_key"`. For a new version upload it under a new key: the same key is not seen. `package_paths` is what you name in the settings of an index. A plugin must be built for the exact `engine_version`: before an upgrade remove it, and add the new one after.

### Other VPCs, accounts and domains

- **Another VPC of this account:** `vpc_endpoints`, or a connection of the networks.
- **Another account:** it calls `aws_opensearch_vpc_endpoint` in its own VPC with this `arn`. Here you set `vpc_endpoint_accounts` and `clients`.
- **Search in several domains:** `connections`. This domain asks, the other one answers. With another account or Region its owner sets `accept_connections` with the ID from `connection_ids`. The role needs its rights at both domains: `clients`, or the policy outputs in the same account, and the mapping inside OpenSearch. If one of them is in a VPC, their networks must be connected (peering or transit gateway) and the security groups must let them reach each other. The asking domain needs the same version or a higher one, and none of them can be T3.

### Logs

Each type has its log group `/aws/opensearch/<domain>/<type>`. The slow logs and `audit` stay empty until you also turn them on inside OpenSearch: [limits for slow searches](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/createdomain-configure-slow-logs.html), and Security, Audit logs in the dashboards.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | `clients` with `vpc_endpoint_accounts`, and `opensearch_endpoints` of `network/vpc-endpoint` there, or `connections` between domains |
| Create it in another Region | `providers = { aws = aws.<alias> }`. Key, certificate and network must be there |
| Copy it to other Regions | The domain in the other Region sets `connections` to this one, and this one `accept_connections`. Then turn on the copy inside OpenSearch there (cross-cluster replication) |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-26.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Roles, index policies, slow log limits, alerts inside OpenSearch | Dashboards or the API of OpenSearch | Map the roles right after the first apply |
| Managed copy for disasters (from 3.7), pause of the hourly snapshots, the engine mode `OPTIMIZED`, outgoing traffic through your VPC | Console or AWS CLI | - |
| More than 150 `warm_nodes` | Console or AWS CLI | - |
| Going on although AWS warns (`AcceptedWarnings`), such as `CoordinatorNodeUndersized` | Console or AWS CLI | Take bigger `coordinator_nodes` |

### Not covered

| Left out | Reason |
| --- | --- |
| A master user with a password (`master_user_name`, `master_user_password`) | The provider keeps the password in the state. An IAM role is safer |
| One user of the company login with all rights (`master_user_name` of the SAML settings) | AWS keeps this user in the internal user database, which this module leaves off. Use `admin_group` |
| OpenSearch 1.x and 2.x, Elasticsearch, old server types | AWS ends their standard support in 2027 or before, or calls them previous generation |
| `gp2`, `io1` and magnetic disks | `gp3` is newer and enough for all current types |
| Requests without a login (`anonymous_auth_enabled`) | Only for old domains that move to fine-grained access. Here it is on from the start |
| `snapshot_options`, windows for Auto-Tune (`maintenance_schedule`) | Deprecated. AWS makes a snapshot every hour, and uses the quiet hours |
| OpenSearch UI applications | They serve many domains, so they are not part of one |
| Packages with a license or settings | Only for plugins of other companies |

### Lifecycle and recreation

| Change | Result |
| --- | --- |
| The name, the key, or a move between a VPC and the internet | **Refused at plan.** AWS would need a new domain, and the data would be gone |
| A lower `engine_version`, from `dualstack` to `ipv4` | The plan shows a replacement. **The apply fails and the old domain stays**, because the new one is made first and the name is taken |
| Another VPC | AWS refuses it |
| Servers, disks, zones, most settings | AWS copies the data to new servers (blue/green), also when disks change a second time within 6 hours. It takes from minutes to hours, without downtime |
| Data nodes to `or1`, `or2`, `om2` or `oi2` | **No way back to other types.** AWS writes this for `or1`; count on it for the others too. New data is found after 10 seconds at the earliest |
| A higher `engine_version` | Upgrade in place. Read [the changes](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/version-migration.html) first, and take a manual snapshot |
| `clients`, `alarms`, `alerts`, `tags` | Changed in place |
| `packages[*]`, `connections[*]` | Made again |

## Security & Compliance Guardrails

- HTTPS with TLS 1.2 or newer, encryption between the servers and encryption at rest cannot be turned off.
- Fine-grained access is always on, without a password and without anonymous access.
- A domain is private unless you set `public_access`. Security groups are yours; the module opens no port.
- The policy names your roles. It is open to everybody only with `saml` or `jwt`, which need it.
- The scanner rule AWS-0042 (audit logs) is skipped on the domain: all logs are off by default in this repository. Turn them on with `logs`, and `audit` in its `types`.
- The role for Cognito has the policy `AmazonOpenSearchServiceCognitoAccess` of AWS, which works on all pools of the account. AWS asks for it.

### Key policy

A key of `security/kms` needs nothing more for the data: whoever runs Terraform gives AWS a grant and needs `kms:CreateGrant` and `kms:DescribeKey`. For `logs` it must allow `logs.<region>.amazonaws.com`, and for an encrypted SNS topic `cloudwatch.amazonaws.com` and `events.amazonaws.com`, as the complete example shows. **If the key is deleted, the data is lost.**

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | **Not offered by AWS: a destroy deletes the domain with its data.** The automatic snapshots restore only this domain. Changes that would replace it are refused. Take a manual snapshot to your own bucket before a destroy. |
| Backup | AWS makes a snapshot every hour and keeps them for 14 days, for free. They restore only this domain, and leave out indexes with vectors in S3 (`ai.s3_vectors`). AWS Backup does not support it. |
| Encryption | Your key by default. `encryption = "aws_key"` uses the key of AWS. |
| Encryption in transit | Always, also between the servers. |
| Logging | Off. `logs.create = true` keeps them for 3 days. |
| Alarms | Off. See [Alarms](#alarms). |
| IAM | A role only for `cognito`, with your boundary and policies. |
| Public access | None. `public_access` puts the domain on the internet. |
| High availability | Off: one server in one zone. `data_nodes.count = 3` with three subnets, or with `public_access.zones = 3`, turns it on. `standby` for 99.99 percent. |
| Secrets | None. |
| Cost | By server, hour and disk, always, and by each GB in S3 for warm and cold data and for `or1`, `or2`, `om2` and `oi2`: [prices](https://aws.amazon.com/opensearch-service/pricing/). |

### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `cluster_red` | Red for 1 minute | A main shard has no server. Look for a full disk or a failed server |
| `cluster_yellow` | Yellow for 5 minutes. Only with two or more data nodes | Copies have no server. Add data nodes, or keep fewer copies |
| `writes_blocked` | 1 | Mostly a full disk. Delete old indexes or raise `disk_gib` |
| `disk_space` | 25 percent of a disk left, 20 GiB with own disks (MiB) | The same, before writes stop |
| `snapshot_failed` | 1 | Repair the cluster first |
| `node_missing` | One server less within an hour. With `coordinator_nodes` it can ring late: AWS does not say if its metric counts them, so the module leaves them out | AWS replaces it by itself |
| `cpu`, `warm_cpu`, `coordinator_cpu` | 80 percent for 45 minutes | Bigger or more servers |
| `memory` | 80 percent for 3 minutes | A bigger type, or fewer shards |
| `master_cpu`, `master_memory` | 50 and 80 percent | A bigger `master_nodes.type` |
| `search_queue`, `write_queue` | 500 and 100 waiting | More data nodes, or bigger and fewer bulk requests |
| `server_errors` | 10 percent of the requests for 15 minutes | Look at the load and the log `errors` |
| `key_disabled`, `key_lost` | 1 | Turn the key on again, or cancel its deletion, at once |

An alarm for servers or a key that you do not have does not exist.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-26: OpenSearch Service is on none of the AWS lists of ending services. OpenSearch 3.1 and later have no end date yet. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

A domain that survives the loss of a zone, with warm and cold storage, three kinds of login, an app and a partner, a dictionary, a connection to another domain, logs and alarms.

`support_search` is a small domain for a support team outside the VPC: on the internet, with a login through the user pool `support_login`. **Everybody can reach its address**, and only users of the pool get in.

These cannot be combined: `subnets` and `public_access`; `saml` and `cognito`; `warm_nodes` of the type `oi2` and `cold`; own disks and disk settings; T3 and `connections`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name `<application>-<environment>-<name>`. Letters, digits, _and -. Without domain_name a change is refused at plan, because it would delete the domain. | `string` | `**Required**` | Yes |
| `environment` | Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. | `string` | `**Required**` | Yes |
| `name` | Last part of every name `<application>-<environment>-<name>`. Letters, digits, _and -. Without domain_name a change is refused at plan, because it would delete the domain. | `string` | `**Required**` | Yes |
| `tags` | Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `domain_name` | Own name of the domain, 3 to 28 lowercase letters, digits and -. Null (default) is `<application>-<environment>-<name>`, which must then fit. A change is refused at plan, because it would delete the domain with its data. | `string` | `null` | No |
| `engine_version` | Version of OpenSearch, such as 3.9 (default). AWS offers 3.1, 3.3, 3.5, 3.7 and 3.9. Only 3.x: for 2.x and Elasticsearch AWS ends the standard support in 2027 and then charges more. A higher version upgrades in place. A lower one is not possible: the apply fails and the domain stays. | `string` | `"3.9"` | No |
| `data_nodes` | Servers that hold the data: type (m7g.medium.search), count (1, with public_access one for each of its zones) and disk_gib for each one (10, the smallest that AWS takes, and 20 for or1, or2 and om2). A full disk blocks writes, so raise disk_gib with your data. With one, the search is down when it or its zone fails. For high availability set count to 2 or more, best 3: with a private domain it takes one zone for each server, up to the number of subnets. iops (3000) and mib_per_second (125) are the speed of the disk. The price includes more for disks above 170 GiB, see the README. Types with own disks (i4i, i7i, i8g, i8ge, im4gn, oi2, r7gd, r8gd) take no disk settings. More than 10 servers need master_nodes. A change moves the data to new servers without downtime, but count on no way back from or1, or2, om2 and oi2 to other types. | `object({...})` | `{}` | No |
| `master_nodes` | Own servers that lead the domain and hold no data: type (m7g.medium.search) and count, 3 (default) or 5. Null (default) lets the data nodes do it. Take them for production, and for standby, coordinator_nodes and warm_nodes, which need them. | `object({...})` | `null` | No |
| `coordinator_nodes` | Own servers that take the requests and join the answers, for heavy searches: type (m7g.medium.search, like the data nodes; take the size of your data nodes when they are larger) and count (2). Each needs at least the memory of a data node (up to 64 GiB), and all together 10 percent of their CPUs, or AWS stops the change. Null (default) lets the data nodes do it. To take them away again set enabled = false first: when the input only goes, AWS keeps them, and you pay. Needs master_nodes. | `object({...})` | `null` | No |
| `warm_nodes` | Cheaper servers for old data, which lies in S3: type (ultrawarm1.medium.search) and count (2). ultrawarm1 types hold data that is only read, and allow cold = true, the cheapest place for data that nobody searches. oi2 types up to 8xlarge can also write, and need data nodes of the types or1, or2, om2 or oi2. Null (default) is off. Needs master_nodes. Your index policies move the data. | `object({...})` | `null` | No |
| `standby` | Keep one of three zones ready but idle, so that the loss of a zone is not felt: 99.99 percent in place of 99.9. Needs three subnets, master_nodes and data nodes in multiples of three. Each index then needs two copies. | `bool` | `false` | No |
| `subnets` | Private subnets by zone name, one for each zone, 1 to 3, such as { eu-west-1a = subnet-... }. subnet_ids_by_zone of network/vpc fits. The domain takes one zone for each data node, the first by zone name, so with the default of one server only the first subnet is used. Each used one needs three free addresses for each data node in it. Leave it out only with public_access. A domain cannot move between a VPC and the internet, or to another VPC. | `map(string)` | `{}` | No |
| `security_group_ids` | Security groups of the domain, 1 to 5. They must allow port 443 from your apps and people. Needed with subnets. Make them with network/security-group. | `list(string)` | `[]` | No |
| `public_access` | Put the domain on the internet in place of a VPC, in this number of zones (1), with at least one data node in each; 2 or 3 are high availability. Everybody can then reach the address, and only the login protects the data. Null (default) keeps it private. It cannot be changed later. | `object({...})` | `null` | No |
| `ip_type` | Addresses of the domain: ipv4 (default) or dualstack, which adds IPv6. There is no way back from dualstack: the apply then fails and the domain stays. | `string` | `"ipv4"` | No |
| `tls_policy` | Oldest TLS that clients may use. The default takes TLS 1.2 with forward secrecy and TLS 1.3. | `string` | `"Policy-Min-TLS-1-2-PFS-2023-10"` | No |
| `custom_domain` | Own name for the domain, such as search.example.com, with the ARN of its certificate from security/acm in this Region. Point a CNAME record at the output endpoint. | `object({...})` | `null` | No |
| `encryption` | Encryption of the data: customer_key uses kms_key_arn, aws_key uses the key of AWS for OpenSearch. A change is refused at plan, because AWS would need a new domain. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key for the data and the logs. Needed with encryption customer_key. Create it with security/kms. A change is refused at plan, because AWS would need a new domain. | `string` | `null` | With `customer_key` |
| `admin_role_arn` | ARN of the IAM role that may do everything in the domain and gives rights to others there. Use a role that only few people can take, not the role of an app. | `string` | `**Required**` | Yes |
| `clients` | IAM roles and users that the policy of the domain lets in, by a label: principal_arns and access, read (default) or write. Needed for other accounts; roles of this account can also use reader_policy_json or writer_policy_json. This opens only the outer door: map the role inside OpenSearch too, or it sees nothing. | `map(object({...}))` | `{}` | No |
| `saml` | Login to the dashboards with your company login (SAML): entity_id (an address) and metadata_xml of the identity provider, admin_group (gets all rights), group_attribute, user_attribute, and session_minutes (60). The policy of the domain then lets requests without an IAM role reach the login. | `object({...})` | `null` | No |
| `cognito` | Login to the dashboards with a user pool of security/cognito, which needs its input domain: user_pool_id and identity_pool_id. Name the role of the identity pool in clients. The module makes the role that OpenSearch needs, with managed_policy_arns and permissions_boundary_arn, or takes role = { arn }. | `object({...})` | `null` | No |
| `jwt` | Login of apps with a signed token (JWT): jwks_url, where the public keys are, or public_key as PEM. user_claim (sub) and roles_claim (roles) say where the name and the roles are in the token. The policy of the domain then lets requests without an IAM role reach the login. | `object({...})` | `null` | No |
| `identity_center` | Let people of IAM Identity Center use the domain through an OpenSearch UI application: instance_arn, user_name_from (UserId, UserName or Email) and group_name_from (GroupId or GroupName). It does not change the login of the dashboards of the domain. | `object({...})` | `null` | No |
| `ai` | Features for AI. natural_language lets people ask in plain words, which AWS answers with a model; AWS turns it on by itself for new domains. s3_vectors keeps vectors in S3 for less money; it needs data nodes of the types or1, or2, om2 or oi2, and its indexes are not in the backups of AWS. gpu_vectors builds vector indexes on GPUs, paid by use. Null (default) leaves them as they are. To turn one off, set it to false and do not remove ai, because AWS then keeps it on. Before you turn off s3_vectors, delete the indexes that use it. | `object({...})` | `null` | No |
| `maintenance` | Work of AWS on the domain, always in the ten quiet hours after start_hour and start_minute in UTC (0:00). software_updates (true) installs new service software. auto_tune (true) adjusts memory and queues, not on T3. save_capacity = true changes nodes in small groups, for big domains where AWS has too few free servers. | `object({...})` | `{}` | No |
| `advanced_options` | Settings of OpenSearch that AWS lets you change, as strings: rest.action.multi.allow_explicit_index, indices.fielddata.cache.size, indices.query.bool.max_clause_count and override_main_response_version. Empty (default) keeps the values of AWS. | `map(string)` | `{}` | No |
| `packages` | Own dictionaries and plugins from S3, by a label: bucket, key, and type dictionary (default, a text file) or plugin (a zip file for this engine_version). A dictionary must not be encrypted with a KMS key. A new file at the same key is not seen: use a new key. At most 32 characters for `<domain>-<label>`. | `map(object({...}))` | `{}` | No |
| `vpc_endpoints` | Entrances to the domain in other VPCs of this account, by a label: subnet_ids, one for each zone, and security_group_ids that allow port 443. Each one is paid by the hour. Only for a domain in a VPC. | `map(object({...}))` | `{}` | No |
| `vpc_endpoint_accounts` | Other accounts that may make an entrance to this domain in their own VPC. Their roles also need an entry in clients. | `set(string)` | `[]` | No |
| `connections` | Other domains that this one may search or copy from, by a label that you use in the query as `<label>:<index>`: domain_arn, and skip_when_down = true to answer without it when it cannot be reached. Not with T3. A domain of this account and Region is accepted here; the owner of any other one accepts it with accept_connections. | `map(object({...}))` | `{}` | No |
| `accept_connections` | Connections that a domain of another account or Region asked for, by a label: the ID from its output connection_ids. | `map(string)` | `{}` | No |
| `logs` | Logs of the domain in CloudWatch, off by default: set create = true. types: errors, slow_searches and slow_writes (default), and audit, which says who did what. Each has its own log group for retention_in_days (3). Slow logs and audit also need a setting inside OpenSearch, see the README. | `object({...})` | `{}` | No |
| `alarms` | CloudWatch alarms, off by default: set create = true. Keys and defaults are in the README, such as cluster_red, disk_space (25 percent of the disk left), cpu (80 percent) and node_missing. nodes that you do not have get no alarm. | `object({...})` | `{}` | No |
| `alerts` | Messages to an SNS topic about events that have no metric, by your own label, off by default. events: cluster (red cluster repaired from a backup), warnings (disk, shards, memory, a server that is replaced), software (updates of AWS), auto_tune, domain (key or change problems) and vpc_endpoints. Default: cluster, warnings, software and domain. enabled = false pauses it. The topic and its key must allow events.amazonaws.com. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the domain, `<account>/<name>`. | No |
| `arn` | ARN of the domain, for destination.opensearch.domain_arn of analytics/firehose, store.opensearch of ai/knowledge-base, data_sources of integration/appsync and connections of another domain. | No |
| `name` | Name of the domain. | No |
| `endpoint` | Host name of the domain without https://, for the settings of apps, store.opensearch.endpoint of ai/knowledge-base, and the CNAME record of custom_domain. | No |
| `dashboard_url` | Address of the dashboards. In a VPC it opens only from networks that the security groups let in. With saml it is never the dualstack address, because SAML does not work there. | No |
| `reader_policy_json` | IAM policy for a role of this account that reads and searches. Attach it with inline_policies of security/iam/role, and map the role inside OpenSearch. | No |
| `writer_policy_json` | IAM policy for a role of this account that reads and writes. Attach it with inline_policies of security/iam/role, and map the role inside OpenSearch. | No |
| `vpc_endpoint_addresses` | Label of each entry of vpc_endpoints to its host name, for the apps in that VPC. | No |
| `connection_ids` | Label of each connection to its ID, for accept_connections of the other domain. | No |
| `package_paths` | Label of each package to the path that you name in the settings of an index, such as analyzers/F111111111. | No |
| `log_group_arns` | Type of each log to the ARN of its log group, for subscriptions. Empty when logs are off. | No |
| `alarm_arns` | Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off. | No |
| `alert_rule_arns` | Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic. | No |

## Known caveats

| What you see | Why | Do |
| --- | --- | --- |
| "Before you can proceed, you must enable a service-linked role" | The role for private domains is missing | [Before the first domain](#before-the-first-domain) |
| "The Resource Access Policy specified for the CloudWatch Logs log group does not grant sufficient permissions" | The policy of a new log group needs some seconds | Apply again |
| 403 with `security_exception` | The role is not mapped inside OpenSearch | [Who gets in](#who-gets-in) |
| 403 "User ... is not authorized to perform: es:ESHttp..." | The policy of the domain or of the role is missing | `clients`, or the policy outputs |
| An apply takes an hour | AWS copies the data to new servers | Wait. Do not start a second change |
| A feature of `ai` stays on after `ai` is removed | The provider leaves it as it is | Set the feature to `false` |
| `ValidationException` about a server type | Not every Region has every type | Another type, see the [prices](https://aws.amazon.com/opensearch-service/pricing/) of your Region |

[Quotas](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/limits.html): 80 servers in a domain by default (can be raised), 1,000 shards on a server by default, and a size of the disk that depends on the type. The module checks only the biggest size.

### Sandbox test

`tests/sandbox` makes a key and a domain with one server, two logs and alarms, then changes disk, logs and policy, and at the end adds master and coordinator nodes. How to run it: [module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var` for `sandbox_region`, `sandbox_zone`, `sandbox_subnet_id`, `sandbox_security_group_id` and `sandbox_principal_arn`, an IAM role.
- It takes about an hour, and needs the service-linked role.
- The key stays in "Pending deletion" for 7 days.
- It does not test logins, more zones, packages or connections.

## AWS References

- Versions and their end: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/what-is.html#choosing-version>
- Server types: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/supported-instance-types.html>
- Zones and standby: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/managedomains-multiaz.html>
- Rights inside OpenSearch: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/fgac.html>
- SAML: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/saml.html>
- Alarms: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/cloudwatch-alarms.html>
- Events: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/monitoring-events.html>
- Snapshots: <https://docs.aws.amazon.com/opensearch-service/latest/developerguide/managedomains-snapshots.html>
