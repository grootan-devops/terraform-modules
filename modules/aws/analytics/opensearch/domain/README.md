# Amazon OpenSearch Service Module

A search engine for texts, logs and vectors, on servers that you choose, with dashboards.

With only the required inputs you get a private, encrypted domain with one small server in each of your zones. Nobody gets in but your admin role, and there is no password.

### Architecture & Managed Resources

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

#### Which one?

| You want | Use |
| --- | --- |
| The same load all day, plugins, SAML inside the domain, old data in cheap storage | This module |
| No servers to choose, load that comes and goes | [`analytics/opensearch/serverless`](../serverless) |
| Collect, change and load data into either of them, without own code | [`analytics/opensearch/ingestion`](../ingestion), next to this module |
| Only vectors for AI, at the lowest price | [`storage/s3/vector`](../../../storage/s3/vector/README.md) |

#### One for many, or one each?

A domain has a fixed price per hour for its servers, also when nobody searches. Several small apps can share one: each gets its own indexes, and roles inside OpenSearch keep them apart. They then share the load, the version and the restarts. Take another domain for much load, or for data that another team must never reach.

#### Before the first domain

A private domain needs the role `AWSServiceRoleForAmazonOpenSearchService`, once per account. The console makes it by itself, Terraform does not. If it is missing, run once:

```bash
aws iam create-service-linked-role --aws-service-name opensearchservice.amazonaws.com
```

#### Servers

| You need | Set |
| --- | --- |
| To try it out | `data_nodes = { type = "t3.small.search", count = 1, disk_gib = 10 }` with one subnet |
| Production | Three subnets, `master_nodes = {}`, and data nodes from `large` |
| No break when a zone is lost | `standby = true` as well. It pays for a zone that waits |
| Very many writes, such as logs | Data nodes of the types `or2` or `om2`. They keep a copy in S3 |
| Fast local disks | The types `i8g`, `i7i`, `r8gd` and similar. They take no disk settings |
| Heavy searches that sum up much | `coordinator_nodes` |
| Months of old logs | `warm_nodes`, with `cold = true` for the oldest |

- **Two zones without `master_nodes`** stop when the wrong zone is lost. Take one zone, or three.
- Copies protect the data only when the index has them: at least one for each index, and two with `standby`.
- Data moves to `warm_nodes` through a policy inside OpenSearch (Index State Management), not by itself.
- For disks above 3 TiB, AWS allows and includes more speed. Set `iops` and `mib_per_second` yourself there.

#### Who gets in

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

- `access = "read"` may read everything and use the search paths. `write` may call every path. Rights for a single index belong inside OpenSearch.
- With `saml` or `jwt` the policy of the domain is open, as AWS asks for it. OpenSearch still checks every request, and in a VPC the security groups do too.

#### Dictionaries and plugins

`packages` takes a text file or a zip file from a bucket of this Region. For a new version upload it under a new key: the same key is not seen. `package_paths` is what you name in the settings of an index. A plugin must be built for the exact `engine_version`: before an upgrade remove it, and add the new one after.

#### Other VPCs, accounts and domains

- **Another VPC of this account:** `vpc_endpoints`, or a connection of the networks.
- **Another account:** it calls `aws_opensearch_vpc_endpoint` in its own VPC with this `arn`. Here you set `vpc_endpoint_accounts` and `clients`.
- **Search in several domains:** `connections`. This domain asks, the other one answers. With another account or Region its owner sets `accept_connections` with the ID from `connection_ids`, and must also allow the role in its policy.

#### Logs

Each type has its log group `/aws/opensearch/<domain>/<type>`. The slow logs and `audit` stay empty until you also turn them on inside OpenSearch: [limits for slow searches](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/createdomain-configure-slow-logs.html), and Security, Audit logs in the dashboards.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | `clients` with `vpc_endpoint_accounts`, or `connections` between domains |
| Create it in another Region | `providers = { aws = aws.<alias> }`. Key, certificate and network must be there |
| Copy it to other Regions | `connections` to a domain in the other Region, then turn on the copy inside OpenSearch (cross-cluster replication) |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-26.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Roles, index policies, slow log limits, alerts inside OpenSearch | Dashboards or the API of OpenSearch | Map the roles right after the first apply |
| Managed copy for disasters (from 3.7), pause of the hourly snapshots, the engine mode `OPTIMIZED`, outgoing traffic through your VPC | Console or AWS CLI | - |

#### Not covered

| Left out | Reason |
| --- | --- |
| A master user with a password | The provider keeps the password in the state. An IAM role is safer |
| OpenSearch 1.x and 2.x, Elasticsearch, old server types | AWS ends their standard support in 2027 or before, or calls them previous generation |
| `gp2`, `io1` and magnetic disks | `gp3` is newer and enough for all current types |
| `snapshot_options`, windows for Auto-Tune | Deprecated. AWS makes a snapshot every hour, and uses the quiet hours |
| OpenSearch UI applications | They serve many domains, so they are not part of one |
| Packages with a license or settings | Only for plugins of other companies |

#### Lifecycle and recreation

| Change | Result |
| --- | --- |
| The name, the key, or a move between a VPC and the internet | **Refused at plan.** AWS would need a new domain, and the data would be gone |
| A lower `engine_version`, from `dualstack` to `ipv4` | The plan shows a replacement. **The apply fails and the old domain stays**, because the new one is made first and the name is taken |
| Another VPC | AWS refuses it |
| Servers, disks, zones, most settings | AWS copies the data to new servers (blue/green). It takes from minutes to hours, without downtime. Disks can be changed again only after 6 hours |
| A higher `engine_version` | Upgrade in place. Read [the changes](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/version-migration.html) first, and take a manual snapshot |
| `clients`, `alarms`, `alerts`, `tags` | Changed in place |
| `packages[*]`, `connections[*]` | Made again |

### Security & Compliance Guardrails

- HTTPS with TLS 1.2 or newer, encryption between the servers and encryption at rest cannot be turned off.
- Fine-grained access is always on, without a password and without anonymous access.
- A domain is private unless you set `public_access`. Security groups are yours; the module opens no port.
- The policy names your roles. It is open to everybody only with `saml` or `jwt`, which need it.
- The scanner rule AWS-0042 (audit logs) is skipped on the domain: all logs are off by default in this repository. Turn them on with `logs`, and `audit` in its `types`.
- The role for Cognito has the policy `AmazonOpenSearchServiceCognitoAccess` of AWS, which works on all pools of the account. AWS asks for it.

#### Key policy

A key of `security/kms` needs nothing more for the data: whoever runs Terraform gives AWS a grant and needs `kms:CreateGrant` and `kms:DescribeKey`. For `logs` it must allow `logs.<region>.amazonaws.com`, and for an encrypted SNS topic `cloudwatch.amazonaws.com` and `events.amazonaws.com`, as the complete example shows. **If the key is deleted, the data is lost.**

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | **Not offered by AWS: a destroy deletes the domain with its data.** The automatic snapshots restore only this domain. Changes that would replace it are refused. Take a manual snapshot to your own bucket before a destroy. |
| Backup | AWS makes a snapshot every hour and keeps them for 14 days, for free. They restore only this domain. AWS Backup does not support it. |
| Encryption | Your key by default. `encryption = "aws_key"` uses the key of AWS. |
| Encryption in transit | Always, also between the servers. |
| Logging | Off. `logs.create = true` keeps them for 3 days. |
| Alarms | Off. See [Alarms](#alarms). |
| IAM | A role only for `cognito`, with your boundary and policies. |
| Public access | None. `public_access` puts the domain on the internet. |
| High availability | One server in each subnet, so three zones with three subnets. `standby` for 99.99 percent. |
| Secrets | None. |
| Cost | By server, hour and disk, always: [prices](https://aws.amazon.com/opensearch-service/pricing/). |

#### Alarms

| Alarm | Fires at | What to do |
| --- | --- | --- |
| `cluster_red` | Red for 1 minute | A main shard has no server. Look for a full disk or a failed server |
| `cluster_yellow` | Yellow for 5 minutes | Copies have no server. Add data nodes, or keep fewer copies |
| `writes_blocked` | 1 | Mostly a full disk. Delete old indexes or raise `disk_gib` |
| `disk_space` | 25 percent of a disk left, 20 GiB with own disks (MiB) | The same, before writes stop |
| `snapshot_failed` | 1 | Repair the cluster first |
| `node_missing` | One server less within an hour | AWS replaces it by itself |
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

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/domain?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "search"
  kms_key_arn        = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  admin_role_arn     = "arn:aws:iam::111122223333:role/search-admin"
  security_group_ids = ["sg-0123456789abcdef0"]

  subnets = {
    eu-west-1a = "subnet-0123456789abcdef0"
    eu-west-1b = "subnet-0123456789abcdef1"
    eu-west-1c = "subnet-0123456789abcdef2"
  }
}
```

### Complete Production Example

A domain that survives the loss of a zone, with warm and cold storage, three kinds of login, an app and a partner, a dictionary, a connection to another domain, logs and alarms.

These cannot be combined: `subnets` and `public_access`; `saml` and `cognito`; `warm_nodes` of the type `oi2` and `cold`; own disks and disk settings. `cognito` and `public_access` are therefore not in the example.

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/opensearch/shop-prod-search/*"] },
      ]
    }

    messages = {
      principals = { Service = ["cloudwatch.amazonaws.com", "events.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:sns:topicArn", values = ["arn:aws:sns:eu-west-1:111122223333:shop-prod-search"] },
      ]
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.10.0/24", "eu-west-1b" = "10.0.11.0/24", "eu-west-1c" = "10.0.12.0/24" }
    }
  }
}

module "security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search"
  vpc_id      = module.vpc.id

  ingress = {
    https = { cidr_ipv4 = "10.0.0.0/16", from_port = 443, to_port = 443, description = "HTTPS from the VPC" }
  }
}

module "admin_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search-admin"

  trusted_principals = {
    platform = { arns = ["arn:aws:iam::111122223333:role/platform-engineer"] }
  }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "catalog"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    search = { json = module.search.writer_policy_json }
  }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search-files"
  encryption  = "aws_key"
}

module "topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions = [
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:events:eu-west-1:111122223333:rule/shop-prod-search-opensearch-*"] },
      ]
    }
  }
}

module "search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/domain?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "search"
  tags           = { Team = "catalog" }
  domain_name    = "shop-prod-search"
  engine_version = "3.9"

  data_nodes        = { type = "or2.large.search", count = 3, disk_gib = 200, iops = 3000, mib_per_second = 125 }
  master_nodes      = { type = "m7g.large.search", count = 3 }
  coordinator_nodes = { type = "m7g.large.search", count = 3 }
  warm_nodes        = { type = "ultrawarm1.medium.search", count = 3, cold = true }
  standby           = true

  subnets            = module.vpc.subnet_ids_by_zone["private"]
  security_group_ids = [module.security_group.id]
  ip_type            = "ipv4"
  tls_policy         = "Policy-Min-TLS-1-2-PFS-2023-10"
  encryption         = "customer_key"
  kms_key_arn        = module.kms.arn

  custom_domain = {
    name            = "search.example.com"
    certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  admin_role_arn = module.admin_role.arn

  clients = {
    catalog = { principal_arns = [module.app_role.arn], access = "write" }
    partner = { principal_arns = ["arn:aws:iam::444455556666:role/search"], access = "read" }
  }

  saml = {
    entity_id       = "https://login.example.com/saml"
    metadata_xml    = "<EntityDescriptor entityID=\"https://login.example.com/saml\"></EntityDescriptor>"
    admin_group     = "search-admins"
    group_attribute = "groups"
    user_attribute  = "email"
    session_minutes = 480
  }

  jwt = {
    jwks_url    = "https://login.example.com/.well-known/jwks.json"
    user_claim  = "sub"
    roles_claim = "roles"
  }

  identity_center = {
    instance_arn    = "arn:aws:sso:::instance/ssoins-1234567890abcdef"
    user_name_from  = "UserName"
    group_name_from = "GroupName"
  }

  ai = { natural_language = false, s3_vectors = true, gpu_vectors = false }

  maintenance = {
    start_hour       = 22
    start_minute     = 0
    software_updates = true
    auto_tune        = true
    save_capacity    = false
  }

  advanced_options = { "indices.query.bool.max_clause_count" = "2048" }

  packages = {
    synonyms = { bucket = module.files.name, key = "synonyms-1.txt", type = "dictionary" }
  }

  vpc_endpoints = {
    office = { subnet_ids = ["subnet-0fedcba9876543210"], security_group_ids = ["sg-0fedcba9876543210"] }
  }

  vpc_endpoint_accounts = ["444455556666"]

  connections = {
    logs = { domain_arn = "arn:aws:es:eu-west-1:444455556666:domain/shop-prod-logs", skip_when_down = true }
  }

  accept_connections = { reports = "a1b2c3d4-5678-90ab-cdef-111122223333" }

  logs = {
    create            = true
    types             = ["errors", "slow_searches", "slow_writes", "audit"]
    retention_in_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.topic.arn
    disabled      = ["cluster_yellow"]
    thresholds    = { cpu = 70 }
  }

  alerts = {
    team = { sns_topic_arn = module.topic.arn, events = ["cluster", "domain", "software", "warnings"], enabled = true }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. Without domain_name a change is refused at plan, because it would delete the domain. | `string` | `**Required**` | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. | `string` | `**Required**` | Yes |
| `name` | Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -. Without domain_name a change is refused at plan, because it would delete the domain. | `string` | `**Required**` | Yes |
| `tags` | Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win. | `map(string)` | `{}` | No |
| `domain_name` | Own name of the domain, 3 to 28 lowercase letters, digits and -. Null (default) is <application>-<environment>-<name>, which must then fit. A change is refused at plan, because it would delete the domain with its data. | `string` | `null` | No |
| `engine_version` | Version of OpenSearch, such as 3.9 (default). Only 3.x: for 2.x and Elasticsearch AWS ends the standard support in 2027 and then charges more. A higher version upgrades in place. A lower one is not possible: the apply fails and the domain stays. | `string` | `"3.9"` | No |
| `data_nodes` | Servers that hold the data: type (m7g.medium.search), count (one for each zone) and disk_gib for each one (50). iops (3000) and mib_per_second (125) are the speed of the disk; more costs more. Types with own disks (i4i, i7i, i8g, i8ge, im4gn, oi2, r7gd, r8gd) take no disk settings. A change moves the data to new servers without downtime. | `object({...})` | `{}` | No |
| `master_nodes` | Own servers that lead the domain and hold no data: type (m7g.medium.search) and count, 3 (default) or 5. Null (default) lets the data nodes do it. Take them for production, and for standby, coordinator_nodes and warm_nodes, which need them. | `object({...})` | `null` | No |
| `coordinator_nodes` | Own servers that take the requests and join the answers, for heavy searches: type (m7g.large.search) and count (2). Null (default) lets the data nodes do it. Needs master_nodes. | `object({...})` | `null` | No |
| `warm_nodes` | Cheaper servers for old data, which lies in S3: type (ultrawarm1.medium.search) and count (2). ultrawarm1 types hold data that is only read, and allow cold = true, the cheapest place for data that nobody searches. oi2 types up to 8xlarge can also write, and need data nodes of the types or1, or2, om2 or oi2. Null (default) is off. Needs master_nodes. Your index policies move the data. | `object({...})` | `null` | No |
| `standby` | Keep one of three zones ready but idle, so that the loss of a zone is not felt: 99.99 percent in place of 99.9. Needs three subnets, master_nodes and data nodes in multiples of three. Each index then needs two copies. | `bool` | `false` | No |
| `subnets` | Private subnets by zone name, one for each zone, 1 to 3, such as { eu-west-1a = subnet-... }. subnet_ids_by_zone of network/vpc fits. Each needs three free addresses for each data node in it. Leave it out only with public_access. A domain cannot move between a VPC and the internet, or to another VPC. | `map(string)` | `{}` | No |
| `security_group_ids` | Security groups of the domain, 1 to 5. They must allow port 443 from your apps and people. Needed with subnets. Make them with network/security-group. | `list(string)` | `[]` | No |
| `public_access` | Put the domain on the internet in place of a VPC, in this number of zones (3). Everybody can then reach the address, and only the login protects the data. Null (default) keeps it private. It cannot be changed later. | `object({...})` | `null` | No |
| `ip_type` | Addresses of the domain: ipv4 (default) or dualstack, which adds IPv6. There is no way back from dualstack: the apply then fails and the domain stays. | `string` | `"ipv4"` | No |
| `tls_policy` | Oldest TLS that clients may use. The default takes TLS 1.2 with forward secrecy and TLS 1.3. | `string` | `"Policy-Min-TLS-1-2-PFS-2023-10"` | No |
| `custom_domain` | Own name for the domain, such as search.example.com, with the ARN of its certificate from security/acm in this Region. Point a CNAME record at the output endpoint. | `object({...})` | `null` | No |
| `encryption` | Encryption of the data: customer_key uses kms_key_arn, aws_key uses the key of AWS for OpenSearch. A change is refused at plan, because AWS would need a new domain. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of your KMS key for the data and the logs. Needed with encryption customer_key. Create it with security/kms. A change is refused at plan, because AWS would need a new domain. | `string` | `null` | With `customer_key` |
| `admin_role_arn` | ARN of the IAM role that may do everything in the domain and gives rights to others there. Use a role that only few people can take, not the role of an app. | `string` | `**Required**` | Yes |
| `clients` | IAM roles and users that the policy of the domain lets in, by a label: principal_arns and access, read (default) or write. Needed for other accounts; roles of this account can also use reader_policy_json or writer_policy_json. This opens only the outer door: map the role inside OpenSearch too, or it sees nothing. | `map(object({...}))` | `{}` | No |
| `saml` | Login to the dashboards with your company login (SAML): entity_id and metadata_xml of the identity provider, admin_group (gets all rights), group_attribute, user_attribute, and session_minutes (60). The policy of the domain then lets requests without an IAM role reach the login. | `object({...})` | `null` | No |
| `cognito` | Login to the dashboards with a user pool of security/cognito: user_pool_id and identity_pool_id. Name the role of the identity pool in clients. The module makes the role that OpenSearch needs, with managed_policy_arns and permissions_boundary_arn, or takes role = { arn }. | `object({...})` | `null` | No |
| `jwt` | Login of apps with a signed token (JWT): jwks_url, where the public keys are, or public_key as PEM. user_claim (sub) and roles_claim (roles) say where the name and the roles are in the token. The policy of the domain then lets requests without an IAM role reach the login. | `object({...})` | `null` | No |
| `identity_center` | Let people of IAM Identity Center use the domain through an OpenSearch UI application: instance_arn, user_name_from (UserId, UserName or Email) and group_name_from (GroupId or GroupName). It does not change the login of the dashboards of the domain. | `object({...})` | `null` | No |
| `ai` | Features for AI. natural_language lets people ask in plain words, which AWS answers with a model; AWS turns it on by itself for new domains. s3_vectors keeps vectors in S3 for less money. gpu_vectors builds vector indexes on GPUs, paid by use. Null (default) leaves them as they are. To turn one off, set it to false and do not remove ai. | `object({...})` | `null` | No |
| `maintenance` | Work of AWS on the domain, always in the ten quiet hours after start_hour and start_minute in UTC (0:00). software_updates (true) installs new service software. auto_tune (true) adjusts memory and queues, not on T3. save_capacity = true changes nodes in small groups, for big domains where AWS has too few free servers. | `object({...})` | `{}` | No |
| `advanced_options` | Settings of OpenSearch that AWS lets you change, as strings: rest.action.multi.allow_explicit_index, indices.fielddata.cache.size, indices.query.bool.max_clause_count and override_main_response_version. Empty (default) keeps the values of AWS. | `map(string)` | `{}` | No |
| `packages` | Own dictionaries and plugins from S3, by a label: bucket, key, and type dictionary (default, a text file) or plugin (a zip file for this engine_version). A new file at the same key is not seen: use a new key. At most 32 characters for <domain>-<label>. | `map(object({...}))` | `{}` | No |
| `vpc_endpoints` | Entrances to the domain in other VPCs of this account, by a label: subnet_ids, one for each zone, and security_group_ids that allow port 443. Each one is paid by the hour. Only for a domain in a VPC. | `map(object({...}))` | `{}` | No |
| `vpc_endpoint_accounts` | Other accounts that may make an entrance to this domain in their own VPC. Their roles also need an entry in clients. | `set(string)` | `[]` | No |
| `connections` | Other domains that this one may search or copy from, by a label that you use in the query as <label>:<index>: domain_arn, and skip_when_down = true to answer without it when it cannot be reached. A domain of this account and Region is accepted here; the owner of any other one accepts it with accept_connections. | `map(object({...}))` | `{}` | No |
| `accept_connections` | Connections that a domain of another account or Region asked for, by a label: the ID from its output connection_ids. | `map(string)` | `{}` | No |
| `logs` | Logs of the domain in CloudWatch, off by default: set create = true. types: errors, slow_searches and slow_writes (default), and audit, which says who did what. Each has its own log group for retention_in_days (3). Slow logs and audit also need a setting inside OpenSearch, see the README. | `object({...})` | `{}` | No |
| `alarms` | CloudWatch alarms, off by default: set create = true. Keys and defaults are in the README, such as cluster_red, disk_space (25 percent of the disk left), cpu (80 percent) and node_missing. nodes that you do not have get no alarm. | `object({...})` | `{}` | No |
| `alerts` | Messages to an SNS topic about events that have no metric, by your own label, off by default. events: cluster (red cluster repaired from a backup), warnings (disk, shards, memory, a server that is replaced), software (updates of AWS), auto_tune, domain (key or change problems) and vpc_endpoints. Default: cluster, warnings, software and domain. enabled = false pauses it. The topic and its key must allow events.amazonaws.com. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the domain, <account>/<name>. | No |
| `arn` | ARN of the domain, for destination.opensearch.domain_arn of analytics/firehose, store.opensearch of ai/knowledge-base, data_sources of integration/appsync and connections of another domain. | No |
| `name` | Name of the domain. | No |
| `endpoint` | Host name of the domain without https://, for the settings of apps, store.opensearch.endpoint of ai/knowledge-base, and the CNAME record of custom_domain. | No |
| `dashboard_url` | Address of the dashboards. In a VPC it opens only from networks that the security groups let in. | No |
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

`tests/sandbox` makes a key and a domain with one server, two logs and alarms, then changes disk, logs and policy. How to run it: [module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var` for `sandbox_region`, `sandbox_zone`, `sandbox_subnet_id`, `sandbox_security_group_id` and `sandbox_principal_arn`, an IAM role.
- It takes about an hour, and needs the service-linked role.
- The key stays in "Pending deletion" for 7 days.
- It does not test logins, more zones, packages or connections.

## AWS References

- Versions and their end: https://docs.aws.amazon.com/opensearch-service/latest/developerguide/what-is.html#choosing-version
- Server types: https://docs.aws.amazon.com/opensearch-service/latest/developerguide/supported-instance-types.html
- Zones and standby: https://docs.aws.amazon.com/opensearch-service/latest/developerguide/managedomains-multiaz.html
- Rights inside OpenSearch: https://docs.aws.amazon.com/opensearch-service/latest/developerguide/fgac.html
- SAML: https://docs.aws.amazon.com/opensearch-service/latest/developerguide/saml.html
- Alarms: https://docs.aws.amazon.com/opensearch-service/latest/developerguide/cloudwatch-alarms.html
- Events: https://docs.aws.amazon.com/opensearch-service/latest/developerguide/monitoring-events.html
- Snapshots: https://docs.aws.amazon.com/opensearch-service/latest/developerguide/managedomains-snapshots.html
