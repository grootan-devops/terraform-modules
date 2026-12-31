# AWS Site-to-Site VPN Module

Connects offices and data centres to AWS over encrypted tunnels. One call is one place where the VPN ends in AWS, with a map
of connections, so ten offices need one call. Each connection has two tunnels.

With only the required inputs you get one connection for each entry, with BGP, and with IKEv2 and AES-GCM only. The
pre-shared keys come from a secret that you own. The module takes only its ARN, creates no secret, and no key gets into the
Terraform state.

**Each connection is created by a small CloudFormation stack.** The Terraform resource for a VPN can take a key only as plain
text and saves it in the state. CloudFormation reads the key from your secret by itself.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `network` |
| Create it | One for each place where the VPN ends in AWS, with all offices in it |
| Price while idle | Each connection by the hour, with the public IPv4 addresses of its tunnels. More for a transit gateway attachment, `vpn_concentrator`, `bandwidth = "large"` and `acceleration` |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `target.vpc_id` | `network/vpc` `id` | For a single VPC |
| `target.transit_gateway_id` | `network/transit-gateway/hub` `id` | For many VPCs, and for `bandwidth = "large"` |
| `connections[*].preshared_key_secret.arn` | `security/secrets-manager` `arn` | The keys of the two tunnels. You write the value |
| `routes.route_table_ids` | `network/vpc` `route_table_ids` | Subnets that reach the office |
| `connections[*].certificate_arn` | `security/acm` `arn` | A private certificate in place of the two keys |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the tunnel logs |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a tunnel that is down or replaced |

## Used by

| Output | Goes to |
| --- | --- |
| `attachment_ids` | `network/transit-gateway/hub` `attachments[*].id` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `tunnel_logs.create` | `true` | `true` | `true` | `true` |
| `tunnel_logs.retention_in_days` | `3` | `14` | `30` | `90` |

One VPN at the hub serves all environments. The algorithms and keys are the same everywhere.

## Architecture & Managed Resources

```mermaid
flowchart LR
  conn[connections] --> cgw["aws_customer_gateway.this[label]"]
  cgw -->|CustomerGatewayId| vpn["aws_cloudformation_stack.this[label]: one VPN connection"]
  secret[Your secret with both keys] -->|preshared_key_secret| vpn
  vpn -->|transit_gateway| tgw[Transit gateway]
  vpn -->|virtual_private_gateway| vgw["aws_vpn_gateway.this[0]"]
  vgw --> vpc[Your VPC]
  vgw -->|routes| rt[Route tables of the VPC]
  vpn -->|vpn_concentrator| conc["aws_vpn_concentrator.this[0]"]
  conc --> tgw
  vpn -->|cloud_wan| wan["aws_networkmanager_site_to_site_vpn_attachment.this[label]"]
  vpn -->|attachment_ids| hub[network/transit-gateway/hub]
  conc -->|concentrator_attachment_id| hub
  vpn -->|tunnel_logs| logs["module.log_group[tunnel, bgp]"]
  vpn -->|alarms| alarm[module.alarms]
  vpn -->|alerts| rule["aws_cloudwatch_event_rule.alert[label]"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_cloudformation_stack.this["<label>"]` | One per entry, with one `AWS::EC2::VPNConnection` | `connections`, `target`, `tunnel_logs` |
| `aws_customer_gateway.this["<label>"]` | One per entry. It only describes the device of the office | `connections[*].ip_address`, `.bgp_asn`, `.certificate_arn` |
| `terraform_data.replace_connection`, `.connection`, `.transit_gateway` | Not in AWS. They keep the IDs stable and make a replacement visible, see [Lifecycle](#lifecycle-and-recreation) | `connections`, `target` |
| `aws_vpn_gateway.this[0]`, `aws_vpn_gateway_attachment.this[0]` | With `virtual_private_gateway` | `target` |
| `aws_vpn_connection_route.this["<label>/<range>"]` | One per range | `connections[*].static_routes` |
| `aws_vpn_gateway_route_propagation.this["<table>"]` | One per route table | `routes`, without `destination_cidr_blocks` |
| `aws_route.this["<table>/<range>"]` | One per table and range | `routes`, with `destination_cidr_blocks` |
| `aws_vpn_concentrator.this[0]` | With `vpn_concentrator` | `target` |
| `aws_networkmanager_site_to_site_vpn_attachment.this["<label>"]` | With `cloud_wan` | `target`, `connections[*].tags` |
| `aws_ec2_tag.attachment_name["<label>"]` | One per attachment to a transit gateway, which AWS creates without a name | `target` |
| `module.log_group["tunnel"]`, `["bgp"]` | When asked | `tunnel_logs` |
| `module.alarms` | When asked | `alarms` |
| `aws_cloudwatch_event_rule.alert["<label>"]` and its target | One per entry | `alerts` |

Names have the service in them, so that two modules with the same base name do not collide:

| What | Name |
| --- | --- |
| Connection, customer gateway, attachment | `<application>-<environment>-<name>-<label>` |
| Stack | `<application>-<environment>-<name>-vpn-<label>` |
| Alarm | `<application>-<environment>-<name>-vpn-<alarm key>` |
| Alert | `<application>-<environment>-<name>-vpn-<label>`, at most 64 characters |

A stack takes only letters, digits and `-`, and 128 characters. Any other name gets `vpn-` in front, `-` for the other
characters, and a short hash.

### Choosing the target

| `target.type` | Use it for | Fields | Limits |
| --- | --- | --- | --- |
| `virtual_private_gateway` | One VPC and a few offices. No hub needed | `vpc_id`, `amazon_side_asn` (64512) | No IPv6, no large tunnels, no acceleration. One gateway for each VPC, so **all offices of a VPC go into one call** |
| `transit_gateway` | Many VPCs behind one hub | `transit_gateway_id` | None of the above |
| `vpn_concentrator` | 25 or more small sites | `transit_gateway_id` | BGP only, 100 Mbps for each site, 5 Gbps together. No `direct_connect`. Every device needs its own address |
| `cloud_wan` | A company network over several Regions | `core_network_id` | BGP only. No acceleration, no `direct_connect` |

### Choosing inputs

| You need | Use |
| --- | --- |
| An office with a modern device | `ip_address`, `bgp_asn` and `preshared_key_secret` |
| A device without BGP | `routing = "static"`. The ranges of the office go into `static_routes` with a virtual private gateway, and into `routes` of the hub with a transit gateway |
| A device that cannot do the secure settings | `tunnel_options`, see [Old devices](#old-devices) |
| A device that takes only one pair of networks (policy based) | `office_cidr_block` and `aws_cidr_block` |
| A certificate instead of keys | `certificate_arn`. The address can then be left out |
| Two devices in one office | Two entries |
| AWS starts the tunnel, not the device | `startup_action = "start"` and `dpd_timeout_action = "restart"` |
| More than 1.25 Gbps for each tunnel | `bandwidth = "large"`, up to 5 Gbps |
| An office far away with a bad internet line | `acceleration = true` |
| Encryption on a Direct Connect line, without the internet | `direct_connect`, see [below](#private-vpn-over-direct-connect) |
| To choose when AWS updates a tunnel | `maintenance_control = true` and an entry in `alerts` |

Every field of a connection:

| Field of `connections` | Default | Meaning |
| --- | --- | --- |
| `ip_address` | `null` | Fixed IPv4 address of the device. Behind NAT, the address of the NAT device |
| `bgp_asn` | `null` | BGP number of the device, 1 to 4294967295. Needed with `bgp`. Numbers above 2147483647 use `bgp_asn_extended` by themselves |
| `preshared_key_secret` | `null` | `{ arn, version_id = null, tunnel1_key = "tunnel1", tunnel2_key = "tunnel2" }`: your secret, see [Pre-shared keys](#pre-shared-keys) |
| `certificate_arn` | `null` | Private certificate in ACM. Each connection needs **exactly one** of these two |
| `routing` | `bgp` | `bgp` or `static` |
| `static_routes` | `[]` | Ranges of the office, only with `static` on a virtual private gateway |
| `office_cidr_block`, `aws_cidr_block` | `null` | Which networks may use the tunnel. `null` is every network |
| `ip_version` | `ipv4` | What travels inside the tunnel, `ipv4` or `ipv6`. For both, use two entries |
| `bandwidth` | `standard` | `standard` or `large` |
| `acceleration` | `false` | Way over AWS Global Accelerator |
| `direct_connect` | `null` | `{ attachment_id }` for a private VPN |
| `tunnel_inside_cidr_blocks` | `null` | Two `/30` ranges in `169.254.0.0/16`, one for each tunnel. `null` lets AWS choose |
| `tunnel_inside_ipv6_cidr_blocks` | `null` | Two `/126` ranges in `fd00::/8`, only with `ipv6` |
| `tunnel_options` | `{}` | For both tunnels, see [below](#old-devices) |
| `tags` | `{}` | Tags of this connection. Cloud WAN uses them to choose the segment |

### Set up the office

1. Create the secret with both keys, see [below](#pre-shared-keys). Then apply. A connection to Cloud WAN gets its addresses
   only after the core network has accepted it.
2. In the VPC console, choose the connection and "Download configuration", with the model of the device and **IKEv2**. The file
   has the outside and inside addresses, the BGP number of AWS, and the key of each tunnel. Treat it like a password.
3. Enter **both** tunnels in the device. **Take each key from this file, next to the address of its tunnel:** AWS does not promise
   that `tunnel1` of your secret is "Tunnel 1" in the console.
4. Turn on `alarms` when both tunnels are up.

### Routes

| Target | Routes from the VPC to the office | Routes from the office to the VPC |
| --- | --- | --- |
| `virtual_private_gateway` | `routes`. Without `destination_cidr_blocks`, the tables learn what the VPN knows, from BGP and from `static_routes`. With it, they get exactly these ranges | AWS announces the range of the VPC by BGP. With `static`, enter it in the device |
| `transit_gateway`, `vpn_concentrator` | `routes` of `network/transit-gateway/vpc-attachment`, and `attachments` of the hub | `attachments` of the hub |
| `cloud_wan` | The policy of the core network | The policy of the core network |

- **A VPN on a hub reaches nothing until the hub has it in `attachments`** with a `route_table` and `propagate_to`. Pass
  `attachment_ids` with `type = "vpn"`, or `concentrator_attachment_id` with `type = "vpn-concentrator"`, once for all sites.
- A static connection on a hub cannot propagate. Write its ranges in `routes` of the hub.
- A learned route disappears when the tunnels are down, and the traffic then takes the next route, maybe to the internet. A
  fixed route stays, and the traffic is dropped.
- A virtual private gateway sends traffic only to ranges that it knows from BGP or `static_routes`, also with a fixed route.
- Set no `propagating_vgws` on the same route table elsewhere.

### Pre-shared keys

You own the secret. It is JSON with two keys, one for each tunnel:

```json
{ "tunnel1": "<key of tunnel 1>", "tunnel2": "<key of tunnel 2>" }
```

| Rule | Value |
| --- | --- |
| Length of a key | 8 to 64 characters. Take 32 or more, random, and another key for each tunnel and office |
| Characters | Letters, digits, `.` and `_` |
| First character | Not `0` |
| Other names in the JSON | `tunnel1_key` and `tunnel2_key` are the **names**, never the keys themselves. So one secret can have the keys of many offices |

#### How a person creates it

1. Secrets Manager console, the **same Region** as the VPN: "Store a new secret", "Other type of secret".
2. Add the two rows `tunnel1` and `tunnel2` with the keys. A password manager can make them.
3. Choose your KMS key, give it a name, no rotation.
4. Copy the ARN into `arn`. The version ID is in the tab "Versions". Copy it into `version_id`.

Or create the empty secret with `security/secrets-manager`, and store the value in it by hand. That module never takes the value.
An empty secret is not enough: the apply fails until it has both keys.

#### Where the key is

| Place | Has the key? |
| --- | --- |
| Terraform state and plan | No. Only the text `{{resolve:secretsmanager:<ARN>:SecretString:tunnel1::<version>}}` |
| CloudFormation | No. The template has the same text. AWS says that its logs do not keep the value |
| Your secret | Yes, encrypted with your key |
| **The VPN service of AWS** | **Yes, a copy.** The tunnel needs it. AWS calls it storage "Standard" |

**Who can read the copy in the VPN service:** everybody in this account with `ec2:DescribeVpnConnections` or
`ec2:GetVpnConnectionDeviceSampleConfiguration`. AWS cannot limit the first one to single connections, and the AWS policy
`ReadOnlyAccess` has both. Take these two actions away from people who must not know the keys, or use `certificate_arn`. AWS can hide
the copy only when it makes a secret of its own (`s2svpn!`), which this module never does. For the same reason, never use the
data source `aws_vpn_connection` on these connections: it would put the keys into the state.

#### What the role that runs Terraform needs

| Permission | On |
| --- | --- |
| `secretsmanager:GetSecretValue` | This secret only |
| `kms:Decrypt` | The KMS key of the secret |
| `cloudformation:CreateStack`, `UpdateStack`, `DeleteStack`, `DescribeStacks`, `DescribeStackEvents`, `GetTemplate`, `SetStackPolicy`, `TagResource` | The stacks of this module |
| `ec2:CreateVpnConnection`, `ModifyVpnConnection`, `ModifyVpnConnectionOptions`, `ModifyVpnTunnelOptions`, `DeleteVpnConnection`, `DescribeVpnConnections`, `CreateTags`, `DeleteTags`, `DescribeTransitGatewayAttachments` | The connections |

CloudFormation works with the rights of this role. The other resources of the module need their usual permissions.

#### A new key

| You do | What happens |
| --- | --- |
| New version of the secret, and its ID in `version_id` | The plan shows it, and the apply changes the tunnels. The connection keeps its addresses. **Each tunnel is down until the device has the new key too** |
| New version of the secret, without `version_id` | **Nothing now.** The VPN keeps the old key. The next change of this connection, even a tag, takes the new key without a word in the plan |
| To change only one tunnel at a time | Change only one key in the new version, set up the device, then do the other one |

**So always set `version_id`.** Without it you also do not see which key is in use.

#### When an apply fails

- CloudFormation goes back to the settings from before. With `version_id` it takes the old version of the secret again. Without it,
  it takes the current one, which can be the new key.
- So keep the old version until the new key works. Secrets Manager keeps the last one as `AWSPREVIOUS`.
- A wrong key, such as one that starts with `0`, or a missing name in the JSON fails at apply, not at plan. Terraform never sees
  the key and cannot check it.
- A first apply that fails leaves an empty stack. The next apply replaces it.
- A stack in the state `UPDATE_ROLLBACK_FAILED` takes no change until you choose "Continue update rollback" in the CloudFormation
  console.

**A secret in another account** works with its full ARN. It needs a KMS key of your own, because `aws/secretsmanager` does not work
across accounts, a policy on the secret with `secretsmanager:GetSecretValue`, and one on the key with `kms:Decrypt`, both for the
role that runs Terraform. AWS does not say if a secret in another Region works, so use one in the same Region.

### Certificates

- The certificate comes from AWS Private CA, from a **subordinate** CA, and is in ACM. A public certificate does not work.
- The first one makes AWS create the role `AWSServiceRoleForVPCS2SVPN`.
- Renewing needs no change here: any certificate of the same CA chain works.
- Another `certificate_arn` gives the customer gateway a new device name, because AWS otherwise returns the old one.

### Old devices

AWS itself allows much weaker settings when you leave them out. The module always sends its own list for both phases and
both tunnels:

| Field of `tunnel_options` | Default | Also allowed | Weak |
| --- | --- | --- | --- |
| `ike_versions` | `ikev2` | | **`ikev1`** |
| `encryption_algorithms` | `AES256-GCM-16` | `AES128-GCM-16`, `AES256`, `AES128` | None of them |
| `integrity_algorithms` | `SHA2-256`, `SHA2-384`, `SHA2-512` | | **`SHA1`** |
| `dh_groups` | 19, 20, 21 | 14, 15, 16, 17, 18 | **2, 22, 23, 24** |

- **Weak means:** use it only for a device that cannot do better, and replace the device. `ikev1` has known holes in its key
  exchange. Group 2 can be broken by somebody with enough money, also later from recorded traffic. Group 22 must not be used at
  all ([RFC 8247](https://www.rfc-editor.org/rfc/rfc8247#section-2.4)).
- **A list with a strong and a weak entry is as weak as the weak one**: the device chooses. Remove the weak entry when the
  office has a new device.
- Try in this order: add group 14, then `AES256`, then `ikev1`, and only last `SHA1` and group 2.
- Group 5 is weak and works only in phase 2. The module does not offer it.

| Field of `tunnel_options` | Default | Allowed |
| --- | --- | --- |
| `phase1_lifetime_seconds` | 28800 | 900 to 28800 |
| `phase2_lifetime_seconds` | 3600 | 900 to 3600, less than phase 1 |
| `rekey_margin_seconds` | 270 | 60 to half of phase 2 |
| `replay_window_size` | 1024 | 64 to 2048 |
| `startup_action` | `add`: the device starts the tunnel | `start`: AWS does. Only with `ikev2` alone and an `ip_address` |
| `dpd_timeout_action` | `clear`: ends the session when the device is silent | `restart`, `none` |
| `dpd_timeout_seconds` | 30 | 30 or more |
| `maintenance_control` | `false` | `true`: AWS waits for you before it updates a tunnel, until its deadline. Urgent updates come anyway |

Both tunnels always have the same options, apart from their keys and inside ranges.

### Private VPN over Direct Connect

- The hub needs `cidr_blocks`, and this range must be in the allowed prefixes of the Direct Connect gateway. AWS takes the
  addresses of the tunnels from it.
- `direct_connect.attachment_id` is the attachment of the Direct Connect gateway to the hub, from the data source
  `aws_ec2_transit_gateway_dx_gateway_attachment`.
- `ip_address` is the private address of the device, from `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16` or `100.64.0.0/10`.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }`. **The VPN must be in the account that owns the transit gateway or the core network.** Sharing with RAM does not help |
| Use it from another account | Through the hub: share the hub with `security/ram`, and the other accounts attach their VPCs. A virtual private gateway serves only its own VPC |
| Create it in another Region | Pass a provider of that Region. The transit gateway or VPC must be there too |
| Copy it to other Regions | Not supported by AWS. For a second way in, make a second call in the other Region and set up the device for both |

### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0 and of `AWS::EC2::VPNConnection` (2026-12-23), and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_customer_gateway` | `ip_address`, `certificate_arn` | The same fields of `connections` |
| | `bgp_asn`, `bgp_asn_extended` | `connections[*].bgp_asn`. 65000 when a static connection has none |
| | `device_name` | The name of the connection, so that two connections to one address do not share a customer gateway |
| `AWS::EC2::VPNConnection` | `VpnGatewayId`, `TransitGatewayId`, `VpnConcentratorId` | `target`. None of them with Cloud WAN |
| | `StaticRoutesOnly` | `routing` |
| | `TunnelBandwidth`, `EnableAcceleration`, `TunnelInsideIpVersion` | `bandwidth`, `acceleration`, `ip_version` |
| | `LocalIpv4NetworkCidr`, `LocalIpv6NetworkCidr` | `office_cidr_block` |
| | `RemoteIpv4NetworkCidr`, `RemoteIpv6NetworkCidr` | `aws_cidr_block` |
| | `OutsideIpAddressType`, `TransportTransitGatewayAttachmentId` | `direct_connect` |
| | `PreSharedKey` | `preshared_key_secret`, always as a reference |
| | `PreSharedKeyStorage` | Not an input: `SecretsManager` would let AWS make a secret |
| | `TunnelInsideCidr`, `TunnelInsideIpv6Cidr` | `tunnel_inside_cidr_blocks`, `tunnel_inside_ipv6_cidr_blocks` |
| | `LogOptions` | `tunnel_logs`. The format is always JSON |
| | `RekeyFuzzPercentage` | Not an input: the AWS default of 100 is fine |
| | `Phase1AdditionalKeyExchanges`, `Phase2AdditionalKeyExchanges`, groups 35 to 37 | Not an input: AWS does not describe the format yet |
| | All other tunnel options | `tunnel_options` |
| `aws_cloudformation_stack` | `template_body`, `policy_body` | Written by the module. The policy forbids CloudFormation to replace a connection |
| | `tags` | The same tags as the connection |
| | `iam_role_arn` | Not an input: CloudFormation uses the role that runs Terraform |
| | `template_url`, `policy_url` | Not used: both texts are written by the module and small |
| | `parameters`, `capabilities` | Not used: the template has no parameters and makes no roles |
| | `on_failure`, `disable_rollback` | Not used: CloudFormation removes a connection that it could not make |
| | `timeout_in_minutes` | Not used: Terraform waits up to 60 minutes |
| | `notification_arns` | Not used: Terraform shows the errors of a stack. For messages about tunnels use `alerts` |
| `aws_route` | `route_table_id`, `destination_cidr_block` | `routes.route_table_ids`, `routes.destination_cidr_blocks` |
| | `gateway_id` | Always the virtual private gateway of this call |
| | `destination_prefix_list_id` | Not an input: write the ranges into `routes.destination_cidr_blocks` |
| | `destination_ipv6_cidr_block` | Not used: a virtual private gateway has no IPv6 |
| | `carrier_gateway_id`, `core_network_arn`, `egress_only_gateway_id`, `local_gateway_id`, `nat_gateway_id`, `network_interface_id`, `odb_network_arn`, `vpc_endpoint_id`, `vpc_peering_connection_id` | Not used: other targets than a VPN. Their routes belong to the module that makes the target or the VPC |
| `aws_vpn_gateway` | `amazon_side_asn` | `target.amazon_side_asn` |
| | `vpc_id` | Not used: `aws_vpn_gateway_attachment` does it |
| | `availability_zone` | Not an input: AWS chooses |
| `aws_vpn_concentrator` | `transit_gateway_id` | `target.transit_gateway_id` |
| `aws_networkmanager_site_to_site_vpn_attachment` | `core_network_id` | `target.core_network_id` |
| | `routing_policy_label` | Not an input: a tag can choose the segment |
| All | `type`, `region` | Always `ipsec.1`, and the Region of the provider |

### Not covered

| Left out | Reason |
| --- | --- |
| Routing in the hub | It belongs to the owner of the hub: `network/transit-gateway/hub` |
| The core network, and accepting an attachment to it | There is no module for Cloud WAN yet. Its owner accepts by policy or with `aws_networkmanager_attachment_accepter` |
| Direct Connect | It starts with an ordered line. This module takes only its attachment |
| Different options for the two tunnels | See [Old devices](#old-devices) |
| Creating the secret | It is yours: `security/secrets-manager`, or a person. See [Pre-shared keys](#pre-shared-keys) |
| Addresses of the tunnels as an output | CloudFormation returns only the ID, and the Terraform data source would put the keys into the state. Use "Download configuration" in the console |
| VPN for people | That is Client VPN |

### What this module cannot set

Checked with provider 6.75.0 and CloudFormation on 2026-12-23.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| IPv6 address of the device ("Outside IP address type" IPv6) | Console or AWS CLI, as a connection of its own. The customer gateway of the provider takes only IPv4 | Only when the office has no IPv4 |
| Acceleration on a concentrator | Console | |
| Applying a waiting update of a tunnel | Console, or `aws ec2 replace-vpn-tunnel --apply-pending-maintenance` | One tunnel at a time, before the deadline |

### What Terraform does not show

- If a tunnel is up. Look at "Tunnel details" in the console, or use `alarms`.
- Which algorithms the device really chose: `aws ec2 get-active-vpn-tunnel-status`.
- **Any change of the connection in the console.** Terraform compares only the template. In the CloudFormation console, choose the
  stack and "Detect drift". It shows changed settings, but never a changed key.
- A connection that somebody deleted by hand. Create it again with
  `terraform apply -replace='module.<name>.aws_cloudformation_stack.this["<label>"]'`.
- **Never change or delete the stack by hand.** Terraform is its owner.

## Security & Compliance Guardrails

- Only IKEv2, AES-GCM, SHA2 and strong groups, unless you write something else. This also passes Security Hub EC2.183.
- No key in an input, an output, the plan or the state. The module creates no secret and lets AWS create none.
- A VPN gives access to a network, not to a server: the security groups of the VPC still decide what comes in.
- A hub routes an office nowhere until the network team adds it.
- Security Hub EC2.171 wants logs on every tunnel. They are off by default here: turn on `tunnel_logs` to pass it.
- Security Hub EC2.20 wants both tunnels up. That is the work of the device.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS. See [Lifecycle](#lifecycle-and-recreation). |
| Backup | Not supported by AWS. The code is the backup, but a new connection has new addresses, and the office must be set up again. The keys are in your secret. |
| KMS encryption | Only the log groups: your key, or `encryption = "aws_key"`. Your secret has the KMS key that you gave it. |
| Encryption in transit | IPsec, with the strong defaults [above](#old-devices). |
| Logs | `tunnel_logs`, off by default, 3 days when on. |
| Alarms and alerts | `alarms` and `alerts`, off by default. See [below](#alarms). |
| IAM | The module creates no role. The role that runs Terraform must read the secret, see [Pre-shared keys](#pre-shared-keys). AWS creates a service-linked role for certificates. |
| Public access | The tunnel ends on public addresses of AWS, by design. Only the holder of the key or certificate gets in. `direct_connect` works without the internet. |
| High availability | Two tunnels in two zones for each connection. **Set up both in the device.** A second device in the office is a second entry. |
| Secrets | Only the ARN of your secret, with an optional version. Never in the state. AWS keeps a copy in the VPN service, see [Pre-shared keys](#pre-shared-keys). |
| Cost | An hourly price for each connection. See [Cost](#cost). |

### Alarms

Off until `alarms.create = true`. Each key starts with the label of the connection.

| Key | Metric (`AWS/VPN`) | Threshold | What to do |
| --- | --- | --- | --- |
| `<label>_tunnel_down` | `TunnelState`, lowest value | 0.5 or less for 15 minutes | Look at the device and the tunnel status. The office still works, without a spare |
| `<label>_both_tunnels_down` | `TunnelState`, highest value | 0 for 5 minutes | The office is cut off. Look at its internet line, the device, and `tunnel_logs` |
| `<label>_bytes_in` | `TunnelDataIn`, sum of 5 minutes | Only from `thresholds` | Look for a large copy or an attack |
| `<label>_bytes_out` | `TunnelDataOut`, sum of 5 minutes | Only from `thresholds` | Look for a large copy. This traffic costs money |
| `<label>_bandwidth` | `ConcentratorBandwidthUsage`, average, in bits per second | Only from `thresholds`, only on a concentrator | A site gets 100 Mbps at most: `80000000` is a good warning |

- The first two also fire when there is no data. Turn them on after the office is set up.
- A device with only one tunnel: put `<label>_tunnel_down` into `disabled`, and know that every AWS update cuts the office off.
- The topic and its key must allow `cloudwatch.amazonaws.com`, as in the complete example.

### Alerts

AWS Health tells what no metric shows. Each entry of `alerts` is an EventBridge rule for the connections of this call.

| `events` | AWS Health code | When |
| --- | --- | --- |
| `tunnel_replaced` | `AWS_VPN_REDUNDANCY_LOSS` | One end of a tunnel was replaced, by AWS or by a change of yours |
| `update_available` | `AWS_VPN_TUNNEL_UPDATE_AVAILABLE` | An update waits for you. Only with `maintenance_control = true` |

- Both codes are from an [AWS blog post](https://aws.amazon.com/blogs/networking-and-content-delivery/scaling-aws-vpn-maintenance-with-tunnel-endpoint-lifecycle-automation/).
  The monthly message "VPN single tunnel" has no code in the AWS docs, so it is not offered. Use `<label>_tunnel_down`.
- At most 45 connections in a call with `alerts`: the rule names each one, and a pattern has at most 2,048 characters.
- The topic and its key must allow `events.amazonaws.com`. **In the key use only `aws:sns:topicArn` as the condition:** AWS
  does not support `aws:SourceAccount` there, and no message would arrive.

### Tunnel logs

`tunnel_logs.create = true` makes two log groups (one with `types`), `/aws/vendedlogs/vpn/<application>-<environment>-<name>/tunnel` for the
tunnels and `/bgp` for BGP, the second only when a connection uses BGP. Both are JSON.

- AWS adds the log groups to the CloudWatch Logs resource policy by itself. The role that runs Terraform needs
  `logs:CreateLogDelivery`, `GetLogDelivery`, `UpdateLogDelivery`, `DeleteLogDelivery`, `ListLogDeliveries`,
  `PutResourcePolicy`, `DescribeResourcePolicies` and `DescribeLogGroups`.
- With `customer_key`, the key policy must allow `logs.<region>.amazonaws.com`: `kms:Encrypt`, `kms:Decrypt`,
  `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext` and `kms:DescribeKey`.
  The condition is `kms:EncryptionContext:aws:logs:arn` with the ARN of the log groups. The complete example has it.
- **Turning logs on or off later interrupts one tunnel after the other for some minutes.** Decide it before the office is live.

### Cost

| What | Price |
| --- | --- |
| Each connection | By the hour, also when both tunnels are down |
| The public IPv4 addresses of the tunnels | By the hour |
| On a transit gateway | Also the attachment by the hour, and each GB |
| `vpn_concentrator` | By the hour for the concentrator, much more than a connection, plus a small price for each site. One attachment for all. Cheaper only with many sites |
| `bandwidth = "large"` | A much higher price by the hour |
| `acceleration` | Two accelerators by the hour, and a price for each GB |
| Traffic from AWS to the office | The normal price for traffic to the internet |
| `tunnel_logs` | By GB of logs |
| Your secret | A small price each month. The CloudFormation stacks are free |

[Prices](https://aws.amazon.com/vpn/pricing/).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 none of the resources or
arguments was marked deprecated in the provider documentation, and Site-to-Site VPN was not on the AWS maintenance, sunset or
shutdown lists.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

One call for each target:

1. `vpn_offices` on a transit gateway, with one connection for each feature. `warehouse` has an old device with weak settings.
2. `vpn_branches`, small sites on a concentrator of the same hub.
3. `vpn_shop`, two offices on one VPC without a hub. `vpn_shop_fixed_routes` does the same with fixed routes.
4. `vpn_cloud_wan` on an existing core network.

`vpn_keys` has the ARN and the version of the secret of each office. The secrets must exist and have both keys before you apply. For a
new key, store a new version in the secret and write its ID into `version_id`. `vpn_shop_fixed_routes` uses one secret of
another account with the keys of many offices.

The hub has all attachments of the VPN in one table, so the offices reach each other. For the VPCs, add
`network/transit-gateway/vpc-attachment`.

These cannot be combined, and fail at plan: `large` with `acceleration`; `direct_connect` with `acceleration`; `static`, IPv6
and large tunnels with the targets that do not take them; `preshared_key_secret` with `certificate_arn`; `kms_key_arn` with `aws_key`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46, without empty values. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `target` | Where the VPN ends: `{ type, vpc_id, amazon_side_asn, transit_gateway_id, core_network_id }`. See [Choosing the target](#choosing-the-target). | `object({...})` | `**Required**` | Yes |
| `connections` | Label to the device of an office, with `preshared_key_secret` or `certificate_arn`. See [Choosing inputs](#choosing-inputs). | `map(object({...}))` | `**Required**` | Yes |
| `routes` | Only with `virtual_private_gateway`: `{ route_table_ids = {}, destination_cidr_blocks = [] }`. See [Routes](#routes). | `object({...})` | `{}` | No |
| `tunnel_logs` | `{ create = false, types = ["tunnel", "bgp"], retention_in_days = 3 }`. | `object({...})` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`, for the log groups. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key for the log groups. Needed with `tunnel_logs` and `customer_key`. | `string` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events = ["tunnel_replaced", "update_available"], enabled = true }`. See [Alerts](#alerts). | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `ids` | Label to the ID of the connection. | No |
| `arns` | Label to the ARN of the connection. | No |
| `attachment_ids` | Label to the attachment. For `attachments[*].id` of `network/transit-gateway/hub`, or for the owner of the core network. | No |
| `concentrator_attachment_id` | The one attachment of a concentrator, for `attachments[*].id` of the hub. | No |
| `vpn_gateway_id` | The virtual private gateway, for a Direct Connect gateway that uses the same VPC. | No |
| `alarm_arns` | Key to the ARN of each alarm, for a composite alarm. | No |

There is no output with the addresses of the tunnels or with a key, see [Not covered](#not-covered).

## Lifecycle and Recreation

**A replaced connection has new addresses. The office is offline until somebody sets up its device again.** Read
the plan: `must be replaced` on `aws_cloudformation_stack` is never harmless.

CloudFormation would replace a connection behind an "update in place" of the stack. So `terraform_data.replace_connection` has
every setting that AWS cannot change: the plan then shows `must be replaced`. The stack policy stops every other replacement, and
the apply fails instead.

The provider calls the ID of the connection unknown at every change of the stack. That would replace static routes and
attachments for nothing. `terraform_data.connection` keeps the ID, with `ignore_changes`, until the stack itself is new.

| Change | Effect |
| --- | --- |
| Label of a connection | **Replaces the connection** |
| `routing` | **Replaces the connection** |
| `ip_version`, `acceleration`, `office_cidr_block`, `aws_cidr_block` | **Replaces the connection** |
| From `preshared_key_secret` to `certificate_arn`, or back | **Replaces the connection** |
| `direct_connect` added, removed or changed | **Replaces the connection** |
| `target.type` to or from `vpn_concentrator` or `cloud_wan` | **Replaces the connections** |
| `transit_gateway_id` of a concentrator | **Replaces the concentrator and its connections** |
| `target.type` between `virtual_private_gateway` and `transit_gateway` | In place. Both tunnels are down for a while. Not for `static` connections: make a new call for them. Not tested yet, so try it in a sandbox |
| `transit_gateway_id` with `transit_gateway` | In place, both tunnels are down for a while |
| `ip_address`, `bgp_asn`, `certificate_arn` | New customer gateway, created before the old one goes. The connection stays with its addresses, and both tunnels are down for a while |
| `application`, `environment`, `name` | **Replaces every connection**, because the name of a stack cannot change. With logs, alarms and alerts also new ones of these. The old logs are gone |
| `bandwidth` | In place, both tunnels are down for a while. Some Regions cannot change `bandwidth` of an existing connection: [list](https://docs.aws.amazon.com/vpn/latest/s2svpn/modify-vpn-connection-options.html#modify-vpn-connection-options-tunnel-bandwidth) |
| `arn`, `version_id` or a name in `preshared_key_secret` | In place, with the same addresses. Each tunnel is down until the device has the new key |
| `tunnel_options`, `tunnel_inside_cidr_blocks`, `tunnel_logs` | In place. AWS changes one tunnel at a time, each down for some minutes. The device must accept the new options before |
| `amazon_side_asn` | New virtual private gateway. The VPC has no VPN in between, and the device needs the new number. Not tested yet: plan an outage |
| `vpc_id` | Moves the gateway to the other VPC |
| `static_routes`, `routes` | Only the changed routes. From learned to fixed routes there is a short gap |
| Removing `tunnel_inside_cidr_blocks` | Not confirmed. Do not count on new ranges |

To replace a connection without an outage, add a new label, set up the device for both, then remove the old one.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| The apply cannot read the secret | `secretsmanager:GetSecretValue` or `kms:Decrypt` is missing, or the secret is empty | See [Pre-shared keys](#pre-shared-keys) |
| A tunnel stays down, the log says that the authentication failed | The device has another key, or the keys of the two tunnels are swapped | Take the keys from "Download configuration" |
| The apply fails with a stack policy | AWS would replace the connection | Use a new label |
| A tunnel stays down, "No proposal chosen" in the logs | The device offers other algorithms | Set the device to IKEv2, AES256-GCM, SHA2 and group 19, 20 or 21. Else see [Old devices](#old-devices) |
| Both tunnels are down after the apply | The device must start the tunnel, and nothing sends traffic | Send a ping from the office, or `startup_action = "start"` |
| The tunnel is up, but nothing arrives | A route or a security group is missing | See [Routes](#routes) |
| Short outages every few months | AWS updates one tunnel, and the device uses only the other | Set up both tunnels |
| Large packets get lost | The tunnel takes at most 1,446 bytes, and less with some algorithms | Set MTU and MSS in the device: [table](https://docs.aws.amazon.com/vpn/latest/s2svpn/cgw-best-practice.html) |
| An error that the VPC already has a gateway | A second call with `virtual_private_gateway` for the same VPC | Put all offices into one call |
| AWS refuses the gateway on your VPC | The VPC enforces encryption | Allow the virtual private gateway in `encryption_control` of `network/vpc` |
| An accelerated connection with a certificate does not come up | The packets are too large for Global Accelerator | The device must support IKE fragmentation |

AWS also reserves the BGP numbers 9059 in eu-west-1, 10124 in ap-northeast-1 and 17943 in ap-southeast-1.

### Quotas

[AWS defaults](https://docs.aws.amazon.com/vpn/latest/s2svpn/vpn-limits.html) for each Region: 50 connections, 50 customer
gateways, 5 virtual private gateways, 10 accelerated connections, 10 connections without a target. 10 connections for each
virtual private gateway, 100 sites for each concentrator, 5 concentrators for each hub. All can be raised. A device can announce
100 routes to a virtual private gateway and 1,000 to a transit gateway; these cannot be raised.

### Sandbox test

`tests/sandbox` creates a hub with a modern and an old connection, checks that the state has only references, rolls out a new version of the secret, turns the logs off,
and then creates a virtual private gateway on a VPC and a concentrator. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **It costs money by the hour**, most of it for the concentrator, see the [prices](https://aws.amazon.com/vpn/pricing/). If the run stops
  early, delete the concentrator first.
- The Region must support concentrators and have the zone `a` for your account.
- The addresses of the devices are not real, so the tunnels stay down. Bringing up a tunnel, certificates, acceleration, large
  tunnels, Direct Connect and Cloud WAN are not tested.
- The KMS key stays in "Pending deletion" for 7 days.

## AWS References

- How it works: <https://docs.aws.amazon.com/vpn/latest/s2svpn/how_it_works.html>
- Tunnel options: <https://docs.aws.amazon.com/vpn/latest/s2svpn/VPNTunnels.html>
- The connection in CloudFormation: <https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/aws-resource-ec2-vpnconnection.html>
- References to a secret: <https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/dynamic-references-secretsmanager.html>
- Where AWS keeps the keys: <https://aws.amazon.com/blogs/networking-and-content-delivery/aws-site-to-site-vpn-secure-pre-shared-key-psk-management-with-aws-secrets-manager>
- A secret in another account: <https://docs.aws.amazon.com/secretsmanager/latest/userguide/auth-and-access_examples_cross.html>
- What interrupts a tunnel: <https://docs.aws.amazon.com/vpn/latest/s2svpn/endpoint-replacements.html>
- Moving to another gateway: <https://docs.aws.amazon.com/AWSEC2/latest/APIReference/API_ModifyVpnConnection.html>
- Concentrators: <https://docs.aws.amazon.com/vpn/latest/s2svpn/vpn-concentrator.html>
- Private VPN: <https://docs.aws.amazon.com/vpn/latest/s2svpn/private-ip-dx.html>
- Cloud WAN: <https://docs.aws.amazon.com/network-manager/latest/cloudwan/cloudwan-s2s-vpn-attachment.html>
- Alarms: <https://docs.aws.amazon.com/vpn/latest/s2svpn/creating-alarms-vpn.html>
- Health messages: <https://docs.aws.amazon.com/vpn/latest/s2svpn/monitoring-vpn-health-events.html>
