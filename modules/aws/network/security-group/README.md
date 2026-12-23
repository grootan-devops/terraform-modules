# AWS Security Group Module

One security group of a VPC, with its inbound and outbound rules. With only the required inputs you get a group with
**no rule in either direction**: nothing gets in, and nothing gets out. Every rule is one that you wrote.

### Architecture & Managed Resources

```mermaid
flowchart LR
  vpc[network/vpc] -->|vpc_id| sg[aws_security_group.this]
  lists[Prefix list of AWS] -->|prefix_list_id| in
  in["aws_vpc_security_group_ingress_rule.this[key]"] -->|security_group_id| sg
  out["aws_vpc_security_group_egress_rule.this[key]"] -->|security_group_id| sg
  excl[aws_vpc_security_group_rules_exclusive.this] -->|rule IDs| sg
  assoc["aws_vpc_security_group_vpc_association.this[label]"] -->|security_group_id| sg
  sg -->|id| users[Load balancers, compute, databases]
  sg -->|arn| ram[security/ram]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_security_group.this` | Always | `vpc_id`, `description`, the name inputs, `tags` |
| `aws_vpc_security_group_ingress_rule.this["<key>"]` | One per entry | `ingress` |
| `aws_vpc_security_group_egress_rule.this["<key>"]` | One per entry | `egress` |
| `aws_vpc_security_group_rules_exclusive.this[0]` | When asked | `rules_exclusive` |
| `aws_vpc_security_group_vpc_association.this["<label>"]` | One per entry | `vpc_associations` |

The group is named `<application>-<environment>-<name>-` and a random suffix, so that a new group can exist next to
the old one. The `Name` tag, which the console shows, has no suffix.

Use this module for a group that you manage yourself. Modules of this repository that create a group for their own
resource keep it.

#### Choosing inputs

Each rule names **one** source (inbound) or destination (outbound):

| You need | Field of the rule |
| --- | --- |
| IPv4 addresses | `cidr_ipv4 = "10.0.0.0/16"` |
| IPv6 addresses | `cidr_ipv6 = "2001:db8::/32"` |
| Several ranges of your own | A `locals` map and a `for` loop, as in the [complete example](#complete-production-example) |
| S3, DynamoDB or CloudFront | `prefix_list_id` of the list that AWS maintains |
| Another group | `security_group_id = module.app.id` |
| Members of this group among themselves | `self = true` |
| Everyone, on purpose | `cidr_ipv4 = "0.0.0.0/0"` and `cidr_ipv6 = "::/0"` |

| Traffic | `protocol`, `from_port`, `to_port` |
| --- | --- |
| One TCP port | `from_port = 443`. `tcp` and `to_port = from_port` are the defaults |
| A range | `from_port = 8000, to_port = 8080` |
| UDP | `protocol = "udp"` and the ports |
| Everything | `protocol = "-1"`, no ports |
| Ping | `protocol = "icmp", from_port = 8, to_port = 0`. For IPv6 `protocol = "icmpv6", from_port = 128` |
| All ICMP | `protocol = "icmp"`, no ports |
| Another protocol, such as ESP | `protocol = "50"`, no ports |

- **Keys are yours.** A key such as `https` names the rule in the state and in its `Name` tag. Keys are fixed text;
  the IDs inside a rule may come from the same apply.
- **Two groups may name each other.** See [Groups that name each other](#groups-that-name-each-other).
- **Two rules of one direction may not allow the same thing.** AWS refuses the second, so the module says so at plan.
- A group of another account is written `<account ID>/sg-...`. A group of your own account is written `sg-...`, or
  Terraform shows a change on every plan.

#### Where a group can be named

| The other group is | Inbound rule | Outbound rule |
| --- | --- | --- |
| In the same VPC | Yes | Yes |
| In a peered VPC, or in a shared VPC | Yes | Yes |
| In a VPC on the same transit gateway | Yes, with security group referencing on the gateway and on both attachments | No. Use ranges |

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Shared VPC: pass `arn` to `security/ram`, only inside the organization. Peered VPC: the other account names it as `<account ID>/sg-...` |
| Create it in another Region | Pass a provider of that Region |
| Copy it to other Regions | Not supported by AWS: a group belongs to a VPC. Call the module once for each Region |

To share a group (see [Share security groups](https://docs.aws.amazon.com/vpc/latest/userguide/security-group-sharing.html)),
the account owns both the group and the VPC, and the VPC is not the default VPC. The other accounts also need a shared
subnet of that VPC.

`vpc_associations` is something else: it lets **your** resources in more VPCs of the same Region use the group. The VPC
is yours or has subnets shared with you, and is not a default VPC
([Associate security groups with multiple VPCs](https://docs.aws.amazon.com/vpc/latest/userguide/security-group-assoc.html)).

#### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_security_group` | `name_prefix`, `tags` | Built from the name and `tags` |
| | `description` | `description` |
| | `vpc_id` | `vpc_id` |
| | `name` | Not an input: a fixed name cannot be replaced without an outage |
| | `ingress`, `egress` | Not used: inline rules conflict with the rule resources |
| | `revoke_rules_on_delete` | Not an input: the rules are resources, and Terraform removes them first |
| Rule resources | `cidr_ipv4`, `cidr_ipv6`, `prefix_list_id`, `description`, `from_port`, `to_port` | The field of the same name |
| | `referenced_security_group_id` | `security_group_id`, or `self` |
| | `ip_protocol` | `protocol` |
| | `security_group_id`, `tags` | The group, and the built tags |
| `aws_vpc_security_group_rules_exclusive` | `security_group_id`, rule IDs | `rules_exclusive` |
| `aws_vpc_security_group_vpc_association` | `vpc_id` | `vpc_associations` |
| All | `region` | Not an input: the Region of the provider |

`aws_security_group_rule` is not used: the provider advises against it.

#### What this module cannot set

The Terraform provider has no argument for this setting (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Max rules (`MaxRules`), a rule limit for one group | Console, or `aws ec2 create-security-group --max-rules` for a new group | Leave it off, and ask for a higher account quota if 60 rules are not enough |

#### What Terraform does not show

- With `rules_exclusive = false`, a rule that somebody added by hand stays, and `terraform plan` does not show it.
- Which resources use the group.
- A rule that is stale because the group that it names, or the peering, is gone. The console marks it.

### Security & Compliance Guardrails

- **No rule by default**, in either direction. AWS gives a new group a rule that allows everything out; it is removed
  when the group is created. Add your own `egress` rules.
- **Public is never a default.** `0.0.0.0/0` and `::/0` exist only where you write them. The module adds no second
  switch, so review these lines.
- A prefix list with a public range makes a rule public, too.
- Security groups allow, they never deny, and they cannot block the Route 53 Resolver of the VPC.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has no switch. It refuses to delete a group that is in use. |
| Backup and recovery | Not supported: a group holds no data. The code is the copy. |
| KMS encryption | Not applicable: nothing is stored, so there is no KMS input. |
| Encryption in transit | Not supported: a group filters traffic and does not encrypt it. Use TLS on your resources. |
| Logs | The module creates none. Flow logs of `network/vpc` show accepted and rejected traffic, and CloudTrail records changes. |
| Alarms and alerts | None, see the table below. |
| IAM | The module creates no role. |
| Public access | Off. Only with a public rule that you write. |
| High availability | Regional and managed by AWS. |
| Secrets | None. |
| Cost | No charge. |

| Alarm | Default | Why |
| --- | --- | --- |
| None | Not offered | Security groups publish no CloudWatch metric |

An alert for a rule change can be built from the CloudTrail events. This module does not do it.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of the resources
or arguments was marked deprecated in the provider documentation, and security groups were not on the AWS maintenance or
sunset lists.

AWS charges nothing for security groups.

## Usage Examples

### Minimal Working Example

```hcl
module "security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "web"
  vpc_id      = "vpc-0123456789abcdef0"
}
```

### Complete Production Example

A public load balancer, an application and a database, each with its own group, and the groups name each other. A
local map holds the addresses of partners. A group for agents is used in a second VPC, too. The database group
removes rules that were added by hand. `network/vpc` provides the rest.

```hcl
provider "aws" {
  region = "us-east-1"
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"
  nat         = { mode = "regional" }

  subnets = {
    public   = { type = "public", cidr_blocks = { "us-east-1a" = "10.20.0.0/24", "us-east-1b" = "10.20.1.0/24" } }
    app      = { type = "private", cidr_blocks = { "us-east-1a" = "10.20.16.0/20", "us-east-1b" = "10.20.32.0/20" } }
    database = { type = "isolated", cidr_blocks = { "us-east-1a" = "10.20.64.0/24", "us-east-1b" = "10.20.65.0/24" } }
  }
}

module "reporting_vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reporting"
  cidr_block  = "10.30.0.0/16"
  encryption  = "aws_key"

  subnets = {
    reports = { type = "isolated", cidr_blocks = { "us-east-1a" = "10.30.0.0/24", "us-east-1b" = "10.30.1.0/24" } }
  }
}

locals {
  partners = {
    payments = "203.0.113.0/24"
    shipping = "198.51.100.0/24"
  }
}

module "load_balancer_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "load-balancer"
  description = "Public load balancer of the shop"
  vpc_id      = module.vpc.id
  tags        = { Team = "shop" }

  ingress = merge(
    {
      https      = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, description = "HTTPS from everywhere" }
      https-ipv6 = { cidr_ipv6 = "::/0", from_port = 443, description = "HTTPS from everywhere" }
    },
    { for partner, cidr in local.partners : "callback-${partner}" => { cidr_ipv4 = cidr, from_port = 8443, description = "Callbacks from ${partner}" } },
  )

  egress = {
    app = { security_group_id = module.app_security_group.id, from_port = 8080 }
  }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "app"
  vpc_id      = module.vpc.id

  ingress = {
    load-balancer = { security_group_id = module.load_balancer_security_group.id, from_port = 8080 }
    cluster       = { self = true, protocol = "-1" }
    ping          = { cidr_ipv4 = module.vpc.cidr_block, protocol = "icmp", from_port = 8, to_port = 0 }
  }

  egress = merge(
    {
      database  = { security_group_id = module.database_security_group.id, from_port = 5432 }
      cluster   = { self = true, protocol = "-1" }
      telemetry = { cidr_ipv6 = "2001:db8::/32", protocol = "udp", from_port = 4317, to_port = 4318 }
    },
    { for partner, cidr in local.partners : "https-${partner}" => { cidr_ipv4 = cidr, from_port = 443, description = "HTTPS to ${partner}" } },
  )
}

module "database_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "database"
  vpc_id      = module.vpc.id

  ingress = {
    app = { security_group_id = module.app_security_group.id, from_port = 5432 }
  }

  rules_exclusive = true
}

module "agents_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "agents"
  vpc_id      = module.vpc.id

  egress = {
    s3 = { prefix_list_id = "pl-0123456789abcdef0", from_port = 443, description = "S3, a list that AWS maintains" }
  }

  vpc_associations = { reporting = module.reporting_vpc.id }
}
```

What cannot be combined: a rule takes one source or destination; `protocol = "-1"` and protocol numbers take no ports;
`vpc_associations` cannot name `vpc_id`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Not starting with `sg-`. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. The full name is at most 128 characters. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `vpc_id` | VPC of the group. | `string` | `**Required**` | Yes |
| `description` | Text of the group. `null` is the full name. A change replaces the group. | `string` | `null` | No |
| `ingress` | Inbound rules by key: `{ cidr_ipv4, cidr_ipv6, prefix_list_id, security_group_id, self = false, protocol = "tcp", from_port, to_port, description }`. One source for each. | `map(object({...}))` | `{}` | No |
| `egress` | Outbound rules by key, with the same fields. One destination for each. | `map(object({...}))` | `{}` | No |
| `rules_exclusive` | Removes rules of the group that are not in `ingress` and `egress`. | `bool` | `false` | No |
| `vpc_associations` | Label to the ID of one more VPC that uses the group. | `map(string)` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the group. Ready after `vpc_associations`, not after the rules. | No |
| `arn` | ARN of the group. Used by `security/ram`. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| Adding or removing a rule | Only that rule |
| Ports, range, list, named group or `description` of a rule | In place |
| The **kind** of source or destination of a rule, such as `cidr_ipv4` to `security_group_id` | Replaces the rule. That traffic stops for a moment |
| The key of a rule | Removes and adds the same rule. AWS can refuse it as a duplicate: apply again |
| `rules_exclusive = true` | Removes every other rule of the group |
| `rules_exclusive = false` | Removes nothing |
| `application`, `environment`, `name`, `description`, `vpc_id` | **Replaces the group**, see below |

### Replacing a group

Terraform creates the new group first, moves what it manages to it, and then deletes the old one.

- **A group in use cannot be deleted.** If a network interface, or a rule of another group, outside this state still
  names the old group, the delete fails after 15 minutes. The new group stays, and the old one remains in the state as
  "deposed". Move those users to the new ID, then apply again.
- **Traffic can stop for a moment.** Terraform does not promise that the old rules stay until every resource has moved.
- **Without a gap:** add a second call with a new `name`, move your resources to it, then remove the first one.

### Groups that name each other

Two calls may name each other, as `app` and `database` do in the complete example. Terraform creates both groups, then
the rules, and removes the rules first.

- Do **not** put `depends_on` between the two module calls: that makes a cycle.
- `id` does not wait for the rules. A resource that needs them at start, such as an instance that downloads software,
  takes `depends_on = [module.<group>]` on the resource.
- Groups in **different states** that name each other need two or three applies, and a destroy fails while the other
  state still names the group. Remove that rule first.

### Traps

- **No outbound rule means no outbound traffic.** Answers to allowed inbound traffic still leave, because groups are
  stateful.
- **A prefix list costs its full size.** A rule with a list of `max_entries = 20` counts as 20 rules.
- **Quotas**, per Region ([VPC quotas](https://docs.aws.amazon.com/vpc/latest/userguide/amazon-vpc-limits.html)): 60
  inbound and 60 outbound rules for each group, separately for IPv4 and IPv6; 5 groups for each network interface (up to
  16); rules times groups at most 1,000; 2,500 groups. The module does not check them.
- **`rules_exclusive` fights with other tools.** Kubernetes controllers and some AWS services add their own rules to a
  group. Leave it off for such a group.
- A rule change may not end connections that are already open
  ([connection tracking](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/security-group-connection-tracking.html)).
- Changing a rule that names a group of **another account** in place was not tested. If it fails, give the rule a new key.
- Deleting a group of a Lambda function can take up to 45 minutes.
- A VPC cannot be disassociated while a network interface there uses the group.

### Sandbox test

`tests/sandbox` creates two VPCs with `network/vpc`, then a group with every
kind of rule, replaces it, and lets two groups name each other. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Set `sandbox_zone` to a zone of the Region, with `-var sandbox_zone=<zone>`.
- It needs room for two more VPCs in the Region. Their flow log groups use a key of AWS and keep 3 days.
- It does not cover sharing, other accounts or a transit gateway.

## AWS References

- Rules, referencing and quotas: https://docs.aws.amazon.com/vpc/latest/userguide/security-group-rules.html
- Names and characters: https://docs.aws.amazon.com/AWSEC2/latest/APIReference/API_CreateSecurityGroup.html
- Referencing over a transit gateway: https://docs.aws.amazon.com/vpc/latest/tgw/tgw-vpc-attachments.html
