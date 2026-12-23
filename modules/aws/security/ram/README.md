# AWS RAM Module

Shares resources with other accounts through AWS Resource Access Manager (RAM), so that you build something once and
every account uses it: a transit gateway, subnets, DNS rules, IP address pools and about 80 other types. Each share says
**what** (`resource_arns`), **with whom** (`share_with`), and if you want, **what they may do** (`permissions`).

With only the required inputs it shares nothing.

### Architecture & Managed Resources

```mermaid
flowchart LR
  sharesin[shares] --> share["aws_ram_resource_share.this[label]"]
  sharesin --> assoc["aws_ram_resource_share_associations_exclusive.this[label]"]
  assoc -->|resource_share_arn| share
  permsin[permissions] --> perm["aws_ram_permission.this[label/Region]"]
  share -->|permission_arns| perm
  orgin[enable_organization_sharing] --> org[aws_ram_sharing_with_organization.this]
  acceptin[accept_shares] --> accept["aws_ram_resource_share_accepter.this[label]"]
  share --> arns[share_arns]
  alertsin[alerts] --> alert["aws_cloudwatch_event_rule.alert[label]"]
  share -->|events| alert
  alert -->|"aws_cloudwatch_event_target.alert[label]"| topic[Your SNS topic]
  arns -->|other account| acceptin
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_ram_resource_share.this["<label>"]` | One per entry | `shares` |
| `aws_ram_resource_share_associations_exclusive.this["<label>"]` | One per entry | `shares[*].resource_arns`, `.share_with` |
| `aws_ram_permission.this["<label>/<Region>"]` | One for each Region that uses it; `default` is the Region of the provider | `permissions` |
| `aws_ram_sharing_with_organization.this[0]` | When asked | `enable_organization_sharing` |
| `aws_ram_resource_share_accepter.this["<label>"]` | One per entry | `accept_shares` |
| `aws_cloudwatch_event_rule.alert["<label>"]` and `aws_cloudwatch_event_target.alert["<label>"]` | One per entry | `alerts` |

A share is named `<application>-<environment>-<name>-<label>`. A permission name is cut to 30 characters and ends in a
5-character hash.

**The code is the full truth.** A share holds exactly what the code says. Somebody who adds an account by hand sees it
removed at the next apply. Other shares in the account are not touched.

#### Choosing inputs

| You need | Use |
| --- | --- |
| To share without invitations, or with an OU or the whole organization | First, in the management account: `enable_organization_sharing = true` |
| To share with some accounts | `share_with = ["444455556666"]` |
| To share with every account, also new ones | `share_with = [module.organization.arn]` |
| To share with one OU | `share_with = [module.organization.organizational_unit_arns["workloads"]]` |
| To share with one role | `share_with = ["arn:aws:iam::444455556666:role/app"]`, for the types that allow it |
| To give less than AWS gives by default | `permissions`, see [below](#permissions) |
| To share in another Region | `region` |
| To share with a partner | `allow_outside_organization = true`. The partner accepts with `accept_shares` |

Every field of a share:

| Field of `shares` | Meaning |
| --- | --- |
| `resource_arns` | What to share. All in one Region |
| `share_with` | Account IDs; ARNs of the organization, OUs, roles or users; or AWS services, in a share of their own |
| `permissions` | What the others may do. See [Permissions](#permissions) |
| `allow_outside_organization` | Allows accounts of other organizations |
| `keep_access_after_leaving` | An account that leaves the organization keeps its access |
| `service_source_accounts` | For AWS services: the accounts that they may act for |
| `region` | Only for another Region than that of the provider |

#### Permissions

Without `permissions`, AWS gives the default permission of each type, which is enough for normal use. To give less, use
one of these in `shares[*].permissions`:

| Value | Example |
| --- | --- |
| The name of an AWS permission | `AWSRAMDefaultPermissionTransitGateway`. List them with `aws ram list-permissions` |
| The ARN of a permission | `arn:aws:ram::aws:permission/...` |
| A label of your own `permissions` | `use-pool` |

- **One for each type.** A share with subnets and a transit gateway needs two permissions, or none.
- **RAM is only the upper limit.** The other account must still allow its own users in IAM.
- A KMS key that encrypts a shared resource is not shared with it. Allow the other account in the key policy, with
  `key_policy_statements` of `security/kms`.

#### What you can share

The [complete example](#complete-production-example) has a ready share for every type below, with the ARN format.
Copy the ones that you need. AWS keeps the [full list](https://docs.aws.amazon.com/ram/latest/userguide/shareable.html).
**†** means only inside the organization:

| Area | Types | Label in the example |
| --- | --- | --- |
| Network | Transit gateways and their multicast domains, prefix lists, IPAM resource discoveries, traffic mirror targets, Verified Access groups | `network` |
| | Subnets †, security groups † | `subnets` |
| | IPAM pools | `addresses` |
| DNS | Resolver rules, DNS Firewall rule groups, query logging configurations, Route 53 Profiles, Global Resolver DNS views | `dns` |
| Firewall | Network Firewall firewalls, policies and rule groups | `firewall` |
| Applications | VPC Lattice services, service networks and resource configurations, Cloud Map namespaces, Cloud WAN core networks | `app-network` |
| | Load balancer trust stores, private API Gateway domains, AppSync APIs, CloudFront VPC origins | `web` |
| Security | CloudHSM backups, S3 Access Grants, approval teams, your own RAM permissions | `security` |
| | KMS keys | `encryption` |
| | Private certificate authorities | `certificates`, `certificates-active-directory` |
| Compute and images | Capacity reservations, dedicated hosts, placement groups, EBS volumes | `compute` |
| | Image Builder images, components and recipes | `images` |
| Data | Aurora clusters, FSx for OpenZFS volumes, logically air-gapped backup vaults | `databases` |
| | Oracle Database@AWS † | `oracle` |
| | Glue catalogs, databases and tables, DataZone domains | `data-catalog` |
| AI | SageMaker AI pipelines, hubs, feature groups, model cards, model package groups, resource catalogs, lineage groups, partner apps, training plans †; Bedrock custom models † | `ai` |
| Events and settings | Custom event buses | `events` |
| | Parameter Store advanced parameters | `settings` |
| Operations | SSM documents, Resource Explorer views †, resource groups, license configurations | `operations` |
| | Incident Manager contacts and response plans. Closed to new customers since 2025-11-07 | `incidents` |
| CI/CD | CodeBuild projects and report groups, CodeConnections | `ci-cd` |
| Recovery | ARC clusters and Region switch plans | `recovery` |
| Cost | Billing views, cost dashboards | `cost` |
| Text messages | Phone numbers, pools, sender IDs, opt-out lists | `text-messages` |

Not in the example: App Mesh, which AWS ended on 2026-09-30.

**The account that owns a resource shares it.** The example has everything in one account to keep it short. With several
owners, call the module once for each. Billing views belong to the management account.

These cannot be shared with RAM, and the module says so at plan: S3 buckets, SQS, SNS, Lambda, ECR, Secrets Manager,
DynamoDB, CloudWatch Logs and IAM. They have their own policy for other accounts.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account that **owns** something to share: `providers = { aws = aws.<alias> }`. The accounts that only use it need no call inside the organization |
| Use it from another account | That is what the module does: `share_with` |
| Create it in another Region | `shares[*].region`. One call covers all Regions |
| Copy it to other Regions | Not supported by AWS: a share holds resources of one Region. Use one entry for each Region |

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_ram_resource_share` | `name`, `tags` | Built from the name, the label and `tags` |
| | `allow_external_principals` | `shares[*].allow_outside_organization` |
| | `permission_arns` | `shares[*].permissions` |
| | `retain_sharing_on_account_leave_organization` | `shares[*].keep_access_after_leaving` |
| | `region` | `shares[*].region` |
| `aws_ram_resource_share_associations_exclusive` | `resource_arns`, `principals` | `shares[*].resource_arns`, `.share_with` |
| | `sources` | `shares[*].service_source_accounts` |
| `aws_ram_permission` | `resource_type` | `permissions[*].resource_type` |
| | `policy_template` | `permissions[*].actions`, `.conditions` |
| `aws_ram_sharing_with_organization` | None | `enable_organization_sharing` creates it |
| `aws_ram_resource_share_accepter` | `share_arn` | `accept_shares`. The Region comes from the ARN |
| `aws_cloudwatch_event_rule` | `name`, `description`, `tags` | Built from the name, the label and `tags` |
| | `event_pattern` | `alerts[*].only_failures` |
| | `state` | `alerts[*].enabled` |
| | `event_bus_name` | Not an input: AWS sends these events only to `default` |
| | `name_prefix`, `schedule_expression`, `role_arn`, `force_destroy` | Not an input: not needed for a message |
| `aws_cloudwatch_event_target` | `arn` | `alerts[*].sns_topic_arn` |
| | All others | Not an input: not used by an SNS topic |
| Both | `region` | `alerts[*].region` |

`aws_ram_principal_association` and `aws_ram_resource_association` are not used: they add one entry at a time and leave
entries that were added by hand. The provider does not allow them together with the resource above.

#### What this module cannot set

The Terraform provider has no resource or argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it |
| --- | --- |
| Parameters of a permission, with a different value for each share | Console or `aws ram associate-resource-share-permission` |
| Leaving a share that an organization gave you | Only the owner can end it |

#### What Terraform does not show

- Whether a partner accepted the invitation. Look at "Shared principals" in the console.
- What the other accounts build on the shared resource. AWS refuses to stop sharing a subnet that is in use.

### Security & Compliance Guardrails

- **Inside the organization by default.** Another company gets nothing unless `allow_outside_organization = true`.
- **Wrong shares fail at plan:** a type that RAM cannot share, a subnet for an outside account, a role for a type that
  takes only whole accounts, a resource of another Region, a global resource outside `us-east-1`.
- **A tighter permission reaches the shares.** AWS leaves old shares on the old version of a permission. This module gives
  a changed permission a new name, so that every share takes it. See [Lifecycle](#lifecycle-and-recreation).
- Permissions take exact actions only, no wildcards.
- `share_with` the organization also includes accounts that join later. Use an OU for less.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption | Not applicable: RAM stores no data, so there is no KMS input. Shared resources keep their own key, see [Permissions](#permissions). |
| Deletion protection | RAM has no such switch. See [Lifecycle](#lifecycle-and-recreation). |
| Backup | Not applicable: the code is the only copy that is needed. |
| High availability | RAM is Regional and managed by AWS. |
| Logging | The module creates no log group. CloudTrail records the calls. |
| Alarms | RAM publishes no CloudWatch metric. Use `alerts`, off by default. See [below](#know-when-a-share-changes). |
| Encryption in transit | All calls to AWS use HTTPS. |
| IAM | `permissions` limit what the others may do. |
| Public access | Only inside the organization, unless `allow_outside_organization = true`. |
| Secrets | None. |
| Cost | Free. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of
the resources or arguments was deprecated in the provider, and RAM was on none of the AWS maintenance, sunset or
shutdown lists.

RAM itself is free.

## Usage Examples

### Minimal Working Example

```hcl
module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "shares"

  shares = {
    network = {
      resource_arns = ["arn:aws:ec2:us-east-1:111122223333:transit-gateway/tgw-0123456789abcdef0"]
      share_with    = ["444455556666", "777788889999"]
    }
  }
}
```

### Complete Production Example

Every type that RAM can share, from start to end. All IDs are placeholders.

1. The management account allows sharing in the organization, once.
2. The platform account shares with the organization, an OU, one account, one role, an AWS service and a partner. It also
   accepts a share from a vendor, and gets a message when a share fails.
3. The partner accepts its share.
4. The workload account uses the shared transit gateway and DNS rule.

Copy only the shares that you need; [What you can share](#what-you-can-share) says which one has which type.

```hcl
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "management"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::123456789012:role/terraform"
  }
}

provider "aws" {
  alias  = "workload"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

provider "aws" {
  alias  = "partner"
  region = "us-west-2"

  assume_role {
    role_arn = "arn:aws:iam::999988887777:role/terraform"
  }
}

locals {
  organization     = "arn:aws:organizations::123456789012:organization/o-exampleorgid"
  workloads_ou     = "arn:aws:organizations::123456789012:ou/o-exampleorgid/ou-examplerootid111-exampleouid111"
  workload_account = "444455556666"
}

module "ram_organization" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = { aws = aws.management }

  application = "platform"
  environment = "prod"
  name        = "shares"

  enable_organization_sharing = true
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "alerts"

  service_principals = {
    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:platform-prod-share-alerts" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "share-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "shares"
  tags        = { Team = "platform" }

  permissions = {
    use-pool = {
      resource_type = "ec2:IpamPool"
      actions       = ["ec2:GetIpamPoolAllocations", "ec2:GetIpamPoolCidrs", "ec2:AllocateIpamPoolCidr"]
      conditions = [
        { test = "StringEquals", variable = "aws:PrincipalTag/Team", values = ["network"] },
      ]
    }
  }

  shares = {
    network = {
      resource_arns = [
        "arn:aws:ec2:us-east-1:111122223333:transit-gateway/tgw-0123456789abcdef0",
        "arn:aws:ec2:us-east-1:111122223333:transit-gateway-multicast-domain/tgw-mcast-domain-0123456789abcdef0",
        "arn:aws:ec2:us-east-1:111122223333:prefix-list/pl-0123456789abcdef0",
        "arn:aws:ec2::111122223333:ipam-resource-discovery/ipam-res-disco-0123456789abcdef0",
        "arn:aws:ec2:us-east-1:111122223333:traffic-mirror-target/tmt-0123456789abcdef0",
        "arn:aws:ec2:us-east-1:111122223333:verified-access-group/vagr-0123456789abcdef0",
      ]
      share_with = [local.organization]
    }

    subnets = {
      resource_arns = [
        "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0",
        "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef1",
        "arn:aws:ec2:us-east-1:111122223333:security-group/sg-0123456789abcdef0",
      ]
      share_with = [local.workloads_ou]
    }

    addresses = {
      resource_arns = [
        "arn:aws:ec2::111122223333:ipam-pool/ipam-pool-0123456789abcdef0",
      ]
      share_with  = [local.workload_account]
      permissions = ["use-pool"]
    }

    dns = {
      resource_arns = [
        "arn:aws:route53resolver:us-east-1:111122223333:resolver-rule/rslvr-rr-0123456789abcdef0",
        "arn:aws:route53resolver:us-east-1:111122223333:firewall-rule-group/rslvr-frg-0123456789abcdef0",
        "arn:aws:route53resolver:us-east-1:111122223333:resolver-query-log-config/rqlc-0123456789abcdef0",
        "arn:aws:route53profiles:us-east-1:111122223333:profile/rp-0123456789abcdef0",
        "arn:aws:route53globalresolver::111122223333:dns-view/dnsv-abcdef1234567890",
      ]
      share_with = [local.organization]
    }

    firewall = {
      resource_arns = [
        "arn:aws:network-firewall:us-east-1:111122223333:firewall/central",
        "arn:aws:network-firewall:us-east-1:111122223333:firewall-policy/central",
        "arn:aws:network-firewall:us-east-1:111122223333:stateful-rulegroup/allowed-domains",
        "arn:aws:network-firewall:us-east-1:111122223333:stateless-rulegroup/drop-invalid",
      ]
      share_with = [local.organization]
    }

    app-network = {
      resource_arns = [
        "arn:aws:vpc-lattice:us-east-1:111122223333:service/svc-0123456789abcdef0",
        "arn:aws:vpc-lattice:us-east-1:111122223333:servicenetwork/sn-0123456789abcdef0",
        "arn:aws:vpc-lattice:us-east-1:111122223333:resourceconfiguration/rcfg-0123456789abcdef0",
        "arn:aws:servicediscovery:us-east-1:111122223333:namespace/ns-0123456789abcdef",
        "arn:aws:networkmanager::111122223333:core-network/core-network-0123456789abcdef0",
      ]
      share_with = [local.workloads_ou]
    }

    web = {
      resource_arns = [
        "arn:aws:elasticloadbalancing:us-east-1:111122223333:truststore/clients/0123456789abcdef",
        "arn:aws:apigateway:us-east-1:111122223333:/domainnames/api.example.com+abcd1234",
        "arn:aws:appsync:us-east-1:111122223333:apis/abcdefghijklmnopqrstuvwxyz",
        "arn:aws:cloudfront::111122223333:vpcorigin/vo_0123456789abcdefABCDEF",
      ]
      share_with = [local.workloads_ou]
    }

    security = {
      resource_arns = [
        "arn:aws:cloudhsm:us-east-1:111122223333:backup/backup-0123456789a",
        "arn:aws:s3:us-east-1:111122223333:access-grants/default",
        "arn:aws:mpa:us-east-1:111122223333:approval-team/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
        "arn:aws:ram:us-east-1:111122223333:permission/platform-read-only",
      ]
      share_with = [local.workloads_ou]
    }

    encryption = {
      resource_arns = [
        "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
      ]
      share_with = ["arn:aws:iam::444455556666:role/orders-api"]
    }

    certificates = {
      resource_arns = [
        "arn:aws:acm-pca:us-east-1:111122223333:certificate-authority/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
      ]
      share_with = [local.organization]
    }

    certificates-active-directory = {
      resource_arns = [
        "arn:aws:acm-pca:us-east-1:111122223333:certificate-authority/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
      ]
      share_with              = ["pca-connector-ad.amazonaws.com"]
      permissions             = ["AWSRAMBlankEndEntityCertificateAPIPassthroughIssuanceCertificateAuthority"]
      service_source_accounts = ["111122223333"]
    }

    compute = {
      resource_arns = [
        "arn:aws:ec2:us-east-1:111122223333:capacity-reservation/cr-0123456789abcdef0",
        "arn:aws:ec2:us-east-1:111122223333:dedicated-host/h-0123456789abcdef0",
        "arn:aws:ec2:us-east-1:111122223333:placement-group/low-latency",
        "arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0",
      ]
      share_with = [local.workload_account]
    }

    images = {
      resource_arns = [
        "arn:aws:imagebuilder:us-east-1:111122223333:image/base/1.0.0/1",
        "arn:aws:imagebuilder:us-east-1:111122223333:component/hardening/1.0.0/1",
        "arn:aws:imagebuilder:us-east-1:111122223333:image-recipe/base/1.0.0",
        "arn:aws:imagebuilder:us-east-1:111122223333:container-recipe/base/1.0.0",
      ]
      share_with = [local.organization]
    }

    databases = {
      resource_arns = [
        "arn:aws:rds:us-east-1:111122223333:cluster:orders",
        "arn:aws:fsx:us-east-1:111122223333:volume/fs-0123456789abcdef0/fsvol-0123456789abcdef0",
        "arn:aws:backup:us-east-1:111122223333:backup-vault:air-gapped",
      ]
      share_with = [local.workload_account]
    }

    oracle = {
      resource_arns = [
        "arn:aws:odb:us-east-1:111122223333:cloud-exadata-infrastructure/exa_0123456789",
        "arn:aws:odb:us-east-1:111122223333:odb-network/odbnet_0123456789",
        "arn:aws:odb:us-east-1:111122223333:exascale-db-storage-vault/vault_0123456789",
      ]
      share_with = [local.workload_account]
    }

    data-catalog = {
      resource_arns = [
        "arn:aws:glue:us-east-1:111122223333:catalog",
        "arn:aws:glue:us-east-1:111122223333:database/sales",
        "arn:aws:glue:us-east-1:111122223333:table/sales/orders",
        "arn:aws:datazone:us-east-1:111122223333:domain/dzd_0123456789abcd",
      ]
      share_with = [local.workload_account]
    }

    ai = {
      resource_arns = [
        "arn:aws:bedrock:us-east-1:111122223333:custom-model/amazon.nova-lite-v1:0/abcdefghijkl",
        "arn:aws:sagemaker:us-east-1:111122223333:pipeline/training",
        "arn:aws:sagemaker:us-east-1:111122223333:hub/models",
        "arn:aws:sagemaker:us-east-1:111122223333:feature-group/customers",
        "arn:aws:sagemaker:us-east-1:111122223333:model-card/churn",
        "arn:aws:sagemaker:us-east-1:111122223333:model-package-group/churn",
        "arn:aws:sagemaker:us-east-1:111122223333:sagemaker-catalog/DefaultFeatureGroupCatalog",
        "arn:aws:sagemaker:us-east-1:111122223333:lineage-group/sagemaker-default-lineage-group",
        "arn:aws:sagemaker:us-east-1:111122223333:partner-app/app-0123456789AB",
        "arn:aws:sagemaker:us-east-1:111122223333:training-plan/gpu",
      ]
      share_with = [local.workloads_ou]
    }

    events = {
      resource_arns = [
        "arn:aws:events:us-east-1:111122223333:event-busv2/orders/EXAMPLE1234567890abcdef",
      ]
      share_with  = [local.workload_account]
      permissions = ["AWSRAMEventBridgeEventBusV2SubscribeOnly"]
    }

    settings = {
      resource_arns = [
        "arn:aws:ssm:us-east-1:111122223333:parameter/platform/base-image",
      ]
      share_with  = [local.workloads_ou]
      permissions = ["AWSRAMDefaultPermissionSSMParameterReadOnly"]
    }

    operations = {
      resource_arns = [
        "arn:aws:ssm:us-east-1:111122223333:document/patch-hosts",
        "arn:aws:resource-explorer-2:us-east-1:111122223333:view/all/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
        "arn:aws:resource-groups:us-east-1:111122223333:group/orders",
        "arn:aws:license-manager:us-east-1:111122223333:license-configuration:lic-0123456789abcdef0123456789abcdef",
      ]
      share_with = [local.workloads_ou]
    }

    incidents = {
      resource_arns = [
        "arn:aws:ssm-contacts:us-east-1:111122223333:contact/on-call",
        "arn:aws:ssm-incidents::111122223333:response-plan/outage",
      ]
      share_with = [local.workloads_ou]
    }

    ci-cd = {
      resource_arns = [
        "arn:aws:codebuild:us-east-1:111122223333:project/build",
        "arn:aws:codebuild:us-east-1:111122223333:report-group/tests",
        "arn:aws:codeconnections:us-east-1:111122223333:connection/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
      ]
      share_with = [local.workload_account]
    }

    recovery = {
      resource_arns = [
        "arn:aws:route53-recovery-control::111122223333:cluster/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
        "arn:aws:arc-region-switch::111122223333:plan/failover:abc123",
      ]
      share_with = [local.workloads_ou]
    }

    cost = {
      resource_arns = [
        "arn:aws:billing::111122223333:billingview/custom-1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
        "arn:aws:bcm-dashboards::111122223333:dashboard/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
      ]
      share_with = [local.workload_account]
    }

    text-messages = {
      resource_arns = [
        "arn:aws:sms-voice:us-east-1:111122223333:phone-number/phone-0123456789abcdef0123456789abcdef",
        "arn:aws:sms-voice:us-east-1:111122223333:pool/pool-0123456789abcdef0123456789abcdef",
        "arn:aws:sms-voice:us-east-1:111122223333:sender-id/EXAMPLE/IN",
        "arn:aws:sms-voice:us-east-1:111122223333:opt-out-list/Default",
      ]
      share_with = [local.workload_account]
    }

    partner = {
      resource_arns              = ["arn:aws:ec2:us-west-2:111122223333:transit-gateway/tgw-0123456789abcdef1"]
      share_with                 = ["999988887777"]
      allow_outside_organization = true
      region                     = "us-west-2"
    }
  }

  accept_shares = {
    vendor = "arn:aws:ram:us-east-1:888877776666:resource-share/12345678-abcd-1234-efgh-111111111111"
  }

  alerts = {
    failed = {
      sns_topic_arn = module.alerts.arn
    }

    all-changes-in-europe = {
      sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:platform-prod-share-alerts"
      only_failures = false
      region        = "eu-west-1"
      enabled       = false
    }
  }

  depends_on = [module.ram_organization]
}

module "ram_partner" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = { aws = aws.partner }

  application = "partner"
  environment = "prod"
  name        = "shares"

  accept_shares = {
    platform = module.ram.share_arns["partner"]
  }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "workload" {
  provider = aws.workload

  transit_gateway_id = "tgw-0123456789abcdef0"
  vpc_id             = "vpc-0123456789abcdef0"
  subnet_ids         = ["subnet-0fedcba9876543210", "subnet-0fedcba9876543211"]

  depends_on = [module.ram]
}

resource "aws_route53_resolver_rule_association" "workload" {
  provider = aws.workload

  resolver_rule_id = "rslvr-rr-0123456789abcdef0"
  vpc_id           = "vpc-0123456789abcdef0"

  depends_on = [module.ram]
}
```

#### Know when a share changes

**A share can fail without an error in Terraform.** Each entry of `alerts` is an EventBridge rule that tells an SNS
topic. It is
off until you add one.

| You want | Set in an entry of `alerts` |
| --- | --- |
| A message when a share fails | Only `sns_topic_arn` |
| A message for every change, also by hand | `only_failures = false` |
| The same for shares with another `region` | One more entry with that `region`, and a topic there |
| A pause | `enabled = false` |
| No messages at all | Remove `alerts` |

- The topic must not be FIFO. Its policy and its key must allow `events.amazonaws.com`. **In the key use only
  `aws:sns:topicArn` as the condition:** AWS does not support `aws:SourceAccount` and `aws:SourceArn` there, and no message
  would arrive. The example has both.
- AWS does not promise to deliver every event. This is a help, not an audit log: that is CloudTrail.
- The accounts that you share with can use `alerts` too, in their own call.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `enable_organization_sharing` | Allows sharing in the organization without invitations. Once, in the management account. | `bool` | `false` | No |
| `shares` | Label to `{ resource_arns, share_with, permissions = [], allow_outside_organization = false, keep_access_after_leaving = false, service_source_accounts = [], region = null }`. | `map(object({...}))` | `{}` | No |
| `permissions` | Label to `{ resource_type, actions, conditions = [] }`. A condition is `{ test, variable, values }`. | `map(object({...}))` | `{}` | No |
| `accept_shares` | Label to the ARN of a share from outside the organization. | `map(string)` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, only_failures = true, region = null, enabled = true }`. See [below](#know-when-a-share-changes). | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `share_arns` | Label to ARN. Used by `accept_shares` in an account outside the organization. | No |
| `alert_rule_arns` | Label of each alert to the ARN of its rule. | No |

There are no `ids`: the ID of a share is its ARN.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| Adding or removing a resource or an account | In place. The others do not notice |
| `permissions` of a share, or the actions of your own permission | **Replaces the share.** Every account in it loses access for a moment |
| Removing all `permissions` of a share | No effect: AWS keeps the last ones. Rename the label to start again with the defaults |
| `region`, `keep_access_after_leaving`, a label of `shares` | Replaces the share |
| `application`, `environment`, `name` | Renames the shares in place. Your own permissions get a new name, which replaces the shares that use them |
| `enable_organization_sharing = false` | Stops sharing in the organization. Shares with OUs stop working |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `OperationNotPermittedException` for an OU or the organization | Sharing in the organization is off | `enable_organization_sharing = true` in the management account |
| An account sees nothing | It is outside the organization and has not accepted, or its own IAM does not allow it | `accept_shares` there, or change its role |
| The plan wants to add an outside account again | It has not accepted yet | Accept, then plan again |
| A subnet cannot be removed | Another account still has something in it | Remove that first |
| `Invalid for_each argument` in `accept_shares` | The share is created in the same apply | Its label must be fixed text; only the ARN may be new |
| No message arrives | The topic or its key does not allow EventBridge, or nobody subscribed | See [Know when a share changes](#know-when-a-share-changes), and the metric `FailedInvocations` of the rule |

### Sandbox test

`tests/sandbox` shares a new KMS key with a second account, once with its own permission and once with the AWS one, and
adds an alert. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Set `sandbox_other_account_id` to the ID of another account of the same organization, with
  `-var sandbox_other_account_id=<ID>`.
- Sharing in the organization must be on.
- The KMS key stays in "Pending deletion" for 7 days. The test does not cover invitations or OUs.

## AWS References

- What can be shared: https://docs.aws.amazon.com/ram/latest/userguide/shareable.html
- Your own permissions: https://docs.aws.amazon.com/ram/latest/userguide/create-customer-managed-permissions.html
- Events: https://docs.aws.amazon.com/ram/latest/userguide/using-eventbridge.html
