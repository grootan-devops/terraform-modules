# AWS VPC Peering Module

Connects two VPCs directly, so that they reach each other on private addresses: in one account or two, in one Region or
two. One call makes the connection, accepts it, and adds the routes on both sides.

With only the required inputs the connection is made and accepted, but no route table is changed and no traffic flows.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `network` |
| Create it | One for each pair of VPCs. For more than about three VPCs take `network/transit-gateway/hub` |
| Price while idle | None. You pay for traffic between zones and Regions |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `requester.vpc_id` | `network/vpc` `id` | The VPC that asks |
| `requester.cidr_blocks` | `network/vpc` `cidr_blocks` | Its address ranges, for the routes of the other side |
| `requester.ipv6_cidr_blocks` | `network/vpc` `ipv6_cidr_block` | The same for IPv6 |
| `requester.routes.route_table_ids` | `network/vpc` `route_table_ids` | Which of its subnets reach the other VPC |
| `accepter.vpc_id` | `network/vpc` `id` | The other VPC |
| `accepter.cidr_blocks` | `network/vpc` `cidr_blocks` | Its address ranges |
| `accepter.ipv6_cidr_blocks` | `network/vpc` `ipv6_cidr_block` | The same for IPv6 |
| `accepter.routes.route_table_ids` | `network/vpc` `route_table_ids` | Which of its subnets reach the first VPC |

## Used by

No other module takes an output of this one yet.

## Values by environment

Connect only VPCs of the same level: dev with dev, prod with prod. Security groups still decide who may talk.

## Architecture & Managed Resources

```mermaid
flowchart LR
  req[requester] --> pcx[aws_vpc_peering_connection.this]
  acc[accepter] --> pcx
  acc --> yes["aws_vpc_peering_connection_accepter.this[0]"]
  pcx -->|vpc_peering_connection_id| yes
  req -->|routes| rr["aws_route.requester[table/index]"]
  acc -->|routes| ra["aws_route.accepter[table/index]"]
  dns[dns_resolution] --> or["aws_vpc_peering_connection_options.requester[0]"]
  dns --> oa["aws_vpc_peering_connection_options.accepter[0]"]
  yes -->|id| rr
  yes -->|id| ra
  yes -->|id| or
  yes -->|id| oa
  yes --> out[id, arn]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_vpc_peering_connection.this` | Always, on the side of the requester | `requester`, `accepter` |
| `aws_vpc_peering_connection_accepter.this[0]` | While `accepter.accept` is `true` | `accepter` |
| `aws_route.requester["<table>/<number>"]` | One for each route table and range of the other VPC; IPv6 keys are `<table>/ipv6-<number>` | `requester.routes` |
| `aws_route.accepter["<table>/<number>"]` | The same on the other side | `accepter.routes` |
| `aws_vpc_peering_connection_options.requester[0]` | While the module accepts, or `dns_resolution` is `true` | `dns_resolution` |
| `aws_vpc_peering_connection_options.accepter[0]` | While the module accepts | `dns_resolution` |

The connection has the Name tag `<application>-<environment>-<name>` on both sides.

### Choosing inputs

The **requester** asks for the connection. The **accepter** says yes. Which VPC is which changes nothing for the traffic.

The module always needs a second provider, `aws.accepter`. It says in which account and Region the accepter is.
Terraform cannot make it optional, so in one account you pass your own provider again. That one line is all:

| Case | `providers` | Also set |
| --- | --- | --- |
| Same account, same Region | `{ aws.accepter = aws }` | Nothing |
| Same account, other Region | `{ aws.accepter = aws }` | `accepter.region` |
| Other account | `{ aws.accepter = aws.data }` | Nothing. The account, and the Region of `aws.data`, are read from it |
| Other account, and you cannot sign in to it | `{ aws.accepter = aws }` | `accepter.accept = false`, `accepter.account_id`, and `accepter.region` if it is another Region |

`requester` and `accepter` take the same fields. `accepter` has two more: `account_id` and `accept`.

| Field | Meaning | Default |
| --- | --- | --- |
| `vpc_id` | The VPC | Required |
| `cidr_blocks` | All IPv4 ranges of the VPC | Required |
| `ipv6_cidr_blocks` | IPv6 ranges of the VPC that are routed or checked | `[]` |
| `region` | Region of the VPC | Region of the provider. With `accept = false`, the accepter takes the Region of the requester |
| `routes.route_table_ids` | Key to route table ID, of this VPC | `{}` |
| `routes.destination_cidr_blocks` | IPv4 ranges of the other VPC to route | All of them |
| `routes.destination_ipv6_cidr_blocks` | IPv6 ranges of the other VPC to route | All of them |
| `account_id` | `accepter` only, and only with `accept = false` | `null` |
| `accept` | `accepter` only. The module accepts the connection | `true` |

**Same account, same Region:**

```hcl
module "peering" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-peering?ref=<version>"

  providers = { aws.accepter = aws }

  application = "shop"
  environment = "prod"
  name        = "app-to-data"

  requester = { vpc_id = module.vpc_app.id, cidr_blocks = module.vpc_app.cidr_blocks, routes = { route_table_ids = module.vpc_app.route_table_ids } }
  accepter  = { vpc_id = module.vpc_data.id, cidr_blocks = module.vpc_data.cidr_blocks, routes = { route_table_ids = module.vpc_data.route_table_ids } }
}
```

**Same account, other Region.** No second provider block: the resources have a `region` argument.

```hcl
  providers = { aws.accepter = aws }

  accepter = {
    vpc_id      = "vpc-0123456789abcdef1"
    region      = "eu-west-1"
    cidr_blocks = ["10.20.0.0/16"]
    routes      = { route_table_ids = { private = "rtb-0123456789abcdef1" } }
  }
```

**Other account.** The provider of the other account gives its account ID and Region. With another Region in the same
account as `aws.data`, set `accepter.region` as well.

See [the example](examples/main.tf).

**The owner accepts by hand.** The module makes the request and the routes of your side.

```hcl
  providers = { aws.accepter = aws }

  accepter = {
    vpc_id      = "vpc-0123456789abcdef2"
    cidr_blocks = ["10.40.0.0/16"]
    account_id  = "777788889999"
    accept      = false
  }
```

1. Apply. Send the output `id` to the owner.
2. The owner accepts it within 7 days, in the Region of their VPC, and adds routes to your ranges. After 7 days the
   request expires, and the next apply makes a new one.
3. Your routes start to work by themselves. Until then AWS shows them as `blackhole`.
4. Only if you want `dns_resolution`: set it now and apply again. It sets your side only.

### Routes

- `routes.route_table_ids` is a map of keys that you choose to route table IDs. `network/vpc` gives it as
  `route_table_ids`.
- Each table gets a route to **every** range in `cidr_blocks` and `ipv6_cidr_blocks` of the other VPC.
- To reach only a part, such as two subnets, set `destination_cidr_blocks` or `destination_ipv6_cidr_blocks`. Each entry
  must be inside a range of the other VPC. `[]` means no route for that family.
- Both sides need a route, or the answers do not come back.
- Write every IPv4 range of each VPC, also the second ones. AWS refuses the connection when any range overlaps, and the
  module can check only the ranges that you write.
- Route keys follow the position in the list, so that ranges that AWS assigns in the same apply work, such as IPv6 from
  Amazon. **Add new ranges at the end.** Removing or moving one replaces the routes after it, and a second apply can be
  needed.
- Never write the same destination in a second place, such as another call or a route by hand.

### Security groups and DNS

- The module opens nothing. Add rules to the security groups of both sides.
- In the **same Region**, a rule can name a security group of the other VPC; for another account write it as
  `<account ID>/sg-...`. Across Regions, use the address range. The connection must be active first, so put
  `depends_on = [module.peering]` on the module that has the rule.
- After you remove a peering, rules that name a group of the other VPC stay as "stale". Remove them.
- Without `dns_resolution`, a public DNS name of an instance in the other VPC gives its public address. With it, the
  private address. Both VPCs need DNS resolution and DNS hostnames, which `network/vpc` turns on.
- You cannot ask the DNS server of the other VPC. A private hosted zone must be associated with both VPCs in Route 53.

### Peering or transit gateway

Use this module for a few pairs of VPCs. Use `network/transit-gateway/hub` with `vpc-attachment` when:

| Need | Why peering does not do it |
| --- | --- |
| Many VPCs that all talk to each other | Each pair needs its own connection: 5 VPCs need 10, 10 VPCs need 45 |
| Traffic that goes through a middle VPC | A peering never passes traffic on |
| One shared NAT, firewall, VPN or Direct Connect | The other side cannot use them |
| One place that says who reaches whom | Every peering has its own routes |

Peering has no hourly price and no bandwidth limit of its own, so it stays a good choice for one busy pair.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<requester>, aws.accepter = aws.<accepter> }` |
| Use it from another account | That is what the module does: the VPC of the accepter can be in any account, with `aws.accepter`, or with `accept = false` |
| Create it in another Region | `requester.region` and `accepter.region`, or a provider of that Region |
| Copy it to other Regions | Not needed: one connection joins exactly two VPCs. Use one call for each pair |

The role behind `aws.accepter` needs `ec2:AcceptVpcPeeringConnection`, `ec2:DescribeVpcPeeringConnections`,
`ec2:ModifyVpcPeeringConnectionOptions`, `ec2:CreateTags`, `ec2:DeleteTags`, and for routes `ec2:CreateRoute`,
`ec2:ReplaceRoute`, `ec2:DeleteRoute` and `ec2:DescribeRouteTables`.

A VPC that another account shares with you through `security/ram` cannot be peered by you. Only its owner can.

### Not covered

| Left out | Why |
| --- | --- |
| Routes to `destination_prefix_list_id` | The module checks at plan that each route stays inside the other VPC, and it cannot look into a prefix list |
| Routes to another target: `gateway_id`, `nat_gateway_id`, `egress_only_gateway_id`, `transit_gateway_id`, `vpc_endpoint_id`, `network_interface_id`, `carrier_gateway_id`, `local_gateway_id`, `core_network_arn`, `odb_network_arn` | The routes here lead only into the peering. `network/vpc` and the module of the target make the others |
| `auto_accept` of the connection itself | It works only in one account and Region. The module accepts with a resource of its own, which works everywhere: `accepter.accept` |
| `allow_remote_vpc_dns_resolution` in the connection | The provider has a resource of its own for it, which waits until the connection is active: `dns_resolution` |

### Lifecycle and recreation

| Change | Effect |
| --- | --- |
| `vpc_id`, `region`, `account_id` of either side, or another account or Region behind a provider | New connection. Traffic stops until the new one and its routes are there |
| `accept` from `true` to `false` | The connection stays. The routes of the accepter are removed, and traffic back to you stops |
| `dns_resolution` off with `accept = false` | The setting is removed from Terraform but stays on in AWS. Turn it off in the console |
| Removing the module | The connection and the routes are removed |

### Traps

- **Not transitive.** If A is peered with B and with C, B does not reach C.
- **No edge services of the other side:** not its internet gateway, NAT gateway, VPN, Direct Connect, or S3 and
  DynamoDB gateway endpoints.
- **Overlapping ranges cannot be peered**, also when you would route only other ranges.
- **One connection for each pair.** A second call for the same two VPCs gets the same connection, and the two calls then
  fight over it.
- **Both providers in one account and Region** with different `default_tags` change the tags back and forth.
- **Encryption control** of a VPC in `enforce` mode needs the `vpc_peering` exclusion of `network/vpc`, unless the other
  VPC is in the same Region and also enforces without exclusions.
- **MTU** is 9001 bytes in one Region and 8500 bytes between Regions.

### Quotas

| Quota (default) | Value |
| --- | --- |
| Active peerings for each VPC | 50, can be raised to 125 |
| Requests that wait for acceptance | 25, can be raised |
| Time to accept a request | 7 days, fixed |
| Routes in one route table, IPv4 and IPv6 counted apart | 500, can be raised to 1000 |

### Alarms and logs

AWS publishes no CloudWatch metric and writes no log for a peering connection, so this module has no `alarms` and no log
input.

- Traffic over the connection is in the VPC flow logs, on by default in `network/vpc`.
- The alarm `peered_address_usage` of `network/vpc` watches the address quota of peered VPCs.
- CloudTrail records who created, accepted or deleted a connection.

### Cost

The connection is free. Data inside one Availability Zone is free, also between accounts. Data across zones or Regions is
charged. See [Amazon EC2 pricing](https://aws.amazon.com/ec2/pricing/on-demand/#Data_Transfer).

## Security & Compliance Guardrails

- The module accepts only the request that it made itself. It never accepts a request of somebody else.
- No route is added to a table that you did not name.
- A destination outside the ranges of the other VPC fails at plan, so `0.0.0.0/0` cannot slip in.
- Overlapping ranges, and `account_id` or `routes` that do not fit `accept`, fail at plan.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS for a peering connection. |
| Backup and recovery | Not applicable: it holds no data. The code is the copy. |
| KMS encryption | Not applicable: nothing is stored, so there is no KMS input. |
| Encryption in transit | AWS encrypts all traffic between Regions. Inside a Region, AWS encrypts traffic between instance types that support it. Use TLS in your applications. |
| Logs | None for a peering connection. Use VPC flow logs of `network/vpc`. |
| Alarms and alerts | None: AWS has no metric for a peering connection. |
| IAM | The module creates no role or policy. |
| Public access | None: traffic stays on private addresses inside the AWS network. |
| High availability | Managed by AWS, without a single point of failure. |
| Secrets | None. |
| Cost | No hourly price. Data across zones and Regions is charged. |

## Requirements & Providers

| Requirement | Version |
| --- | --- |
| Terraform | `>= 1.17.0` |
| `hashicorp/aws` | `>= 6.75.0`, with the alias `aws.accepter` |

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

The same code as `examples/main.tf`: another account and Region, the same account, and a partner who accepts by hand.

## Inputs Specification

The fields of `requester` and `accepter` are under [Choosing inputs](#choosing-inputs).

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the Name tag | `string` | **Required** | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. A label only | `string` | **Required** | Yes |
| `name` | Last part of the Name tag | `string` | **Required** | Yes |
| `tags` | Additional tags, at most 46 | `map(string)` | `{}` | No |
| `requester` | The VPC that asks: `vpc_id`, `cidr_blocks`, `ipv6_cidr_blocks`, `region`, `routes` | `object({...})` | **Required** | Yes |
| `accepter` | The other VPC: the same fields, `account_id`, `accept` | `object({...})` | **Required** | Yes |
| `dns_resolution` | Public DNS names give private addresses over the connection | `bool` | `false` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the connection. For the owner of the other side when `accept = false` | No |
| `arn` | ARN of the connection in the account of the requester, for IAM policies | No |

## Sandbox test

A person runs it in a sandbox account. It makes three VPCs, one in a second Region, with a `peer-sbx` tag, and removes
them. The log groups of the VPC flow logs are removed too. It does not test a second account.

```bash
cd modules/aws/network/vpc-peering
export AWS_PROFILE=<sandbox-profile>
export AWS_REGION=us-east-1
export TF_VAR_sandbox_region=us-east-1
export TF_VAR_sandbox_other_region=eu-west-1
aws sts get-caller-identity
terraform init -test-directory=tests/sandbox
terraform test -verbose -test-directory=tests/sandbox
```

## AWS references

Checked on 2026-12-23 with `hashicorp/aws` 6.75.0. AWS has not announced an end for VPC peering.

- [VPC peering basics and limits](https://docs.aws.amazon.com/vpc/latest/peering/vpc-peering-basics.html)
- [Quotas](https://docs.aws.amazon.com/vpc/latest/peering/vpc-peering-connection-quotas.html)
- [DNS resolution](https://docs.aws.amazon.com/vpc/latest/peering/vpc-peering-dns.html)
- [Security group references](https://docs.aws.amazon.com/vpc/latest/peering/vpc-peering-security-groups.html)
- [Routes](https://docs.aws.amazon.com/vpc/latest/peering/vpc-peering-routing.html)
- [VPC encryption controls](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-encryption-controls.html)
