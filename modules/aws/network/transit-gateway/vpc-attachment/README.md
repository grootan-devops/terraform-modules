# AWS Transit Gateway VPC Attachment Module

Connects one VPC to a transit gateway, and sends traffic of that VPC to it. Use it in the account that owns the VPC, once
for each VPC.

With only the required inputs the VPC is attached, but no traffic flows. The network team decides in
[`network/transit-gateway/hub`](../hub/README.md) what this VPC can reach, and `routes` sends the traffic there.

### Architecture & Managed Resources

```mermaid
flowchart LR
  hub[network/transit-gateway/hub] -->|transit_gateway_id| att[aws_ec2_transit_gateway_vpc_attachment.this]
  vpc[network/vpc] -->|vpc_id, subnet_ids| att
  vpc -->|routes.route_table_ids| route["aws_route.this[table/destination]"]
  att -->|transit_gateway_id| route
  att -->|id| hubatt[attachments of the hub]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_ec2_transit_gateway_vpc_attachment.this` | Always | The required inputs and the options |
| `aws_route.this["<table>/<destination>"]` | One for each route table and destination | `routes` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| To connect a VPC | `transit_gateway_id`, `vpc_id`, `subnet_ids` |
| To send traffic to other networks | `routes` |
| To send all traffic to a central firewall | `destination_cidr_blocks = ["0.0.0.0/0"]`, and no NAT gateway in this VPC |
| A VPC with firewalls that all traffic passes | `appliance_mode = true` |
| Security groups that name a group of another VPC | `security_group_referencing = true` here, on the other attachment and on the hub |
| IPv6 | `ipv6_support = true`, IPv6 ranges on the subnets, and `routes.destination_ipv6_cidr_blocks` |

- **Give the hub its own small subnets**, a `/28` in each zone, with an open network ACL. AWS uses one address in each.
- **Use every zone that the VPC uses.** Instances in a zone without a subnet here cannot reach the hub.
- `routes` belongs to the route tables of your apps. The table of the hub subnets needs it only in a firewall or egress VPC.
- Every table gets every destination. For different destinations in different tables, write an `aws_route` for the
  exception.

#### Order of applies

| Case | Applies |
| --- | --- |
| Hub and VPC in one account and state | One, with `routes` |
| Another account, acceptance by hand | 1. This module without `routes`. 2. The network team adds the `id` to `attachments` of the hub, with `accept = true`. 3. `routes` |
| Another account, the hub accepts by itself | 1. This module with `routes`. 2. The network team adds the `id` to `attachments`, without `accept` |
| Two accounts in one state | One, with `depends_on = [module.ram]` on this module. See the [complete example](#complete-production-example) |

- In another account the hub must be shared first, with `security/ram`. The full table is in the
  [README of the hub](../hub/README.md#order-of-applies).
- Never put `depends_on` between this module and the hub, because they need each other.
- **To disconnect:** 1. remove `routes`, 2. the network team removes the entry, 3. remove this module.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call in the account that owns the VPC: `providers = { aws = aws.<alias> }` |
| Use it from another account | The hub can be in another account: share it with `security/ram`. A shared VPC is attached by its owner |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. The hub must be in the same Region as the VPC |
| Copy it to other Regions | Not needed: a VPC lives in one Region. Two Regions connect through `peerings` of the hub |

#### Not covered

| Left out | Reason |
| --- | --- |
| Association and propagation | They belong to the owner of the hub, in `attachments` |
| Default route table of the hub | The hub module has none. With a hub of somebody else, its settings decide |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-23.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| 1:1 NAT for overlapping addresses | Console, by the owner of the hub. Not together with `appliance_mode` | Better give every VPC its own range |

### Security & Compliance Guardrails

- An attachment gives no access by itself. The network team chooses the route table, and the security groups of the VPC still
  decide what comes in.
- No route is created unless you ask for it.
- At least two zones, unless `allow_single_zone = true`.
- Wrong IDs, ranges with host bits, IPv4 in the IPv6 list and names of Local Zones fail at plan.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS. |
| Backup | Not supported by AWS. The code is the backup. |
| KMS encryption | Nothing is stored, so there is no KMS input. |
| Encryption in transit | Set on the hub with `encryption_support`. |
| Logs | None here. The hub has `flow_logs`, and the VPC has its own flow logs. |
| Alarms | In the module of the hub, for the whole hub. |
| IAM | No role is needed. |
| Public access | None. |
| High availability | Two zones or more. Use every zone of the VPC. |
| Secrets | None. |
| Cost | A price by the hour from acceptance, and for each GB that this VPC sends. The owner of the VPC pays. [Prices](https://aws.amazon.com/transit-gateway/pricing/). |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of the resources or arguments was deprecated in the provider docs, and Transit Gateway was on
none of the AWS maintenance, sunset or shutdown lists.

## Usage Examples

### Minimal Working Example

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
  region = "eu-west-1"
}

module "attachment" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"

  application        = "orders"
  environment        = "prod"
  name               = "main"
  transit_gateway_id = "tgw-0123456789abcdef0"
  vpc_id             = "vpc-0123456789abcdef0"

  subnet_ids = {
    eu-west-1a = "subnet-0123456789abcdef0"
    eu-west-1b = "subnet-0123456789abcdef1"
  }
}
```

### Complete Production Example

A VPC in the account `444455556666`, and a hub in the network account `111122223333`, in one apply. The hub is shared, the
VPC attaches to it, the hub accepts, and the routes follow. With two states, leave out the modules `hub` and `ram`, and
follow the [order of applies](#order-of-applies).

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
  region = "eu-west-1"
}

provider "aws" {
  alias  = "network"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::111122223333:role/terraform"
  }
}

module "hub" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/hub?ref=<version>"
  providers = { aws = aws.network }

  application                = "platform"
  environment                = "prod"
  name                       = "hub"
  security_group_referencing = true
  route_tables               = ["shared"]

  attachments = {
    orders = {
      id           = module.attachment.id
      accept       = true
      route_table  = "shared"
      propagate_to = ["shared"]
    }
  }
}

module "ram" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = { aws = aws.network }

  application = "platform"
  environment = "prod"
  name        = "network"

  shares = {
    hub = {
      resource_arns = [module.hub.arn]
      share_with    = ["444455556666"]
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.1.0.0/16"
  ipv6        = { enabled = true }
  encryption  = "aws_key"

  subnets = {
    app = {
      type                = "isolated"
      cidr_blocks         = { eu-west-1a = "10.1.0.0/20", eu-west-1b = "10.1.16.0/20" }
      ipv6_subnet_numbers = { eu-west-1a = 0, eu-west-1b = 1 }
    }
    hub = {
      type                = "isolated"
      cidr_blocks         = { eu-west-1a = "10.1.255.0/28", eu-west-1b = "10.1.255.16/28" }
      ipv6_subnet_numbers = { eu-west-1a = 2, eu-west-1b = 3 }
    }
  }
}

module "attachment" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "main"
  tags        = { Team = "orders" }

  transit_gateway_id         = module.hub.id
  vpc_id                     = module.vpc.id
  subnet_ids                 = module.vpc.subnet_ids_by_zone["hub"]
  allow_single_zone          = false
  appliance_mode             = false
  dns_support                = true
  ipv6_support               = true
  security_group_referencing = true

  routes = {
    route_table_ids              = { for key, id in module.vpc.route_table_ids : key => id if startswith(key, "app") }
    destination_cidr_blocks      = ["10.0.0.0/8"]
    destination_ipv6_cidr_blocks = ["2001:db8:100::/40"]
    destination_prefix_list_ids  = { offices = "pl-0123456789abcdef0" }
  }

  depends_on = [module.ram]
}

output "id" {
  description = "ID of the attachment. The network team puts it into attachments of the hub."
  value       = module.attachment.id
}

output "arn" {
  description = "ARN of the attachment."
  value       = module.attachment.arn
}
```

Two VPCs in the same account, and a central firewall, are in the examples of the
[hub](../hub/README.md#complete-production-example).

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `transit_gateway_id` | ID of the hub. | `string` | `**Required**` | Yes |
| `vpc_id` | ID of the VPC. | `string` | `**Required**` | Yes |
| `subnet_ids` | Zone name to subnet ID, one for each zone. `subnet_ids_by_zone["<tier>"]` of `network/vpc` fits. | `map(string)` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `allow_single_zone` | Allow only one zone. | `bool` | `false` | No |
| `appliance_mode` | Keep both directions of a connection in the same zone. For firewall VPCs only. | `bool` | `false` | No |
| `dns_support` | Public DNS names of instances in other VPCs resolve to private addresses. | `bool` | `true` | No |
| `ipv6_support` | The hub learns the IPv6 ranges of the VPC. | `bool` | `false` | No |
| `security_group_referencing` | Inbound rules can name security groups of other VPCs on the hub. | `bool` | `false` | No |
| `routes` | `{ route_table_ids = {}, destination_cidr_blocks = [], destination_ipv6_cidr_blocks = [], destination_prefix_list_ids = {} }`. The two maps have labels that you write. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the attachment. Used by `attachments[*].id` of the hub. | No |
| `arn` | ARN of the attachment. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `transit_gateway_id`, `vpc_id` | **Replaces the attachment.** It gets a new ID, and the hub must accept and connect it again |
| `subnet_ids`, and every option | In place |
| `appliance_mode` on a running attachment | Open connections can move to another zone and break |
| A label or a destination in `routes` | Replaces that route |
| `application`, `environment`, `name` | Renames in place |

The ranges in `routes` must be written by hand, because they are part of the key. The labels must be fixed text. Only the IDs
can come from the same apply.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `InvalidTransitGatewayID.NotFound` for the attachment | The hub is not shared with this account, or is in another Region | Look at the share in `security/ram` |
| `InvalidTransitGatewayID.NotFound` for a route, after 5 minutes | The hub has not accepted the attachment yet | Accept it, then apply again |
| `RouteAlreadyExists` | The table already has this destination, for example `0.0.0.0/0` to a NAT gateway | Use one way for each destination. A more specific range can go next to it |
| Only some instances reach the hub | Their zone is not in `subnet_ids` | Add the zone |
| Attached, routed, and still no answer | The network team gave it no `route_table`, or the way back is missing | Ask for `route_table` and `propagate_to` |

### Quotas

[AWS defaults](https://docs.aws.amazon.com/vpc/latest/tgw/transit-gateway-quotas.html): 5 hubs for each VPC, and one attachment
between a VPC and a hub. Neither can be raised.

### Sandbox test

`tests/sandbox` creates a hub, a VPC, the attachment and its routes, in one account. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- The Region must have the zones `a` and `b` for your account.
- It does not test a hub of another account.
- Nothing stays behind.

## AWS References

- VPC attachments and appliance mode: https://docs.aws.amazon.com/vpc/latest/tgw/tgw-vpc-attachments.html
- Best practices: https://docs.aws.amazon.com/vpc/latest/tgw/tgw-best-design-practices.html
- Routes to a transit gateway: https://docs.aws.amazon.com/vpc/latest/userguide/route-table-options.html
