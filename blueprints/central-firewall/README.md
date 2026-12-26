# Central firewall blueprint

All traffic between VPCs, and from them to the internet, goes through one AWS Network Firewall in a VPC of its own. It exists **once for
each Region**, in the account of the network team, and not for each environment. There is no module for the firewall yet, so this blueprint
makes it with plain resources.

```mermaid
flowchart LR
  spokes[VPCs of the apps] -->|0.0.0.0/0| hub["network/transit-gateway/hub"]
  hub --> firewall[Firewall VPC with AWS Network Firewall]
  firewall -->|allowed| hub2[Hub, table inspection]
  hub2 -->|10.0.0.0/8| spokes2[Other VPC]
  hub2 -->|0.0.0.0/0| egress[Egress VPC with NAT] --> internet((Internet))
```

## Before you use it

- **It has a high fixed price:** each zone of the firewall and each attachment by the hour, and each GB that goes through. Most projects do
  not need it: [`security-group`](../../modules/aws/network/security-group/README.md) and
  [`dns-firewall`](../../modules/aws/network/route53/dns-firewall/README.md) cost almost nothing.
- **It allows only what `main.tf` names:** port 443 between VPCs, and two domains on the internet. Everything else is dropped.

## Use it

1. Copy [`main.tf`](main.tf) into the project of the network team, and add a backend for the state.
2. Change the Region, the address ranges, the VPCs in `spokes` and the list of domains. In a real project each VPC lives in the project of
   its app: that project calls [`vpc-attachment`](../../modules/aws/network/transit-gateway/vpc-attachment/README.md) itself.
3. Apply. Then test one allowed and one refused address from a server in a spoke.

Nothing of this has run in AWS yet. The gate applies it with mock answers.
