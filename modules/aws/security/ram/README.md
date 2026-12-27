# AWS RAM Module

Shares resources with other accounts through AWS Resource Access Manager (RAM), so that you build something once and
every account uses it: a transit gateway, subnets, DNS rules, IP address pools and about 80 other types. Each share says
**what** (`resource_arns`), **with whom** (`share_with`), and if you want, **what they may do** (`permissions`).

With only the required inputs it shares nothing.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `account` |
| Create it | One for each group of things that are shared with the same accounts |
| Price while idle | None |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `shares[*].resource_arns` | `network/transit-gateway/hub` `arn`, `network/ipam` `pool_arns`, `network/route53/resolver` `rule_arns`, `network/route53/profile` `arn`, `network/route53/dns-firewall` `rule_group_arns`, `network/vpc-lattice` `service_network_arn`, `security/ssm/parameter-store` `arns` | What other accounts may use |
| `accept_shares[*]` | `security/ram` `share_arns` | Invitations, only outside the organization |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a changed share |

## Used by

| Output | Goes to |
| --- | --- |
| `share_arns` | `security/ram` `accept_shares[*]` |

## Values by environment

Share with the accounts that need it, not with the whole organization, so that dev never sees what belongs to prod.

## Architecture & Managed Resources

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

### Choosing inputs

| You need | Use |
| --- | --- |
| To share without invitations, or with an OU or the whole organization | First, in the management account: `enable_organization_sharing = true` |
| To share with some accounts | `share_with = ["444455556666"]` |
| To share with every account, also new ones | `share_with = [module.organization.arn]` |
| To share with one OU | `share_with = [module.organization.organizational_unit_arns["workloads"]]` |
| To share with one role | `share_with = ["arn:aws:iam::444455556666:role/app"]`, for the types that allow it |
| To give less than AWS gives by default | `permissions`, for some types, see [below](#permissions) |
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

### Permissions

Without `permissions`, AWS gives the default permission of each type, which is enough for normal use. To give less, use
one of these in `shares[*].permissions`:

| Value | Example |
| --- | --- |
| The name of an AWS permission | `AWSRAMDefaultPermissionTransitGateway`. List them with `aws ram list-permissions` |
| The ARN of a permission | `arn:aws:ram::aws:permission/...` |
| A label of your own `permissions` | `use-pool` |

- **One for each type.** A share with subnets and a transit gateway needs two permissions, or none.
- **Your own permission works only for some types,** such as IPAM pools, parameters, KMS keys and Route 53 Profiles, and not for transit
  gateways, subnets, prefix lists, Resolver rules, Network Firewall, Glue or Aurora: there the apply fails. The AWS list below has a column
  for it. AWS refuses the conditions `aws:PrincipalOrgID`, `aws:PrincipalOrgPaths`, `aws:PrincipalAccount`, `aws:SourceArn` and
  `aws:SourceAccount`.
- **RAM is only the upper limit.** The other account must still allow its own users in IAM.
- A KMS key that encrypts a shared resource is not shared with it. Allow the other account in the key policy, with
  `key_policy_statements` of `security/kms`.

### What you can share

The [complete example](examples/main.tf) has a ready share for every type below, with the ARN format.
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

Not in the example: Outposts, AppRegistry, Marketplace entities and Refactor Spaces, which also work, and App Mesh, which AWS ended on
2026-09-30.

**The account that owns a resource shares it.** The example has everything in one account to keep it short. With several
owners, call the module once for each. Billing views belong to the management account.

These cannot be shared with RAM, and the module says so at plan: S3 buckets, SQS, SNS, Lambda, ECR, Secrets Manager,
DynamoDB, CloudWatch Logs and IAM. They have their own policy for other accounts.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account that **owns** something to share: `providers = { aws = aws.<alias> }`. The accounts that only use it need no call inside the organization |
| Use it from another account | That is what the module does: `share_with` |
| Create it in another Region | `shares[*].region`. One call covers all Regions |
| Copy it to other Regions | Not supported by AWS: a share holds resources of one Region. Use one entry for each Region |

### Argument coverage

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

### What this module cannot set

The Terraform provider has no resource or argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it |
| --- | --- |
| Parameters of a permission, with a different value for each share | Console or `aws ram associate-resource-share-permission` |
| Leaving a share that an organization gave you | Only the owner can end it |

### What Terraform does not show

- Whether a partner accepted the invitation. Look at "Shared principals" in the console.
- What the other accounts build on the shared resource. AWS refuses to stop sharing a subnet that is in use.

## Security & Compliance Guardrails

- **Inside the organization by default.** Another company gets nothing unless `allow_outside_organization = true`.
- **Wrong shares fail at plan:** a type that RAM cannot share, a subnet for an outside account, a role for a type that
  takes only whole accounts, a resource of another Region, a global resource outside `us-east-1`.
- **A tighter permission reaches the shares.** AWS leaves old shares on the old version of a permission. This module gives
  a changed permission a new name, so that every share takes it. See [Lifecycle](#lifecycle-and-recreation).
- Permissions take exact actions only, no wildcards.
- `share_with` the organization also includes accounts that join later. Use an OU for less.

### Baseline features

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

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

A share for almost every type, from start to end. All IDs are placeholders.

1. The management account allows sharing in the organization, once.
2. The platform account shares with the organization, an OU, one account, one role, an AWS service and a partner. It also
   accepts a share from a vendor, and gets a message when a share fails.
3. The partner accepts its share.
4. The workload account uses the shared transit gateway and DNS rule.

Copy only the shares that you need; [What you can share](#what-you-can-share) says which one has which type.

### Know when a share changes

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
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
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

- What can be shared: <https://docs.aws.amazon.com/ram/latest/userguide/shareable.html>
- Your own permissions: <https://docs.aws.amazon.com/ram/latest/userguide/create-customer-managed-permissions.html>
- Events: <https://docs.aws.amazon.com/ram/latest/userguide/using-eventbridge.html>
