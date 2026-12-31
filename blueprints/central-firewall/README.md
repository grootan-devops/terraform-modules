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
  spokes -.->|"copies, network/traffic-mirror"| tool[Your inspection tool in the firewall VPC]
```

## Before you use it

- **It has a high fixed price:** each zone of the firewall and each attachment by the hour, and each GB that goes through. Most projects do
  not need it: [`security-group`](../../modules/aws/network/security-group/README.md) and
  [`dns-firewall`](../../modules/aws/network/route53/dns-firewall/README.md) cost almost nothing.
- **It allows only what `main.tf` names:** port 443 between VPCs, and two domains on the internet. Everything else is dropped.
- **The copies of `mirror` cost too:** each copied network interface by the hour, also when its server is stopped, and each GB on its way
  through the hub.

## Use it

1. Copy [`main.tf`](main.tf) into the project of the network team, and add a backend for the state.
2. Change the Region, the address ranges, the VPCs in `spokes` and the list of domains. In a real project each VPC lives in the project of
   its app: that project calls [`vpc-attachment`](../../modules/aws/network/transit-gateway/vpc-attachment/README.md) itself.
3. Empty `interfaces` in `mirror` with `{}`: the example names an interface that you do not have. See below when you need copies.
4. Apply. Then test one allowed and one refused address from a server in a spoke.

## Copies for an inspection tool

The firewall sees only what goes through it. `mirror` copies **all traffic** of chosen network interfaces to a tool that reads packets, such as
one that looks for attacks. Use it while you look for a problem, or when you have such a tool.

1. Put the tool into the subnets of the output `tool_subnet_ids`, behind a Network Load Balancer with a **UDP listener on port 4789**. Without
   the listener nothing arrives, and you see no error. The tool must read VXLAN.
2. Let the load balancer and the tool take UDP 4789 from `10.0.0.0/8`, and nothing else from there.
3. Set `load_balancer_arn`, and in `interfaces` a label and the ID of each network interface. Not every type of server can be a source: see
   [the list](../../modules/aws/network/traffic-mirror/README.md#which-instances-can-be-a-source).
4. Apply. When you are done, empty `interfaces` again.

- **The copies are the real data, and AWS does not encrypt them on the way.** They stay in your private network. Decide who may reach the tool.
- They go from the hub straight to the tool, and not through the firewall.
- Each copy ends after 8400 bytes, because the hub drops bigger packets.
- Is the VPC of an app in another account? Then share the target with [`ram`](../../modules/aws/security/ram/README.md), and call
  [`traffic-mirror`](../../modules/aws/network/traffic-mirror/README.md) in the project of the app.

Nothing of this has run in AWS yet. The gate applies it with mock answers.
