# AWS OpenSearch Service Domain Module

Creates one Amazon OpenSearch Service domain (OpenSearch engine only), encrypted at rest with the caller's KMS key. Node-to-node encryption and HTTPS are always on, and fine-grained access control uses an IAM master user. By default the domain sits in a VPC behind a default-deny security group. The module also creates the domain access policy, CloudWatch log groups for log publishing, optional alarms, and the Cognito access role. It is the search and analytics store of a stack; clients reach it with signed HTTPS requests.

Validated against `hashicorp/aws` 6.75.0. Unit tests run on Terraform 1.16.0.

### Architecture & Managed Resources

![analytics/opensearch/domain architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

The diagram follows `docs/assets/architecture-template.svg` (standard 11). The table lists every resource and when it is created; the flow is described below it.

| Resource | Owned or referenced | Created when |
| --- | --- | --- |
| `aws_opensearch_domain.this` | Owned | Always |
| `aws_opensearch_domain_saml_options.this` | Owned | `saml` is set |
| `aws_security_group.this` (no inline rules, no egress) | Owned | `network` is set |
| `aws_vpc_security_group_ingress_rule.this` (TCP 443, one per source security group) | Owned | One per `network.ingress_security_group_ids` entry |
| `module.log_group` (`observability/cloudwatch/log-group`): log group `/aws/opensearch/domains/<domain>/<type>`, encrypted with `kms_key_arn`, plus a log-group-scoped resource policy for `es.amazonaws.com` | Owned | One per `logging.log_types` entry |
| `module.alarms` (`observability/cloudwatch/alarm`) | Owned | `alarms.create = true` |
| `module.cognito_role` (`security/iam/role`): trust `opensearchservice.amazonaws.com`, managed policy `AmazonOpenSearchServiceCognitoAccess` | Owned | `cognito` is set |
| KMS key | Referenced (`kms_key_arn`) | Created by the caller with `security/kms` |
| VPC, subnets, client security groups | Referenced (`network`) | Caller |
| Cognito user and identity pools, SAML IdP, JWT issuer | Referenced | Caller |
| ACM certificate and DNS record of a custom endpoint | Referenced (`endpoint.custom`) | Caller |
| Service-linked role `AWSServiceRoleForAmazonOpenSearchService` | Prerequisite | Caller, once per account |
| Manual snapshot bucket and role | Not managed | Caller |

Flow: clients in `network.ingress_security_group_ids` call the domain endpoint on 443. The domain access policy allows `es:ESHttp*` on `<domain-arn>/*` to `access.principal_arns` (default: the account root, which delegates to IAM). Clients attach `client_policy_json` to their roles. Fine-grained access control then maps the IAM identity to OpenSearch roles. The domain publishes logs to its log groups and emits `AWS/ES` metrics that the alarms watch.

Not created: KMS keys, key policies, aliases or grants; VPC resources; ACM certificates or DNS records; Cognito pools or IdPs; the service-linked role; packages, cross-cluster connections, OpenSearch UI applications, managed VPC endpoints; AWS Backup resources. Legacy Elasticsearch engines and the `aws_elasticsearch_*` resources are not supported.

Switches (no top-level `create`): `network` (VPC or public), `cognito`, `saml`, `endpoint.custom`, `cluster.dedicated_master.enabled`, `cluster.warm`, `cluster.coordinator`, `fine_grained_access.jwt`, `alarms.create`, and the `logging.log_types` set (empty publishes nothing). The domain itself is always created.

### Security & Compliance Guardrails

- **Encryption at rest** with the caller's customer managed key, always. The module passes the key ARN read back from KMS, so an ID or ARN input gives the same plan. Encryption cannot be turned off after creation, and changing the key replaces the domain.
- **Encryption in transit**: node-to-node encryption on, HTTPS enforced, and TLS policy `Policy-Min-TLS-1-2-PFS-2023-10` by default. `Policy-Min-TLS-1-0-2019-07` is rejected.
- **Fine-grained access control** on by default, with an IAM master user (`fine_grained_access.master_user_arn`). The internal user database is fixed to off and there is no password input. The provider has no write-only password argument, so a master password would be stored in state, which standard 06 forbids. Using internal users as the master user is **pending the owner's explicit confirmation against standard 06** and is not implemented. Turning FGAC off needs `enabled = false` explicitly; turning it off later replaces the domain.
- **Network**: VPC placement is the default. The security group has no egress rule and allows only TCP 443 from the listed security groups. A public endpoint needs both `network = null` and `access.public_endpoint_allowed = true`. Security Hub control Opensearch.2 rates a public domain Critical. On a public domain, `access.source_cidrs` adds an `aws:SourceIp` condition. A domain cannot switch between VPC and public without being replaced.
- **Access policy**: written by the module. It has one statement, `es:ESHttp*` on `<domain-arn>/*`, for `access.principal_arns` or the account root. The trailing `/*` covers subresources only. Wildcards and why they are needed:
  - `es:ESHttp*` is the AWS-documented action family for HTTP access, in the access policy and in `client_policy_json`.
  - `Principal: {"AWS": ["*"]}` is written only with `access.open_to_all_principals = true`. That setting requires FGAC (X4), and SAML requires it (X7). AWS documents access-denied errors for SAML users without it.
- **IAM**: the Cognito role trusts `opensearchservice.amazonaws.com` and carries only the AWS managed `AmazonOpenSearchServiceCognitoAccess` policy. `permissions_boundary_arn` is applied to it. No guardrails (SCP, deny policies) are added.
- **Logging**: application and audit logs by default (Security Hub Opensearch.4 and Opensearch.5). Log groups are encrypted with `kms_key_arn` and kept 365 days by default. Audit logs also need to be turned on in OpenSearch Dashboards; slow logs need thresholds set on the indexes. The module only publishes.
- **Software updates**: automatic, in the off-peak window, by default (Security Hub Opensearch.10).
- **No secrets** in variables, defaults or state. The SAML `master_user_name` is an identity, not a secret. The JWT public key is public. Do not put secrets in tags, names or `advanced_options`.
- AWS security guidance used: [Security in Amazon OpenSearch Service](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/security.html) and the [Security Hub OpenSearch controls](https://docs.aws.amazon.com/securityhub/latest/userguide/opensearch-controls.html). No separate security best practices page was found for the service.

#### KMS key requirements and caller key policy statements

The module checks the key inline (`data.tf`): enabled, customer managed, `key_spec` in **`["SYMMETRIC_DEFAULT"]`**, `key_usage` **`ENCRYPT_DECRYPT`**, and in the caller's account. OpenSearch supports only symmetric encryption keys ([encryption at rest](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/encryption-at-rest.html)). Aliases are rejected. Multi-Region (`mrk-`) keys pass the check; whether OpenSearch accepts them is to be confirmed in the sandbox. The key must be in the domain's Region.

The module creates no key policy. Add these statements when you create the key with `security/kms`. The table states what each `security/kms` field really grants, which can be more than OpenSearch needs:

| # | Principal | Actions | Conditions | `security/kms` field |
| --- | --- | --- | --- | --- |
| K1 | The IAM role that runs Terraform (calls CreateDomain and UpdateDomainConfig) | OpenSearch needs `kms:CreateGrant`. `grant_user_arns` grants `kms:CreateGrant`, `kms:ListGrants` and `kms:RevokeGrant` together; AWS does not document whether `ListGrants` and `RevokeGrant` are needed for OpenSearch (OQ11). | `Bool kms:GrantIsForAWSResource = true` on all three actions. AWS also shows an optional `kms:ViaService = es.<region>.amazonaws.com`, which `grant_user_arns` cannot add. | `grant_user_arns` (broader than the documented need: adds `ListGrants` and `RevokeGrant`, no `ViaService`) |
| K2 | The same role | `kms:DescribeKey` only (the module's key check, CreateDomain, and the log groups' key association) | None | None. Grant `kms:DescribeKey` on the key ARN in the deployer's IAM identity policy; the key policy's root statement (`kms:*` for the account root, always written by `security/kms`) lets IAM policies grant it. Do not use `key_user_arns` for this: it grants the full key-user set (`kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey`), which the deployer does not need. |
| K3 | `logs.<region>.amazonaws.com`, one statement per enabled log type | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | `kms:EncryptionContext:aws:logs:arn = arn:<partition>:logs:<region>:<account>:log-group:/aws/opensearch/domains/<domain>/<suffix>`, where suffix is `application-logs`, `audit-logs`, `search-slow-logs` or `index-slow-logs` | `service_principals.<label>` with `encryption_context` |
| K4 | OpenSearch service | None documented; the service uses the grant from K1 | n/a | None |
| K5 | The module's Cognito role | None | n/a | None |

`examples/complete` builds K1 and K3 in the key policy; K2 is the deployer's IAM policy, outside the example. The spec maps K2 to `key_user_arns`; this README narrows it to the identity policy for least privilege. Operational notes: disabling or deleting the key makes the domain inaccessible, and AWS cannot recover it. Automatic key rotation is supported. The `kms_key_error` and `kms_key_inaccessible` alarms cover key problems.

If the key policy names a role created in the same apply (for example the deployer role), the first apply can fail with an invalid-principal error because of IAM eventual consistency. Re-run the apply. The domain create also retries policy and role propagation errors.

#### Deployer permissions

The role that applies the module needs:
- The `es:` configuration actions (`es:CreateDomain`, `es:UpdateDomainConfig`, `es:DeleteDomain`, `es:DescribeDomain`, `es:DescribeDomainConfig`, `es:ListTags`, `es:AddTags`, `es:RemoveTags`, `es:GetCompatibleVersions`). The SAML options also use `es:UpdateDomainConfig`.
- `ec2:Describe*` for the subnet and security group reads, plus the security group create and rule actions.
- `iam:PassRole` for the Cognito role, and `iam:CreateServiceLinkedRole` if the service-linked role is not pre-created.
- The `logs:` and `iam:` actions listed by the log-group and role child modules.
- K1 through the key policy, and `kms:DescribeKey` on the key ARN in its own IAM policy (K2).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws (`hashicorp/aws`) | >= 6.75.0 |

| Child module | Source |
| --- | --- |
| `log_group` | `../../../observability/cloudwatch/log-group` |
| `alarms` | `../../../observability/cloudwatch/alarm` |
| `cognito_role` | `../../../security/iam/role` |

No `region` input and no provider block: the calling stack's provider sets the Region. Prerequisite: the service-linked role `AWSServiceRoleForAmazonOpenSearchService` must exist in the account before a VPC domain is created. If your stack creates it with `aws_iam_service_linked_role`, add `depends_on` from this module to it.

## Usage Examples

### Minimal Working Example

A single-AZ dev domain. The six inputs are the identity, the key, the network and the FGAC master user (FGAC is on by default and needs an IAM master user). Standard 07 asks for three to five inputs; this example deviates by one and needs the owner's sign-off (see Open decisions).

```hcl
module "search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/domain?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "search"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  network = {
    vpc_id     = "vpc-0a1b2c3d4e5f60718"
    subnet_ids = ["subnet-0a1b2c3d4e5f60711"]
  }

  fine_grained_access = {
    master_user_arn = "arn:aws:iam::111122223333:role/search-admin"
  }
}
```

### Complete Production Example

A production domain with Multi-AZ standby, dedicated masters, UltraWarm and cold storage, every log type, alarms and a custom endpoint. `examples/complete/main.tf` also creates the key with the K1 and K3 statements.

```hcl
module "search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/domain?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search"
  kms_key_arn = module.kms.arn

  ha = {
    availability_zone_count = 3
    standby                 = true
  }

  cluster = {
    instance_type  = "r7g.large.search"
    instance_count = 3
    dedicated_master = {
      enabled = true
      type    = "m7g.large.search"
      count   = 3
    }
    warm = {
      count                = 3
      type                 = "ultrawarm1.medium.search"
      cold_storage_enabled = true
    }
  }

  storage = {
    volume_type = "gp3"
    volume_size = 500
    iops        = 6000
    throughput  = 250
  }

  network = {
    vpc_id                     = "vpc-0a1b2c3d4e5f60718"
    subnet_ids                 = ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60712", "subnet-0a1b2c3d4e5f60713"]
    ingress_security_group_ids = ["sg-0123456789abcdef0"]
  }

  access = {
    principal_arns = [
      "arn:aws:iam::111122223333:role/search-writer",
      "arn:aws:iam::111122223333:role/search-reader",
    ]
  }

  fine_grained_access = {
    master_user_arn = "arn:aws:iam::111122223333:role/search-admin"
  }

  endpoint = {
    custom = {
      domain_name     = "search.example.com"
      certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    }
  }

  maintenance = {
    off_peak_start      = "02:00"
    deployment_strategy = "CapacityOptimized"
  }

  logging = {
    log_types         = ["ES_APPLICATION_LOGS", "AUDIT_LOGS", "SEARCH_SLOW_LOGS", "INDEX_SLOW_LOGS"]
    retention_in_days = 365
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:search-alerts"
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the rendered name. `^[a-z][a-z0-9]*(-[a-z0-9]+)*$`, not `sg`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; last part of the rendered name. `^[a-z0-9]+(-[a-z0-9]+)*$`. | `string` | **Required** | Yes |
| `kms_key_arn` | Customer managed symmetric key ARN or key ID in this account and Region. Aliases rejected. | `string` | **Required** | Yes |
| `tags` | Additional tags (at most 46) for every taggable resource, including child modules. Governance tags win. | `map(string)` | `{}` | No |
| `permissions_boundary_arn` | IAM policy ARN set as the Cognito role's permissions boundary. | `string` | `null` | No |
| `engine` | `version` (`OpenSearch_X.Y`) and `advanced_options` (string map, passed through). | `object({...})` | `{ version = "OpenSearch_3.9", advanced_options = {} }` | No |
| `cluster` | `instance_type`, `instance_count`, `dedicated_master { enabled, type, count }`, `warm { count, type, cold_storage_enabled }`, `coordinator { count, type }`. | `object({...})` | `{ instance_type = "r7g.large.search", instance_count = 2, dedicated_master = { enabled = false, type = "m7g.large.search", count = 3 }, warm = null, coordinator = null }` | No |
| `ha` | `availability_zone_count` (1 to 3) and `standby` (Multi-AZ with Standby). | `object({...})` | `{ availability_zone_count = 1, standby = false }` | No |
| `storage` | EBS `ebs_enabled`, `volume_type`, `volume_size` (GiB), `iops`, `throughput` (gp3 only; 125 when null). | `object({...})` | `{ ebs_enabled = true, volume_type = "gp3", volume_size = 100, iops = null, throughput = null }` | No |
| `network` | `vpc_id`, `subnet_ids` (one per zone), `ingress_security_group_ids`. `null` makes a public domain. | `object({...})` | `null` | No (needed unless public) |
| `access` | `principal_arns`, `open_to_all_principals`, `public_endpoint_allowed`, `source_cidrs`. | `object({...})` | `{ principal_arns = [], open_to_all_principals = false, public_endpoint_allowed = false, source_cidrs = [] }` | No |
| `fine_grained_access` | `enabled`, `master_user_arn` (IAM role or user), `jwt { jwks_url, public_key, roles_key, subject_key }`. | `object({...})` | `{ enabled = true, master_user_arn = null, jwt = null }` | No (`master_user_arn` needed while `enabled`) |
| `cognito` | `user_pool_id`, `identity_pool_id` for Dashboards login. Creates the Cognito role. | `object({...})` | `null` | No |
| `saml` | `idp_entity_id`, `idp_metadata_content`, `master_backend_role`, `master_user_name`, `roles_key`, `subject_key`, `session_timeout_minutes`. | `object({...})` | `null` | No |
| `endpoint` | `tls_security_policy`, `ip_address_type` (`ipv4` or `dualstack`), `custom { domain_name, certificate_arn }`. | `object({...})` | `{ tls_security_policy = "Policy-Min-TLS-1-2-PFS-2023-10", ip_address_type = "ipv4", custom = null }` | No |
| `maintenance` | `auto_software_update`, `deployment_strategy`, `off_peak_start` (`HH:MM` UTC), `auto_tune { enabled, rollback_on_disable }`. | `object({...})` | `{ auto_software_update = true, deployment_strategy = null, off_peak_start = null, auto_tune = { enabled = true, rollback_on_disable = null } }` | No |
| `logging` | `log_types` (subset of `ES_APPLICATION_LOGS`, `AUDIT_LOGS`, `SEARCH_SLOW_LOGS`, `INDEX_SLOW_LOGS`) and `retention_in_days`. | `object({...})` | `{ log_types = ["ES_APPLICATION_LOGS", "AUDIT_LOGS"], retention_in_days = 365 }` | No |
| `alarms` | `create`, `sns_topic_arn`, `disabled` (keys), `thresholds` (key to number). | `object({...})` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Domain ID (`domain_id`). | No |
| `arn` | Domain ARN. | No |
| `name` | Domain name (possibly truncated). | No |
| `kms_key_arn` | The caller's key ARN, read back from KMS. Never null. | No |
| `endpoint` | Domain endpoint (VPC endpoint for a VPC domain). | No |
| `endpoint_v2` | Dual-stack endpoint. Null unless `endpoint.ip_address_type = "dualstack"`. | No |
| `dashboard_endpoint` | `<endpoint>/_dashboards`. | No |
| `dashboard_endpoint_v2` | Dual-stack Dashboards endpoint. Null unless dual stack. | No |
| `security_group_id` | The module's security group. Null for a public domain. | No |
| `role_arn` | Cognito access role ARN. Null when `cognito = null`. | No |
| `log_group_arns` | Map of log type to log group ARN. `{}` when no log types. | No |
| `client_policy_json` | IAM identity policy (`es:ESHttp*` on `<domain-arn>/*`) for client roles. | No |
| `alarm_arns` | Map of alarm key to alarm ARN. `{}` when alarms are off. | No |

## Defaults and their sources

Defaults are the same in every environment; nothing depends on `environment`.

| Setting | Default | Source or reason |
| --- | --- | --- |
| Engine | `OpenSearch_3.9` | Highest version on the supported versions page at design time (OQ5). Confirm Multi-AZ with Standby on it in the sandbox before release. |
| Shape | Single AZ, 2 x `r7g.large.search`, no dedicated master | Owner decision (OQ4): single-AZ default. Two nodes keep the default index replica allocatable (green status). `r7g` is in the standby family list, so moving to standby only changes counts. |
| HA | `availability_zone_count = 1`, `standby = false` | Owner decision (OQ4). See High availability below. |
| Storage | gp3, 100 GiB, 125 MiB/s | Graviton3 types support only gp3. |
| TLS | `Policy-Min-TLS-1-2-PFS-2023-10` | Compliant with Security Hub Opensearch.8. |
| FGAC | On, IAM master user | Security Hub Opensearch.7 (owner decision OQ3; OQ2 internal users pending). |
| Network | VPC; public only by explicit opt-in | Standard 08 section 8.3; owner decision OQ1. |
| Access policy principal | Account root | OQ10; signed requests, no wildcard. |
| Logging | Application and audit logs, 365 days | Security Hub Opensearch.4 and Opensearch.5. |
| Software update | Automatic (`true`, provider default `false`) | Security Hub Opensearch.10 (OQ21). |
| Off-peak window | On; AWS default start unless `off_peak_start` | AWS off-peak guidance. |
| Auto-Tune | On, in the off-peak window | Required by standby. |
| IP address type | `ipv4` | Dual stack cannot be reverted (OQ22). |
| Alarms | Off | Standard 03 section 3.1. |

## High availability

The default is a **single-AZ domain without standby, which suits dev only**. Defaults are the same in every environment, so **production stacks must set `ha` explicitly**:

```hcl
ha      = { availability_zone_count = 3, standby = true }
cluster = { instance_count = 3, dedicated_master = { enabled = true } }  # data nodes a multiple of 3
network = { vpc_id = "vpc-...", subnet_ids = ["subnet-a...", "subnet-b...", "subnet-c..."] } # one per zone
```

AWS recommends Multi-AZ with Standby for production (99.99% availability): three zones, three dedicated masters, a multiple of three data nodes, and Auto-Tune on ([Multi-AZ](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/managedomains-multiaz.html)). Security Hub Opensearch.6 and Opensearch.11 expect at least three data nodes and three dedicated masters. A domain needs one subnet per zone. Changing zone count or standby is a blue/green change, not a replacement.

## Alarms

Namespace `AWS/ES`, dimensions `ClientId` (the account ID, to be confirmed in the sandbox, OQ8) and `DomainName` (the real, possibly truncated name). `treat_missing_data = notBreaching` for every alarm. Thresholds come from the AWS [recommended CloudWatch alarms](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/cloudwatch-alarms.html) unless noted. Override a threshold with `alarms.thresholds.<key>` and skip one with `alarms.disabled`. Unknown keys fail. An alarm whose feature is off is not created.

If `alarms.create = true` and `alarms.sns_topic_arn = null`, the alarms are created with no actions and nobody is notified. Set a topic for every stack that needs paging.

| Key | Metric (statistic, period, periods) | Default threshold | Created when |
| --- | --- | --- | --- |
| `cluster_status_red` | `ClusterStatus.red` (Maximum, 60 s, 1) | `>= 1` | Always |
| `cluster_status_yellow` | `ClusterStatus.yellow` (Maximum, 60 s, 5) | `>= 1` | Always |
| `free_storage_space` | `FreeStorageSpace` (Minimum, 60 s, 1) | `<= 20480` MiB (AWS suggests 25% of per-node storage) | `storage.ebs_enabled` |
| `index_writes_blocked` | `ClusterIndexWritesBlocked` (Maximum, 300 s, 1) | `>= 1` | Always |
| `nodes_minimum` | `Nodes` (Minimum, 86400 s, 1) | `<` data + dedicated master + warm nodes | Always |
| `automated_snapshot_failure` | `AutomatedSnapshotFailure` (Maximum, 60 s, 1) | `>= 1` | Always |
| `cpu_utilization` | `CPUUtilization` (Maximum, 900 s, 3) | `>= 80` | Always |
| `jvm_memory_pressure` | `JVMMemoryPressure` (Maximum, 60 s, 3) | `>= 95` | Always |
| `old_gen_jvm_memory_pressure` | `OldGenJVMMemoryPressure` (Maximum, 60 s, 3) | `>= 80` | Always |
| `master_cpu_utilization` | `MasterCPUUtilization` (Maximum, 900 s, 3) | `>= 50` | Dedicated master on |
| `master_jvm_memory_pressure` | `MasterJVMMemoryPressure` (Maximum, 60 s, 3) | `>= 95` | Dedicated master on |
| `master_old_gen_jvm_memory_pressure` | `MasterOldGenJVMMemoryPressure` (Maximum, 60 s, 3) | `>= 80` | Dedicated master on |
| `kms_key_error` | `KMSKeyError` (Maximum, 60 s, 1) | `>= 1` | Always (the metric exists only after a key problem) |
| `kms_key_inaccessible` | `KMSKeyInaccessible` (Maximum, 60 s, 1) | `>= 1` | Always (same) |
| `http_5xx_rate` | `100 * 5xx / OpenSearchRequests` (Sum, 300 s, 1; period is a module choice) | `>= 10` (%) | Always |
| `master_reachable_from_node` | `MasterReachableFromNode` (Maximum, 300 s, 1) | `< 1` | Always |
| `threadpool_write_queue` | `ThreadpoolWriteQueue` (Average, 60 s, 1) | `>= 100` | Always |
| `threadpool_search_queue` | `ThreadpoolSearchQueue` (Average, 60 s, 1) | `>= 500` | Always |
| `threadpool_search_rejected` | `DIFF(ThreadpoolSearchRejected)` (Sum, 60 s, 1) | `>= 1` | Always |
| `threadpool_write_rejected` | `DIFF(ThreadpoolWriteRejected)` (Sum, 60 s, 1) | `>= 1` | Always |
| `warm_cpu_utilization` | `WarmCPUUtilization` (Maximum, 900 s, 3) | `>= 80` | Warm on |
| `warm_jvm_memory_pressure` | `WarmJVMMemoryPressure` (Maximum, 60 s, 3) | `>= 95` | Warm on |
| `warm_old_gen_jvm_memory_pressure` | `WarmOldGenJVMMemoryPressure` (Maximum, 60 s, 3) | `>= 80` | Warm on |
| `hot_to_warm_migration_failure_count` | `HotToWarmMigrationFailureCount` (Maximum, 60 s, 1) | `>= 1` | Warm on |
| `warm_to_cold_migration_failure_count` | `WarmToColdMigrationFailureCount` (Maximum, 60 s, 1) | `>= 1` | Cold storage on |

Not alarmed on purpose (OQ17): `Shards.active` (heap per instance type is not documented), the AWS `ThreadpoolSearchQueue` maximum `>= 5000` alarm (the metrics page caps the queue at 1,000), plugin metrics and `WarmFreeStorageSpace`.

## Plan-time validation

Each rule fails at plan with a message naming the values given and the values allowed. Each has a negative unit test.

| # | Rule | Checked on |
| --- | --- | --- |
| X1 | No `t2`, `m3` or `r3` data, master or coordinator nodes (no encryption at rest) | `cluster` |
| X2 | `t3`: no Auto-Tune, no UltraWarm or cold storage, at most 10 data nodes; no standby (via X12) | `cluster`, `ha` |
| X3 | FGAC on needs `master_user_arn` (no internal user database) | `fine_grained_access` |
| X4 | FGAC off excludes `master_user_arn`, `jwt`, `saml`, `AUDIT_LOGS` and `open_to_all_principals` | `fine_grained_access` |
| X5 | JWT needs `jwks_url` or `public_key` and OpenSearch 2.11 or later; `jwks_url` needs 3.3 or later | `fine_grained_access` |
| X6 | Not both `saml` and `cognito` | `saml` |
| X7 | `saml` needs `access.open_to_all_principals = true` | `saml` |
| X8 | `network = null` exactly when `public_endpoint_allowed = true` | `access` |
| X9 | `source_cidrs` only on a public domain | `access` |
| X10 | `open_to_all_principals` excludes `principal_arns` | `access` |
| X11 | One subnet per zone; subnets in `vpc_id` (data source postcondition) and in different zones (domain precondition) | `network`, `data.aws_subnet.this`, domain |
| X12 | Standby needs 3 zones, 3 dedicated masters, standby-capable families (`m5`, `c5`, `r5`, `r6g`, `c6g`, `m6g`, `r6gd`, `r7g`, `c7g`, `m7g`, `r7gd`, `i3`, `or1`, `or2`, `om2`, `oi2`), gp3 or io1 (or instance storage), Auto-Tune, warm count a multiple of 3, OpenSearch 1.3 or later | `ha` |
| X13 | Standby needs a multiple of 3 data nodes | `ha` |
| X14 | Dedicated master count at least 3 and not 4 | `cluster` |
| X15 | More than 10 data nodes, UltraWarm or coordinators need a dedicated master | `cluster` |
| X16 | At least one data node per zone | `ha` |
| X17 | EBS: whole size of at least 1; throughput only with gp3 and at least 125; iops only with gp3 or io1; io1 needs iops; no EBS on instance-store families (`i4i`, `i7i`, `i8g`, `i8ge`, `im4gn`, `i4g`, `r6gd`, `r8gd`); gp3 only on `c7g`, `m7g`, `r7g`, `r7gd`, `c7i`, `m7i`, `r7i`, `c8g`, `m8g`, `r8g` | `storage` |
| X18 | Custom endpoint certificate in the caller's account | domain precondition |
| X19 | No TLS 1.0 policy | `endpoint` |
| X20 | `rollback_on_disable` only with Auto-Tune off, and only `NO_ROLLBACK` | `maintenance` |
| X21 | Log types from the four AWS values | `logging` |
| X22 | Identity pool ID is `<region>:<uuid>`, with any lowercase Region prefix (for example `us-gov-west-1`, `eusc-de-east-1`) | `cognito` |
| X23 | Access policy at most 100 KiB | domain precondition |

Format checks cover IDs (`vpc-`, `subnet-`, `sg-`), ARNs (KMS, IAM, ACM, SNS), CIDRs, the custom domain, `HH:MM`, enums and counts. The KMS key check is in `data.tf` (see above). "Cold storage without warm" and "ingress security groups without a network" cannot be expressed, because those fields live inside `cluster.warm` and `network`.

## Backup and recovery

AWS Backup does not support OpenSearch Service ([feature availability](https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html)), so the module is exempt (standard 03 section 3.2) and creates no plan or vault. The recovery control is native snapshots:

- OpenSearch takes hourly automated snapshots and keeps up to 336 of them for 14 days, at no charge. Retention is not configurable, and the provider cannot pause snapshots.
- Automated snapshots fail while the cluster is red; after two weeks of red status data can be lost. The `cluster_status_red` and `automated_snapshot_failure` alarms cover this.
- Manual snapshots go to a caller-owned S3 bucket through a caller-owned role that trusts `es.amazonaws.com` (AWS does not support `aws:SourceArn` or `aws:SourceAccount` on that trust policy).
- Restore: register the snapshot repository (`PUT _snapshot/<repo>` signed by a role with `iam:PassRole` on the snapshot role), list snapshots (`GET _snapshot/<repo>/_all`, or `cs-automated-enc` for automated ones), close or delete conflicting indexes, then `POST _snapshot/<repo>/<snapshot>/_restore`. See [snapshots](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/managedomains-snapshots.html). Schedule a restore test.

## Ownership, lifecycle and caveats

- **Replacement (data loss) on change of:** `kms_key_arn`, the domain name (`application`, `environment`, `name`), adding or removing `network` (VPC versus public), turning FGAC off, an incompatible `engine.version`, and dual stack back to `ipv4`. To change the key, take a snapshot, create a new domain and restore.
- **Engine upgrades**: the provider calls `GetCompatibleVersions` during plan, so plan needs AWS access. A compatible upgrade is a blue/green change that cannot be paused or rolled back. Read the upgrade notes in `CHANGELOG.md` before changing `engine.version`.
- **No deletion protection** exists in the API. `terraform destroy` deletes the domain and its automated snapshots. Take a manual snapshot first, and add `lifecycle { prevent_destroy = true }` in your stack if you need a guard.
- **Long operations**: create can take up to 120 minutes, update 180 and delete 120. A change in progress blocks the next one ("A change/update is in progress"), so do not stack applies.
- **Ordering**: the domain depends on the log group modules, so the log resource policies exist before log publishing is enabled.
- `advanced_options` keys and values are not validated. Setting `rest.action.multi.allow_explicit_index` to `false` breaks Dashboards.
- Cost: the single-AZ default runs two `r7g.large.search` nodes. The production standby shape runs at least three data and three master nodes. Old engine versions incur extended-support charges.

## Quotas and limits

The domain name is 3 to 28 characters (truncated with a hash above 28). An access policy is at most 100 KiB. CloudWatch Logs allows 10 account-scoped resource policies per Region; the module writes log-group-scoped ones instead. Domains per account and instances per domain are in [OpenSearch Service quotas](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/limits.html) and Service Quotas; they are not checked at plan.

## Known test gaps

- **Child module wiring**: `tests/unit.tftest.hcl` cannot read resources inside a child module, only its outputs. `security/iam/role` has no permissions boundary output, so the `cognito_creates_role` run sets `permissions_boundary_arn` but cannot assert that it reaches the Cognito role. The wiring is a direct pass-through in `iam.tf`. No test covers it, including the sandbox test; check `permissions_boundary` on `module.cognito_role[0]` in a plan review. The child modules are not changed to close this gap.

## Open decisions

- **Minimal example size (standard 07)**: `examples/minimal` has six inputs; standard 07 asks for three to five. FGAC on by default needs `fine_grained_access.master_user_arn`, and the VPC default needs `network`, so neither can be dropped without changing a default. Kept as is, **pending the owner's sign-off on the standard 07 deviation**.
- **Internal user database (OQ2 and OQ3)**: the owner asked to allow internal users. That needs a master password in state, which standard 06 forbids, and the provider has no write-only password argument. Only the IAM master user is implemented. Internal users are **pending the owner's explicit confirmation against standard 06**.
- Recommended defaults adopted for the other open questions:
  - OQ5: OpenSearch only.
  - OQ6: no service-linked role.
  - OQ7: log-group-scoped resource policy.
  - OQ8: `ClientId` is the account ID.
  - OQ9: Cognito role trusts `opensearchservice.amazonaws.com` with no source conditions.
  - OQ10: inline access policy, account root by default.
  - OQ11: K1 to K5 as above. K2 moves from `key_user_arns` (spec) to the deployer's IAM policy, because `key_user_arns` grants more than `kms:DescribeKey`.
  - OQ12: no deletion protection.
  - OQ13: AWS Backup exemption.
  - OQ14 and OQ15: API gaps and sibling resources are out of scope (`aiml_options`, `identity_center_options`, packages, connections, VPC endpoints, `domain_endpoint_v2_hosted_zone_id`).
  - OQ16: the 28-character truncation rule, pending a standard 12 row.
  - OQ17: alarms as above.
  - OQ18: only documented instance families are checked.
  - OQ19: one data node is allowed, and standby needs multiples of three.
  - OQ20: no security group egress.
  - OQ21: automatic software updates.
  - OQ22: `ipv4`.
  - OQ25: `advanced_options` are passed through.
- The sandbox test (`tests/sandbox/integration.tftest.hcl`) checks OQ6, OQ7, OQ8, OQ9 and OQ20. It has not been run yet.

## AWS references

Developer guide pages under `https://docs.aws.amazon.com/opensearch-service/latest/developerguide/`:
- Security, encryption and access: `encryption-at-rest.html`, `ntn.html`, `fgac.html`, `ac.html`, `vpc.html`, `cognito-auth.html`, `saml.html`, `customendpoint.html`, `slr-aos.html`, `cross-service-confused-deputy-prevention.html`.
- Domain shape and lifecycle: `createupdatedomains.html`, `managedomains-multiaz.html`, `supported-instance-types.html`, `ultrawarm.html`, `version-migration.html`.
- Operations: `off-peak.html`, `auto-tune.html`, `service-software.html`, `createdomain-configure-slow-logs.html`, `audit-logs.html`, `managedomains-cloudwatchmetrics.html`, `cloudwatch-alarms.html`, `managedomains-snapshots.html`, `limits.html`.

API reference pages: `ClusterConfig`, `DomainEndpointOptions`, `EBSOptions`, `EncryptionAtRestOptions`, `OffPeakWindow`, `CreateDomain`.

Security Hub OpenSearch controls: `https://docs.aws.amazon.com/securityhub/latest/userguide/opensearch-controls.html`.
