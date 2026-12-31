# Network modules

Everything that lets parts of a system reach each other, and keeps the rest out. Most of it belongs to the layer `network`: it is made
first and changes seldom. Load balancers, CloudFront, WAF and DNS names belong to the layer `app`.

## Which module

| You need | Module |
| --- | --- |
| A network with public, private and isolated subnets, and a way out | [`vpc`](vpc/README.md) |
| To say who may connect to what | [`security-group`](security-group/README.md) |
| HTTPS for containers, servers or functions | [`load-balancer`](load-balancer/README.md), with [`waf`](waf/README.md) |
| A website or API that is fast everywhere | [`cloudfront`](cloudfront/README.md) with `edge_locations = "all"`, and [`waf`](waf/README.md) |
| Names, and failover between addresses | [`route53/zone`](route53/zone/README.md) |
| AWS services without the internet | `gateway_endpoints` of `vpc` for S3 and DynamoDB (free), [`vpc-endpoint`](vpc-endpoint/README.md) for the others |
| Two VPCs, or many VPCs and accounts | [`vpc-peering`](vpc-peering/README.md), or [`transit-gateway/hub`](transit-gateway/hub/README.md) and [`vpc-attachment`](transit-gateway/vpc-attachment/README.md) |
| Address ranges that never overlap | [`ipam`](ipam/README.md) |
| People in the VPC, each with a login | [`client-vpn`](client-vpn/README.md). For one app only, a [`load-balancer`](load-balancer/README.md) with login is cheaper |
| An office or data centre in the VPC | [`vpn`](vpn/README.md). For more than one VPC, end it at [`transit-gateway/hub`](transit-gateway/hub/README.md) |
| Calls between apps of many VPCs, without networks that are connected | [`vpc-lattice`](vpc-lattice/README.md) |
| To offer your service to other accounts | [`vpc-endpoint-service`](vpc-endpoint-service/README.md) |
| DNS between AWS and a data centre, for many VPCs, or with a block list | [`route53/resolver`](route53/resolver/README.md), [`route53/profile`](route53/profile/README.md), [`route53/dns-firewall`](route53/dns-firewall/README.md) |
| Fixed addresses for the whole world | [`global-accelerator`](global-accelerator/README.md) |
| To move away from a broken zone or Region | [`arc`](arc/README.md) |
| A copy of the traffic for analysis | [`traffic-mirror`](traffic-mirror/README.md) |

## How they fit together

```mermaid
flowchart LR
  ipam -->|pool_ids| vpc
  vpc -->|id| sg[security-group]
  vpc -->|subnet_ids| lb[load-balancer]
  sg -->|id| lb
  acm[security/acm] -->|arn| lb
  acm --> cf[cloudfront]
  waf -->|arn| cf
  lb -->|arn| waf
  lb -->|dns_name, zone_id| zone[route53/zone]
  lb -->|target_group_arns| apps[compute/ecs, compute/eks]
  vpc -->|subnet_ids| apps
  sg -->|id| apps
  vpc -->|subnet_ids| db[database/*]
  sg -->|id| db
```

**Order:** `vpc`, then security groups, then what lives in the subnets, then load balancers with their certificate, then WAF and names.

## What to share

- **One VPC for each environment.** Lower environments may share one, and so may preprod and prod. Never lower with higher.
- **NAT, VPN, endpoints and transit gateways have a price by the hour**, and one can serve many VPCs. See
  [what to create only once](../../../docs/aws-module-guide.md#what-to-create-only-once).
- **Let security groups name other groups**, not address ranges. Then a rule stays right when an address changes, and two environments in
  one VPC cannot reach each other.

## The same in every environment

Flow logs, private subnets for everything but load balancers, TLS policies, WAF rules and closed security groups. What differs: the number
of zones and NAT gateways, protection against deletion, how long logs are kept, and alarms.
