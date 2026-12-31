# AWS Transit Gateway Hub Module

Creates a transit gateway, the hub that connects VPCs, offices, remote users and other Regions, and **all routing inside
it**. One table in the code shows who can reach whom.

With only the required inputs you get a hub that nobody can use yet: no route tables, and a new attachment reaches
nothing.

The VPCs connect with [`network/transit-gateway/vpc-attachment`](../vpc-attachment/README.md). Sharing with other
accounts is done by [`security/ram`](../../../security/ram/README.md), never by this module.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `account` |
| Create it | One for each Region, in the account of the network team. All VPCs, offices and other Regions meet there |
| Price while idle | None for the hub. Each attachment by the hour, also of `peerings`, and with `encryption_support` each attached VPC |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `attachments[*].id` | `network/transit-gateway/vpc-attachment` `id`, `network/vpn` `attachment_ids`, `network/client-vpn` `transit_gateway_attachment_id` | What is connected, and which route table it uses |
| `peerings[*].transit_gateway_id` | `network/transit-gateway/hub` `id` | The hub of another Region |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the flow logs |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | `security/ram` `shares[*].resource_arns` |
| `id` | `network/client-vpn` `transit_gateway.id`, `network/transit-gateway/hub` `peerings[*].transit_gateway_id`, `network/transit-gateway/vpc-attachment` `transit_gateway_id`, `network/vpn` `target.transit_gateway_id` |

## Values by environment

One hub serves all environments, and `route_tables` keep them apart: one table for the lower ones, one for preprod and prod, and one for shared services. Never let the table of dev learn the ranges of prod.

## Architecture & Managed Resources

```mermaid
flowchart LR
  rts[route_tables] --> rt["aws_ec2_transit_gateway_route_table.this[name]"]
  rt -->|transit_gateway_id| hub[aws_ec2_transit_gateway.this]
  att[attachments] -->|accept, type vpc| acc["aws_ec2_transit_gateway_vpc_attachment_accepter.this[key]"]
  att -->|accept, type peering| pacc["aws_ec2_transit_gateway_peering_attachment_accepter.this[key]"]
  att -->|route_table| assoc["aws_ec2_transit_gateway_route_table_association.this[key]"]
  att -->|propagate_to| prop["aws_ec2_transit_gateway_route_table_propagation.this[key/table]"]
  assoc --> rt
  prop --> rt
  routes[routes] --> route["aws_ec2_transit_gateway_route.this[key]"] --> rt
  pls[prefix_list_routes] --> pl["aws_ec2_transit_gateway_prefix_list_reference.this[key]"] --> rt
  peerings[peerings] --> peer["aws_ec2_transit_gateway_peering_attachment.this[key]"] --> hub
  peer -->|peering_attachment_ids| other[Hub in another Region]
  hub -->|arn| ram[security/ram]
  hub -->|id| spoke[vpc-attachment] -->|id| att
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_ec2_transit_gateway.this` | Always | The options |
| `aws_ec2_transit_gateway_route_table.this["<name>"]` | One per name | `route_tables` |
| `aws_ec2_transit_gateway_vpc_attachment_accepter.this["<key>"]` | For `accept = true`, type `vpc` | `attachments` |
| `aws_ec2_transit_gateway_peering_attachment_accepter.this["<key>"]` | For `accept = true`, type `peering` | `attachments` |
| `aws_ec2_transit_gateway_route_table_association.this["<key>"]` | When `route_table` is set | `attachments` |
| `aws_ec2_transit_gateway_route_table_propagation.this["<key>/<table>"]` | One per table | `attachments[*].propagate_to` |
| `aws_ec2_transit_gateway_route.this["<key>"]` | One per entry | `routes` |
| `aws_ec2_transit_gateway_prefix_list_reference.this["<key>"]` | One per entry | `prefix_list_routes` |
| `aws_ec2_transit_gateway_peering_attachment.this["<key>"]` | One per entry | `peerings` |
| `aws_ec2_transit_gateway_metering_policy.this[0]` and `..._entry.this["<key>"]` | When asked | `metering` |
| `aws_flow_log.this[0]`, `module.log_group[0]`, `module.flow_logs_role[0]` | When asked | `flow_logs` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `module.alarms` | One alarm per threshold | `alarms` |

### Choosing inputs

| You need | Use |
| --- | --- |
| To connect a VPC of the same account | `attachments = { orders = { id = module.orders_attachment.id, route_table = "prod" } }` |
| To connect a VPC of another account | The same, with `accept = true` |
| Other accounts to connect without waiting for you | `auto_accept_shared_attachments = true`. They still reach nothing until you add them to `attachments` |
| Two networks that must reach each other | Each one has a `route_table`, and each one is in `propagate_to` of the table of the other |
| Two networks that must not reach each other | Two route tables, and no `propagate_to` between them |
| An office, over VPN | `type = "vpn"`. With BGP use `propagate_to`, without BGP use `routes` |
| Remote users | `type = "client-vpn"`, with `propagate_to`, and `cidr_blocks` on the hub |
| Another Region | `peerings`, see [below](#another-region) |
| All traffic through one firewall | See [One central firewall](#one-central-firewall) |
| To drop traffic to a network | `routes` with `blackhole = true` |
| The same list of addresses in many tables | `prefix_list_routes` |
| Security groups that name a group of another VPC | `security_group_referencing = true`, here and on both attachments |

**How an attachment works.** `route_table` is the one table that its traffic uses: where may I go? `propagate_to` are the
tables that learn its addresses: who can find me? Both directions are needed, or the answers get lost.

| Type | `accept` | `propagate_to` | Where the ID comes from |
| --- | --- | --- | --- |
| `vpc` (default) | Yes, for another account | Yes | `id` of `vpc-attachment` |
| `vpn` | No | Yes, with BGP | The module of the VPN |
| `vpn-concentrator` | No | Yes | The console, or the module that makes it |
| `client-vpn` | No. In another account, accept it in the console | Yes, AWS needs it | The module of the Client VPN |
| `direct-connect-gateway` | No | Yes | `transit_gateway_attachment_id` of the gateway association |
| `peering` | Yes, on the side that was asked | **Fails at plan**, use `routes` | `peering_attachment_ids` of the other hub |
| `network-function` | No. In another account, accept it in the console, or with `aws_networkfirewall_firewall_transit_gateway_attachment_accepter` | **Fails at plan**, use `routes` | The firewall that is connected without a VPC |

### Order of applies

**One account.** Everything in one apply: the hub, the VPCs, the attachments and the routes. Never put `depends_on`
between the hub and an attachment, because they need each other.

**Several accounts, one state for each.** This is the default, with acceptance by hand:

| Step | Account | Apply |
| --- | --- | --- |
| 0 | Management, once | `security/ram` with `enable_organization_sharing = true` |
| 1 | Network | The hub, and `security/ram` with `shares = { hub = { resource_arns = [module.hub.arn], share_with = [...] } }` |
| 2 | Owner of the VPC | `vpc-attachment` **without** `routes`. Its `id` goes to the network team |
| 3 | Network | An entry in `attachments`, with `accept = true`, `route_table` and `propagate_to` |
| 4 | Owner of the VPC | `routes` in `vpc-attachment` |

The next VPC needs only steps 2 to 4. An account outside the organization also accepts the share before step 2, with
`accept_shares` of `security/ram`.

**Several accounts, with `auto_accept_shared_attachments = true`:** steps 1, then 2 **with** `routes`, then 3 without
`accept`.

**Several accounts in one state, with one provider for each.** One apply, as in the
[complete example](examples/main.tf). The attachment needs `depends_on = [module.ram]`, because it must wait for
the share. The provider tries its routes again for up to 5 minutes, and meanwhile this module accepts the attachment. If they still
fail, apply once more.

**To take a VPC away:** 1. its owner removes `routes`, 2. you remove the entry from `attachments`, which also deletes an
accepted attachment, 3. its owner removes `vpc-attachment` from the code. The hub itself goes last: AWS refuses to delete it
while something is attached.

### Accepted attachments

**The hub decides.** An entry with `accept = true` connects the VPC or peering, and removing the entry deletes that
attachment, also when another account made it:

| You do | What happens |
| --- | --- |
| Remove an entry that has `accept = true` | Its routes and the attachment are deleted. The VPC is cut off at once |
| Set `accept` to `false`, or rename the key | The same: the attachment is deleted. To rename without this, use a `moved` block |
| Remove an entry without `accept` | Only its routing in the hub goes. The attachment stays, because another resource made it |
| Run `terraform destroy` | All accepted attachments are deleted first, then the hub |

If the other account still has the attachment in its code, its next plan creates it again, and it waits for you. Ask the
owner to remove `vpc-attachment` too.

### Another Region

Two hubs know each other through a peering. One asks, the other accepts, also inside one account. With separate states:

| Step | Hub | Apply |
| --- | --- | --- |
| 1 | Both | The hubs, each with its own `amazon_side_asn` |
| 2 | A | `peerings = { ireland = { transit_gateway_id, region, account_id } }` |
| 3 | B | In `attachments`: `{ id = "<peering_attachment_ids of A>", type = "peering", accept = true, route_table = "..." }`, and `routes` back to A |
| 4 | A | In `attachments`: `{ id = module.hub.peering_attachment_ids["ireland"], type = "peering", route_table = "..." }`, and `routes` to B |

- In one state with two providers it is one apply. Hub A then takes the ID from `accepted_attachment_ids` of hub B, so
  that it waits. See the [complete example](examples/main.tf).
- A peering has only fixed routes, on both sides. Write one short range for each Region, such as `10.64.0.0/12`.
- Do not chain peerings by accident: a route on both sides for the same range sends traffic back and forth.

### One central firewall

Off by default. All traffic between VPCs and to the internet can pass one
AWS Network Firewall in a VPC of its own. There is no module for the firewall, so the blueprint
[`central-firewall`](../../../../../blueprints/central-firewall/README.md) makes it with plain resources.

```mermaid
flowchart LR
  orders[VPC orders] -->|0.0.0.0/0| S
  billing[VPC billing] -->|0.0.0.0/0| S
  S([Route table spokes]) -->|0.0.0.0/0| fw[Firewall VPC, appliance mode]
  fw --> I([Route table inspection])
  I -->|learned addresses| orders
  I -->|learned addresses| billing
  I -->|0.0.0.0/0| egress[Egress VPC with NAT]
  egress -->|answers| S
```

```hcl
route_tables = ["spokes", "inspection"]

attachments = {
  orders   = { id = module.orders_attachment.id, route_table = "spokes", propagate_to = ["inspection"] }
  billing  = { id = module.billing_attachment.id, route_table = "spokes", propagate_to = ["inspection"] }
  egress   = { id = module.egress_attachment.id, route_table = "spokes" }
  firewall = { id = module.firewall_attachment.id, route_table = "inspection" }
}

routes = {
  all-to-firewall = { route_table = "spokes", cidr_block = "0.0.0.0/0", attachment = "firewall" }
  to-internet     = { route_table = "inspection", cidr_block = "0.0.0.0/0", attachment = "egress" }
}
```

1. **The spokes know only the firewall.** They are never in `propagate_to` of `spokes`, or they would go around it.
2. **The firewall knows the spokes.** AWS also needs these learned routes to keep traffic in its own zone.
3. **`appliance_mode = true`** on the attachment of the firewall VPC, and on no other. Without it the answer can come back
   through another zone, and the firewall drops it.
4. **In the firewall VPC**, the subnets of the hub send everything to the firewall endpoint of the same zone, so they need
   one route table for each zone. The subnets of the firewall send everything back to the hub.
5. **In the egress VPC**, the public subnets send the addresses of the spokes back to the hub.
6. **The firewall drops what no rule allows.** Set `policy.home_net_cidrs` to all your networks. The default is only the
   range of the firewall VPC.
7. Connect the firewall VPC to **one** hub only. With several, AWS does not keep a connection in one zone.

`security_group_referencing` does not work through the firewall. To add the firewall later: first build its VPC and add
the entry `firewall`, then move the spokes. Every move cuts their connections for a moment.

AWS can also connect a Network Firewall without a VPC. If you have one, add it here with `type = "network-function"`.

### Options that exclude each other

These fail at plan, with a message:

| Option | Not together with |
| --- | --- |
| `encryption_support` | `security_group_referencing`, `peerings`, and attachments of the types `peering`, `client-vpn`, `vpn-concentrator` and `network-function` ([AWS](https://docs.aws.amazon.com/vpc/latest/tgw/tgw-encryption-support.html)) |
| Type `client-vpn` | An empty `cidr_blocks` |
| `propagate_to` | The types `peering` and `network-function` |
| `accept` | Every type except `vpc` and `peering` |
| A route with `attachment` | `blackhole = true` |
| `flow_logs.role` | `flow_logs.managed_policy_arns` and `permissions_boundary_arn` |

AWS also has rules that the module cannot see: `encryption_support` and `security_group_referencing` do not work with
subnets in the zone `use1-az3`.

### Who pays for the traffic

By default the owner of the attachment that sends. `metering` changes this. The lowest `number` that matches wins, and
what no rule matches stays with the sender.

| `charge` | Who pays |
| --- | --- |
| `source-attachment-owner` | The sender |
| `destination-attachment-owner` | The receiver |
| `transit-gateway-owner` | The account of the hub |

- A rule can look at the type or the key of an attachment, the range, the ports and the protocol, on both sides. Every
  field that is set must match.
- `middlebox_attachments` are the attachments of firewalls. Their traffic is then charged by the rules too.
- It never changes who pays for the hour of an attachment. AWS needs up to two hours to apply a change.
- Prices and taxes can differ between accounts. Ask the people who own the bills first.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call with `providers = { aws = aws.<alias> }`. It belongs to the network account, or to the only account |
| Use it from another account | Share `arn` with `security/ram`. The other account uses `vpc-attachment`, and you add the ID to `attachments` with `accept = true` |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. One hub in each Region is enough |
| Copy it to other Regions | Not supported by AWS. Connect two hubs with `peerings` |

### Not covered

| Left out | Reason |
| --- | --- |
| Multicast | Rarely needed. It can only be switched on when the hub is created |
| Connect (GRE tunnels to SD-WAN devices) | No known project, and GRE does not encrypt |
| Policy tables (routing by port or protocol) | A second way to route, instead of the route tables |
| `dynamic_routing` of a peering | AWS says that a peering takes only static routes |
| Default route tables | Always off, so that a new attachment reaches nothing by accident |
| Flow logs to S3 or Firehose (`destination_options`, `deliver_cross_account_role`), or for one attachment | Use `aws_flow_log` with the `id` of the hub |
| Your own format of the flow logs (`log_format`) | The default format already has every field up to version 6 |
| `vpc_id`, `subnet_id`, `eni_id`, `regional_nat_gateway_id`, `traffic_type` of the flow logs | For flow logs of a VPC. See `network/vpc` |
| `tag_field_specification` | It adds tags of servers and network interfaces to the logs of a VPC. It needs an own format |
| `replace_existing_association` | It takes an attachment out of another route table without asking. Here no attachment has a table by default |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-23.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| 1:1 NAT for overlapping addresses | Console. Not together with appliance mode | Better give every VPC its own range |
| Multipath resilience of a peering | Console, on both sides. Some Regions only, charged by GB | |
| SSE Connect attachments | Console | |
| Network function attachment for a Gateway Load Balancer | Console, then add it to `attachments` | |
| Accepting a Client VPN attachment of another account | Console | |

## Security & Compliance Guardrails

- **Nothing is connected by itself.** Attachments of other accounts wait for you, and an accepted one still has no route
  table (Security Hub control EC2.23).
- **The spokes cannot change the hub.** All routing is in this module, in the network account.
- **The network team can cut off a VPC** by removing its entry. See [Accepted attachments](#accepted-attachments).
- Everybody in a route table can reach everything that is propagated to it. The security groups of the VPCs are the second
  lock.
- The role of the flow logs can write only to its own log group. Only the flow log service can use it, for flow logs of
  this account and Region. It may list the names of all log groups, because `logs:DescribeLogGroups` cannot be limited.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS. A hub with attachments cannot be deleted. |
| Backup | Not supported by AWS. The code is the backup. |
| KMS encryption | The hub stores nothing. The log group of `flow_logs` uses your key, or `encryption = "aws_key"`. |
| Encryption in transit | A peering between Regions is always encrypted by AWS. Between VPCs, `encryption_support` guarantees it, off by default, for VPCs with VPC Encryption Control in enforce mode. |
| Logs | `flow_logs`, off by default because of the price: the VPC flow logs already show most of the traffic. 3 days when on. |
| Alarms | `alarms`, off by default. See [below](#alarms). |
| Alerts | Not offered. Transit gateway events come only from AWS Network Manager, which this module does not use. |
| IAM | One role, only for the flow logs, with `managed_policy_arns` and `permissions_boundary_arn`, or your own `role`. |
| Public access | None. |
| High availability | The hub is Regional and managed by AWS. Each VPC attaches in two zones or more. A second Region is a second hub. |
| Secrets | None. |
| Cost | A price for each attachment and hour, and for each GB. See [Cost](#cost). |

### Alarms

Each alarm exists only with an entry in `thresholds`, because only you know what is normal. Every value is a sum over 5
minutes for the whole hub, and the alarm fires when it is above the threshold three times in a row.

| Key | Metric (`AWS/TransitGateway`) | What to do |
| --- | --- | --- |
| `packets_dropped_no_route` | `PacketDropCountNoRoute` | Look for a missing route, propagation or `route_table` |
| `packets_dropped_blackhole` | `PacketDropCountBlackhole` | Look for a route to a deleted attachment, or for somebody who uses a blocked network |
| `packets_dropped_ttl_expired` | `PacketDropCountTTLExpired` | Look for two tables that send traffic back and forth |
| `bytes_in` | `BytesIn` | Look for the attachment that costs money |

Watch the metrics for a week, then choose the values. A few drops are normal, for example from port scans. The topic and
its key must allow `cloudwatch.amazonaws.com`, as in the complete example.

### Encryption key for the flow logs

The key policy must allow CloudWatch Logs, `logs.<region>.amazonaws.com`, to use the key: `kms:Encrypt`, `kms:Decrypt`,
`kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext` and `kms:DescribeKey`. The
condition is `kms:EncryptionContext:aws:logs:arn` with the ARN of the log group
`/aws/transit-gateway/<application>-<environment>-<name>/flow-logs`. The complete example has it. The key must be in the
same account and Region. Changing `encryption` or the key replaces nothing.

### Cost

| What | Who pays | Note |
| --- | --- | --- |
| The hub itself, route tables, routes | Nobody | Free |
| Each attachment, by the hour | VPC: its owner. VPN and peering: the owner of the hub. Each side pays for a peering | From acceptance until it is deleted, also without traffic |
| Each GB that enters the hub | The sender, unless `metering` says something else | Not for traffic that comes over a peering. A central firewall doubles it: the traffic enters twice |
| `encryption_support` | The owner of each VPC | Each attached VPC by the hour, also one without `encryption_control` |
| Traffic to another Region | The sender | The normal price between Regions |
| Flow logs | The owner of the hub | By GB of logs |

[Prices](https://aws.amazon.com/transit-gateway/pricing/).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of the resources or arguments was deprecated in the provider docs, and Transit Gateway was on
none of the AWS maintenance, sunset or shutdown lists.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

The network account with a hub in two Regions, a VPC of its own, and a VPC of another account.

1. The hub in Frankfurt has the tables `prod`, `shared` and `offices`.
2. The VPC `shared` is in the same account, so nobody has to accept it. The VPC `orders` is in the account `444455556666`: the hub is
   shared with it, and accepts its attachment.
3. The office `berlin` and the remote users `staff` come from their own modules. Here they have placeholder IDs.
4. The hub in Frankfurt asks the hub in Ireland for a peering, and Ireland accepts it.
5. Flow logs, alarms and metering are on.

`encryption_support` stays off here, because it excludes `peerings`, `client-vpn` and `security_group_referencing`.
Sharing inside the organization must be on: step 0 [above](#order-of-applies).

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `description` | Description of the hub. Null uses the name. | `string` | `null` | No |
| `amazon_side_asn` | BGP number of the AWS side: 64512 to 65534, or 4200000000 to 4294967294. **Give each hub its own.** Cannot change while a VPN, Direct Connect or Client VPN is attached. | `number` | `64512` | No |
| `auto_accept_shared_attachments` | Accept attachments of other accounts without you. Gives no access by itself. | `bool` | `false` | No |
| `dns_support` | Public DNS names of instances in other VPCs resolve to private addresses. | `bool` | `true` | No |
| `vpn_ecmp_support` | Spread traffic over several VPN tunnels with the same routes. Needs BGP. | `bool` | `true` | No |
| `security_group_referencing` | Inbound rules can name a security group of another VPC on this hub. | `bool` | `false` | No |
| `encryption_support` | Guarantee encryption between VPCs in enforce mode. Paid by the hour for each attached VPC. | `bool` | `false` | No |
| `cidr_blocks` | Ranges of the hub itself, at most 5, IPv4 `/24` or larger, IPv6 `/64` or larger. For Client VPN and private VPN. | `set(string)` | `[]` | No |
| `route_tables` | Names of the route tables. | `set(string)` | `[]` | No |
| `attachments` | Label to `{ id, type = "vpc", accept = false, route_table = null, propagate_to = [] }`. | `map(object({...}))` | `{}` | No |
| `peerings` | Label to `{ transit_gateway_id, region, account_id = null }`. Null is this account. | `map(object({...}))` | `{}` | No |
| `routes` | Label to `{ route_table, cidr_block, attachment = null, blackhole = false }`. IPv4 or IPv6. | `map(object({...}))` | `{}` | No |
| `prefix_list_routes` | Label to `{ route_table, prefix_list_id, attachment = null, blackhole = false }`. | `map(object({...}))` | `{}` | No |
| `metering` | `{ create = false, middlebox_attachments = [], rules = {} }`. A rule is `{ number, charge, source_type, source_attachment, source_cidr_block, source_ports, destination_type, destination_attachment, destination_cidr_block, destination_ports, protocol }`; only `number` and `charge` are required. | `object({...})` | `{}` | No |
| `flow_logs` | `{ create = false, retention_in_days = 3, role = null, managed_policy_arns = [], permissions_boundary_arn = null }`. `role` is `{ arn }`. | `object({...})` | `{}` | No |
| `encryption` | Log group of the flow logs: `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key. Needed exactly when `flow_logs.create` is true and `encryption` is `customer_key`. | `string` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the hub. Used by `transit_gateway_id` of `vpc-attachment`, and by the VPN modules. | No |
| `arn` | ARN of the hub. Used by `shares[*].resource_arns` of `security/ram`. | No |
| `asn` | BGP number of the AWS side. | No |
| `route_table_ids` | Name to ID of each route table. | No |
| `peering_attachment_ids` | Label to ID of each peering that this hub asked for. Used by `attachments` of the other hub. | No |
| `accepted_attachment_ids` | Label to ID of each attachment that this hub accepted, once it is ready. Used by `attachments` of the hub that asked. Only entries with `accept = true`. | No |
| `alarm_arns` | Key to ARN of each alarm. Used by a composite alarm. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| An option of the hub | In place, without an interruption |
| `encryption_support` | In place. AWS cannot create a hub with it, so the provider switches it on right after. Takes up to 14 days |
| `amazon_side_asn` | In place, but AWS refuses it while something with BGP is attached |
| `route_table` of an attachment | Replaces the association. The network is cut off for a moment |
| A name in `route_tables` | Replaces the table, its associations and its routes |
| A label of `routes` or `prefix_list_routes` | Replaces the route. Can fail when AWS still has the old one: apply again |
| A label of `attachments` | See [Accepted attachments](#accepted-attachments) |
| Any field or the label of a peering | Replaces the peering. The other hub must accept again |
| A rule of `metering` | Replaces the rule |
| `application`, `environment`, `name` | Renames in place. Replaces the flow log, its log group and its role: the old logs are gone |

Keys of `attachments` must be fixed text. The IDs can come from the same apply.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| Two networks do not reach each other | One direction is missing, or a VPC has no route to the hub | Check `route_table` and `propagate_to` of both, then the routes in both VPCs, then the security groups |
| `IncorrectState` when accepting | The attachment is already accepted, or it is in this account | Remove `accept` |
| `InvalidTransitGatewayAttachmentID.NotFound` | The owner deleted the attachment | Remove the entry |
| The hub cannot be deleted | Something is still attached | Its owner removes it first. After a Client VPN it can take hours |
| A VPC is attached, but its addresses are missing in a table | Its range is the same as, or overlaps with, another VPC | Give it another range |
| `terraform plan` shows a cycle | `depends_on` between the hub and an attachment | Remove it |

### Quotas

[AWS defaults](https://docs.aws.amazon.com/vpc/latest/tgw/transit-gateway-quotas.html): 5 hubs for each account and Region, 20
route tables, 5,000 attachments and 50 peerings for each hub. All of them can be raised. 10,000 routes for each hub: ask your AWS
contact. 5 `cidr_blocks` and 50 metering rules cannot be raised.

### Sandbox test

`tests/sandbox` creates two hubs, a VPC, a peering between the hubs, flow logs, an alarm and metering rules. It then empties
`attachments` and checks that the attachment of the VPC is still there, and that the accepted peering is gone. How to run it:
[module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- The Region must have the zones `a` and `b` for your account.
- It needs one account, so it does not test an attachment of another account.
- Nothing stays behind.

## AWS References

- How it works: <https://docs.aws.amazon.com/vpc/latest/tgw/how-transit-gateways-work.html>
- Best practices: <https://docs.aws.amazon.com/vpc/latest/tgw/tgw-best-design-practices.html>
- Peering: <https://docs.aws.amazon.com/vpc/latest/tgw/tgw-peering.html>
- Appliance mode: <https://docs.aws.amazon.com/vpc/latest/tgw/tgw-vpc-attachments.html>
- Network Firewall with several zones: <https://docs.aws.amazon.com/network-firewall/latest/developerguide/vpc-config-tgw-multi-az.html>
- Encryption support: <https://docs.aws.amazon.com/vpc/latest/tgw/tgw-encryption-support.html>
- Who pays: <https://docs.aws.amazon.com/vpc/latest/tgw/metering-policy.html>
- Flow logs: <https://docs.aws.amazon.com/vpc/latest/tgw/tgw-flow-logs.html>
- Metrics: <https://docs.aws.amazon.com/vpc/latest/tgw/transit-gateway-cloudwatch-metrics.html>
