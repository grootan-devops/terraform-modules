# AWS VPC Module

Creates one network (VPC) with subnets, route tables, internet access, network ACLs and flow logs. All other network
modules build on it.

You group subnets into **tiers**, such as `public`, `app` and `database`, and write every address range by hand. With only
the required inputs you get the subnets, an internet gateway for public tiers, and flow logs for 3 days. Nothing goes out
of a private tier until you turn on [NAT](#nat-and-fixed-addresses).

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `network` |
| Create it | Once for each environment. Lower environments may share one, and preprod and prod may share another. Never lower with higher |
| Price while idle | `nat`, for each zone and address, and `encryption_control`. All else is free |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `flow_logs.s3.bucket_arn` | `storage/s3/standard` `ready` | Flow logs in a bucket |
| `flow_logs.firehose.stream_arn` | `analytics/firehose` `arn` | Flow logs to other systems |
| `kms_key_arn` | `security/kms` `arn` | Encrypts the flow logs |
| `ipam.pool_id` | `network/ipam` `pool_ids` | Address ranges that never overlap |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | `observability/cloudwatch/network-monitoring` `internet_monitors[*].resource_arns` |
| `cidr_block` | `network/vpc-endpoint` `security_group.allowed_cidr_blocks[*]` |
| `cidr_blocks` | `network/vpc-peering` `accepter.cidr_blocks`, `network/vpc-peering` `requester.cidr_blocks` |
| `id` | 26 inputs of other modules, such as `database/dsql` `vpc_ids`, `network/client-vpn` `vpc.id`, `network/load-balancer` `vpc_id`, `network/route53/dns-firewall` `associations[*].vpc_id`, `network/route53/dns-firewall` `fail_mode[*].vpc_id`, `network/route53/profile` `vpcs[*]`, `network/route53/resolver` `query_logs.vpc_ids[*]`, `network/route53/resolver` `rules[*].vpc_ids[*]`. All are in `catalog.json` |
| `ipv6_cidr_block` | `network/vpc-peering` `accepter.ipv6_cidr_blocks`, `network/vpc-peering` `requester.ipv6_cidr_blocks` |
| `route_table_ids` | `network/transit-gateway/vpc-attachment` `routes.route_table_ids`, `network/vpc-peering` `accepter.routes.route_table_ids`, `network/vpc-peering` `requester.routes.route_table_ids`, `network/vpn` `routes.route_table_ids` |
| `subnet_ids` | 31 inputs of other modules, such as `ai/agentcore/agent` `network.subnet_ids`, `analytics/glue` `connections[*].network.subnet_id`, `analytics/opensearch/ingestion` `network.subnet_ids`, `compute/batch` `compute_environments[*].subnet_ids`, `compute/ec2` `group.subnet_ids`, `compute/ec2` `single.subnet_id`, `compute/ecs` `network.subnet_ids`, `compute/eks` `subnet_ids`. All are in `catalog.json` |
| `subnet_ids_by_zone` | `analytics/opensearch/domain` `subnets`, `analytics/redshift` `subnet_ids`, `network/client-vpn` `vpc.subnet_ids`, `network/transit-gateway/vpc-attachment` `subnet_ids`, `network/vpc-endpoint` `endpoints[*].fixed_ips[*].subnet_id`, `storage/efs` `subnets`, `storage/s3/files` `subnets` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `nat.mode` | `"single_zone"` | `"single_zone"` | `"single_zone"` | `"single_zone"` |
| `nat.zone` | `"<zone>"` | `"<zone>"` | `"<zone>"` | `"<zone>"` |
| `gateway_endpoints.s3.enabled` | `true` | `true` | `true` | `true` |
| `flow_logs.cloudwatch.retention_in_days` | `3` | `14` | `30` | `90` |
| `alarms.create` | `false` | `true` | `true` | `true` |

`subnets` needs two zones in dev and uat, and three in preprod and prod. `nat.mode = "single_zone"` needs a public tier in `nat.zone`, and `regional` is only for when somebody asks for high availability. Flow logs are on everywhere. Give each environment its own /16, so that networks can be connected later, and each tier at least a /24 for each zone.

## Architecture & Managed Resources

```mermaid
flowchart LR
  internet((Internet)) <--> igw[aws_internet_gateway.this]
  igw <-->|public_route_tables| public["public tiers"]
  nat["aws_nat_gateway.this + aws_eip.nat"] -->|fixed addresses| igw
  private["private tiers"] -->|"0.0.0.0/0"| nat
  private -->|"::/0"| eigw[aws_egress_only_internet_gateway.this]
  eigw --> internet
  isolated["isolated tiers"]
  public & private & isolated -->|route_table_ids| endpoints["aws_vpc_endpoint.gateway: S3, S3 Express, DynamoDB"]
  vpc[aws_vpc.this] -->|vpc_id| logs["aws_flow_log.this"]
  logs --> group[module.flow_log_group]
  logs --> other[S3 or Firehose, any account]
  nat --> alarms[module.alarms]
  vpc --> alarms
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_vpc.this` | Always | `cidr_block`, `ipam`, `ipv6` |
| `aws_subnet.this["<tier>/<zone>"]` | One per zone of a tier | `subnets` |
| `aws_route_table.this["<tier>"]`, or `["<tier>-<zone>"]` | One per tier, or one per zone | `subnets[*].route_table_per_zone` |
| `aws_route_table_association.this`, `aws_network_acl.this["<tier>"]` | Always | `subnets`, `network_acls` |
| `aws_default_security_group.this`, `aws_default_network_acl.this`, `aws_default_route_table.this` | Always, empty | Nothing |
| `aws_internet_gateway.this[0]` and `aws_route.internet`, `aws_route.internet_ipv6` | With a public tier or NAT | `subnets[*].type` |
| `aws_nat_gateway.this[0]`, `aws_route.nat` | When asked | `nat` |
| `aws_eip.nat["<zone>-<number>"]` | With NAT, unless you bring your own | `nat.elastic_ips_per_zone` |
| `aws_egress_only_internet_gateway.this[0]`, `aws_route.egress_only_ipv6` | With IPv6 in a private tier | `ipv6` |
| `aws_vpc_ipv4_cidr_block_association.this["<range>"]` | One per entry | `secondary_cidr_blocks` |
| `aws_ec2_subnet_cidr_reservation.this["<tier>/<key>"]` | One per entry | `subnets[*].cidr_reservations` |
| `aws_vpc_endpoint.gateway["s3"]`, `["s3express"]`, `["dynamodb"]` | When asked | `gateway_endpoints` |
| `aws_flow_log.this["cloudwatch"]`, `["s3"]`, `["firehose"]` | `cloudwatch` by default | `flow_logs` |
| `aws_flow_log.nat["<destination>"]` | With `nat.mode = "regional"` | `flow_logs.include_regional_nat_gateway` |
| `module.flow_log_group[0]`, `module.flow_log_role[0]` | By default | `flow_logs.cloudwatch` |
| `module.flow_log_firehose_role[0]` | For a stream in another account | `flow_logs.firehose.cross_account` |
| `terraform_data.region` | Always. It remembers the Region for the names of roles, so that `depends_on` on the module never makes a new role. Nothing in AWS | - |
| `aws_vpc_dhcp_options.this[0]` and its association | When asked | `dhcp_options` |
| `aws_vpc_encryption_control.this[0]` | When asked | `encryption_control` |
| `aws_vpc_block_public_access_exclusion.vpc[0]`, `.subnet["<tier>/<zone>"]` | When asked | `block_public_access_exclusion` |
| `module.alarms` | When asked | `alarms` |

### Choosing inputs

| You need | Use |
| --- | --- |
| A load balancer that the internet can reach | A tier with `type = "public"` |
| Servers that can download updates | A tier with `type = "private"`, and `nat` |
| Databases without internet | A tier with `type = "isolated"` |
| One more zone | One more line in `cidr_blocks`. No other subnet changes |
| More addresses in a full VPC | `secondary_cidr_blocks`, such as `100.64.0.0/16`, and a tier in it |
| Fixed addresses for the allowlist of a partner | `nat`, and the output `nat_public_ips` |
| S3, S3 Express and DynamoDB without NAT cost | `gateway_endpoints` |
| Own firewall rules for a tier | `network_acls` |
| A firewall endpoint in each zone | `route_table_per_zone = true`, and the output `route_table_ids` |
| Logs in a central account | `flow_logs.s3` or `flow_logs.firehose` |

**The three types of a tier:**

| `type` | IPv4 to the internet | IPv6 to the internet | From the internet |
| --- | --- | --- | --- |
| `public` | Yes, for instances with a public address | Yes | Yes, if a security group allows it |
| `private` | Only through `nat` | Out only, with `ipv6` | No |
| `isolated` | No | No | No |

**The fields of a tier:**

| Field | Default | Meaning |
| --- | --- | --- |
| `type` | Required | `public`, `private` or `isolated` |
| `cidr_blocks` | Required | Zone name to IPv4 range |
| `ipv6_subnet_numbers` | `{}` | Zone name to the number of the /64. All zones of the tier, or none |
| `assign_public_ipv4` | `false` | New instances get a public address. Only for `public` |
| `assign_ipv6` | `false` | New instances get an IPv6 address |
| `resource_name_dns` | `false` | New instances get a private DNS name from their ID, `i-0123....<region>.compute.internal`, and not from their IPv4 address. With IPv6 in the tier the name has an AAAA record too |
| `route_table_per_zone` | `false` | One route table for each zone instead of one for the tier |
| `cidr_reservations` | `{}` | Key to `zone`, `cidr_block`, `type` (`prefix` for Kubernetes, `explicit` for addresses that you give out by hand) and `description`. IPv4 only |
| `tags` | `{}` | Tags of the subnets, such as `kubernetes.io/role/elb` |

**The rules for ranges.** The plan fails, with the tier and zone in the message, when a range is not from /16 to /28, does
not start at its first address, is outside the VPC, overlaps another one, or is in a zone that the account does not have
in this Region. AWS keeps 5 addresses of each subnet for itself.

**Routes to other networks are not here.** The module that makes the connection, such as `network/vpc-peering` or
`network/transit-gateway/vpc-attachment`, also creates the route. Give it `route_table_ids`. A module cannot route to a
connection that does not exist yet.

### NAT and fixed addresses

NAT gives private tiers a way out. The internet, and your partners, see its Elastic IPs. They are always fixed.

| `nat.mode` | What you get | Use it for |
| --- | --- | --- |
| `none` (default) | No way out over IPv4 | Networks with a central exit, or without internet |
| `regional` | One gateway for all zones, with own addresses in each zone that has a private tier. It needs **no subnet**, not even a public tier | Production |
| `single_zone` | One gateway in a public subnet of `nat.zone`. If that zone fails, no private tier has internet. With more than one public tier in the zone, name it in `nat.public_tier` | Dev and uat |

**How many addresses?** One address carries 55,000 connections to the same destination at the same time. If the alarm
`nat_port_errors` fires, raise `elastic_ips_per_zone`: up to 32 for each zone with `regional`, up to 8 with `single_zone`.
Tell your partners about new addresses **before** you use them.

**Will the addresses stay?**

| You do | Addresses that the module created | Your own, with `allocation_ids` |
| --- | --- | --- |
| Rebuild the NAT gateway | Stay | Stay |
| Rebuild the VPC in the same state, such as a new `cidr_block` | Stay | Stay |
| Change `regional` to `single_zone` | `nat.zone` keeps its addresses. **The other zones lose theirs** | Stay in your account, unused |
| Change `single_zone` to `regional` | `nat.zone` keeps its addresses. The other zones get new ones | Add IDs for the other zones |
| Remove a zone from the private tiers, or lower `elastic_ips_per_zone` | **Lost** for that zone, or those with the highest numbers | Stay in your account, unused |
| Set `mode = "none"`, remove the module, `terraform destroy` | **Lost** | Stay |

A lost address goes back to AWS, and somebody else can get it. **If a partner allows your addresses, own them yourself**, in
a stack that you never destroy:

```hcl
resource "aws_eip" "partners" {
  for_each = toset(["us-east-1a", "us-east-1b", "us-east-1c"])

  domain = "vpc"

  lifecycle {
    prevent_destroy = true
  }
}
```

```hcl
nat = {
  mode           = "regional"
  allocation_ids = { for zone, address in aws_eip.partners : zone => [address.id] }
}
```

To take over addresses that the module created, without a change for the partner: move each one in the state with
`terraform state mv 'module.vpc.aws_eip.nat["us-east-1a-1"]' 'aws_eip.partners["us-east-1a"]'`, then set `allocation_ids`
in the same change.

- `allocation_ids` needs exactly the zones of the gateway. The IDs may be created in the same apply.
- To move an address to another zone, take it out, apply, add it to the other zone, and apply again.
- With `single_zone`, a new first ID in the list replaces the gateway. Add IDs at the end.
- AWS allows 5 Elastic IPs for each Region, and 2 for each gateway in one zone. Ask for more before you need them.

### Network ACLs

A network ACL is a firewall around a whole subnet. **By default every tier allows everything in and out, like AWS**, and
security groups do the work. Security Hub control EC2.21 reports this, because it wants ports 22 and 3389 closed for the
internet. Write rules for the tier if you need that control to pass.

- Write rules only for the tiers that need them. `ingress` and `egress` are separate: one that you leave out stays open,
  and `{}` blocks everything.
- **A network ACL does not remember connections.** Allow the answers too. A database with inbound port 5432 needs outbound
  ports 1024 to 65535 to the app.
- **Strict rules also cut off S3 and DynamoDB**, because the endpoints use public addresses, and a network ACL cannot name
  a prefix list. Do not write strict rules for a tier that needs them, or allow the ranges of the service.
- Allow `icmp` type 3 code 4, and `icmpv6` type 2 code 0, for traffic with the internet. Without them large packets hang.
- Rules added by hand are removed at the next apply.

| Protocol | Needs | Takes |
| --- | --- | --- |
| `tcp`, `udp` | `from_port` | `to_port`, or only one port |
| `icmp` | `cidr_block` | `icmp_type`, `icmp_code`; all when left out |
| `icmpv6` | `ipv6_cidr_block` | `icmp_type`, `icmp_code`; all when left out |
| `all` | | No ports |

### IPv6

1. `ipv6 = { enabled = true }` takes a /56 from Amazon. It has room for 256 subnets.
2. Give each tier `ipv6_subnet_numbers`: a number from 0 to 255 for each zone. Number 16 is the 17th /64 of the range.
   Amazon chooses the range, so this is the by-hand part. A number never moves by itself.
3. `assign_ipv6 = true` gives new instances an address by themselves.

For an own range set `ipam_pool_id` and `cidr_block`. **To turn IPv6 off:** first remove `ipv6_subnet_numbers` and apply. Terraform does
not take the range off the subnets, so do it by hand for each one: `aws ec2 disassociate-subnet-cidr-block --association-id <ID>`. Then remove `ipv6`: AWS does not take the range away while a subnet uses it.

### S3, S3 Express and DynamoDB endpoints

Each one has its own switch. They are free, all tiers use them, and traffic to S3 or DynamoDB in the same Region no longer
goes through NAT.

- **S3 Express has its own endpoint**, `s3express`: the one for S3 does not carry its traffic. It is for buckets of
  `storage/s3/express`, and exists only in [Regions with S3 Express](https://docs.aws.amazon.com/AmazonS3/latest/userguide/directory-bucket-az-networking.html).
- `policy` limits what can be reached. AWS wants `Principal = "*"` here; name roles with a condition on
  `aws:PrincipalArn`. The module refuses anything else.
- If you allow only your own buckets, keep `prod-<region>-starport-layer-bucket`: Amazon ECR stores image layers there.
- **Bucket policies with the NAT address stop working**, because S3 then sees private addresses. Use `aws:SourceVpce` or
  `aws:SourceVpc` there first.
- Switching an endpoint on or off can cut open connections to the service.

### Flow logs

| Destination | Set | The other side needs |
| --- | --- | --- |
| Log group of this module | Nothing: on by default | Nothing |
| S3 bucket, also in another account | `s3 = { bucket_arn }` | A bucket policy, see below |
| Firehose in this account | `firehose = { stream_arn }` | A stream with direct put |
| Firehose in another account | `firehose = { stream_arn, cross_account = { role_arn } }` | A role, see below |

The fields of each destination:

| Field | Default | Meaning |
| --- | --- | --- |
| `cloudwatch.enabled`, `.retention_in_days` | `true`, `3` | The log group. `0` keeps logs forever |
| `cloudwatch.role` | `null` | `{ arn }` of your own role. The module then creates none |
| `cloudwatch.managed_policy_arns`, `.permissions_boundary_arn` | `[]`, `null` | For the role of the module |
| `s3.bucket_arn` | Required in `s3` | The bucket, with or without a folder |
| `s3.file_format` | `plain-text` | Or `parquet`, which is faster to search |
| `s3.hive_compatible_partitions`, `.per_hour_partition` | `false` | Folder names for Athena, and one folder for each hour |
| `firehose.stream_arn` | Required in `firehose` | The stream |
| `firehose.cross_account` | `null` | `role_arn` in the account of the stream; `role = { arn }` for your own role here, or `managed_policy_arns` and `permissions_boundary_arn` for the one of the module |

- The destinations work together, and each one is charged. Turn the log group off with `cloudwatch = { enabled = false }`; then
  `kms_key_arn` is not needed.
- **S3:** the bucket must allow `delivery.logs.amazonaws.com` to call `s3:PutObject` and `s3:GetBucketAcl`, with your account
  in `aws:SourceAccount`. Put both into `policy_statements` of `storage/s3/standard` **before** the first apply. If your user may
  change the bucket policy, AWS otherwise **overwrites** it. A bucket with a KMS key must allow the same service in the key.
- **Firehose in another account:** its role must have a name that starts with `AWSLogDeliveryFirehoseCrossAccountRole`, may
  call `iam:CreateServiceLinkedRole` and `firehose:TagDeliveryStream`, and must trust the role of this module, named
  `<application>-<environment>-<name>-vpc-flow-logs-firehose-<region>` (shortened above 64 characters). Create the other role
  first: trust the account, with a condition on `aws:PrincipalArn`.
- `log_format` takes any [AWS field](https://docs.aws.amazon.com/vpc/latest/userguide/flow-log-records.html). Write `$$` in
  Terraform, as in the [complete example](examples/main.tf). With `encryption_control` add `encryption-status`.
- A regional NAT gateway gets a flow log of its own, to the same destinations, because it has no network interface in your
  subnets. Turn it off with `include_regional_nat_gateway = false`. If AWS also writes this traffic in the log of the VPC, you
  see it twice.

**Key policy.** With `customer_key`, the key must allow CloudWatch Logs:

| Principal | Actions | Condition |
| --- | --- | --- |
| `logs.<region>.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | `ArnLike` `kms:EncryptionContext:aws:logs:arn` = `arn:aws:logs:<region>:<account>:*` |

### Encryption control

`encryption_control` checks that traffic inside the VPC is encrypted.

- AWS charges for it each hour, **also in `monitor`**.
- Start with `monitor`. `enforce` blocks what is not encrypted: old instance types, Network Firewall, Gateway Load Balancer,
  Local Zones, TLS listeners of a Network Load Balancer, and each gateway without an entry in `exclusions`.
- The plan fails when `enforce` misses the exclusion for a gateway that this module creates.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Give `subnet_arns` to `security/ram`, only inside the organization. Other accounts then start resources in your subnets. Or connect two VPCs with `network/transit-gateway` or `network/vpc-peering` |
| Create it in another Region | One call for each Region, with its provider and its own ranges |
| Copy it to other Regions | Not supported by AWS: a VPC belongs to one Region |

- Give every VPC its own range, also in other accounts. You cannot connect VPCs with the same range later.
- Zone names can mean different places in different accounts. Compare zone IDs, such as `use1-az1`.
- Accounts that use shared subnets do not see the tags. The owner pays for NAT.
- An IPAM pool of another account must be shared with `security/ram` first.

### Argument coverage

What is not an input, in `hashicorp/aws` v6.75.0, and why. All other arguments have an input.

| Resource | Argument | Reason |
| --- | --- | --- |
| `aws_vpc` | `enable_dns_support`, `enable_dns_hostnames` | Always on: private DNS names of endpoints need both |
| | `enable_network_address_usage_metrics` | On when an address alarm needs it |
| | `ipv4_netmask_length`, `ipv6_netmask_length` | Ranges are written by hand |
| | `instance_tenancy` | Dedicated hardware has a high fixed price for each Region. Choose it on the instance |
| | `ipv6_cidr_block_network_border_group` | Only for Local Zones |
| `aws_subnet` | `ipv6_native`, `enable_dns64` | Every subnet has an IPv4 range |
| | `ipv4_ipam_pool_id`, `ipv6_ipam_pool_id` | Ranges are written by hand. IPAM records the ranges of the VPC |
| | `availability_zone_id` | The keys of `cidr_blocks` are zone names |
| | `outpost_arn`, `customer_owned_ipv4_pool`, `map_customer_owned_ip_on_launch`, `enable_lni_at_device_index` | Only for Outposts, which is AWS hardware in your own building |
| `aws_nat_gateway` | `connectivity_type` | Always `public`. Private NAT is not covered |
| | `private_ip`, `secondary_private_ip_addresses`, `secondary_private_ip_address_count` | AWS chooses them |
| | `availability_zone_id` | The keys of `allocation_ids` are zone names |
| `aws_eip` | `public_ipv4_pool`, `ipam_pool_id`, `address` | For own public ranges. Create the address yourself and use `allocation_ids` |
| | `network_interface`, `associate_with_private_ip` | The NAT gateway takes the address |
| | `network_border_group`, `customer_owned_ipv4_pool` | Only for Local Zones and Outposts |
| `aws_flow_log` | `eni_id`, `subnet_id` | The log is for the whole VPC |
| | `transit_gateway_id`, `transit_gateway_attachment_id` | `flow_logs` of `network/transit-gateway/hub` |
| | `tag_field_specification` | Not covered: only for tags inside log lines |
| `aws_vpc_dhcp_options` | `netbios_name_servers`, `netbios_node_type` | Only for very old Windows networks |
| `aws_route` | `transit_gateway_id`, `vpc_peering_connection_id`, `destination_prefix_list_id` | The module of the connection makes the route, see [above](#choosing-inputs) |
| | `vpc_endpoint_id`, `network_interface_id` | For a firewall. Its endpoint needs a subnet of this VPC first, so make the route next to it, as the blueprint [`central-firewall`](../../../../blueprints/central-firewall/README.md) does |
| | `core_network_arn`, `odb_network_arn` | For Cloud WAN and Oracle Database@AWS, for which there is no module |
| | `carrier_gateway_id`, `local_gateway_id` | Only for Wavelength Zones and Outposts |
| `aws_route_table`, `aws_default_route_table` | `propagating_vgws` | `routes` of `network/vpn` does it, for a virtual private gateway. The default table stays empty |
| `aws_route_table_association` | `gateway_id` | Only to lead traffic from the internet through a firewall first. Make it next to the firewall |
| `aws_default_security_group` | `revoke_rules_on_delete` | The group has no rules |
| `aws_vpc_endpoint` | `private_dns_enabled`, `dns_options`, `security_group_ids`, `subnet_configuration`, `service_region`, `auto_accept`, `resource_configuration_arn`, `service_network_arn` | Not for gateway endpoints. All other endpoints are in `network/vpc-endpoint` |

### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it |
| --- | --- |
| Encryption control exclusions for Global Accelerator and API Gateway V2 | Console or `aws ec2 modify-vpc-encryption-control` |

## Security & Compliance Guardrails

- **Nothing is reachable from the internet by default.** It takes a public tier, a public address and a security group rule.
- **No subnet gives public addresses by itself**, not even a public one, unless `assign_public_ipv4 = true`.
- **The default security group and network ACL are empty.** Nothing works with them by accident, and no subnet uses them. A
  resource without its own security group has no network: use `network/security-group`.
- The flow log role can write only to its own log group, and only flow logs of this account and Region can use it.
- Two statements need more: `logs:DescribeLogGroups` covers all log groups of the account and Region, and the log delivery
  actions of the Firehose role have no resource type, so they need `*`. The AWS example gives `logs:CreateLogGroup` too. The
  module leaves it out, so that a late log cannot bring back a deleted log group without its key.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Encryption at rest | Only the flow log group stores data. `encryption`: your key by default, or `aws_key`. A bucket or stream has its own key. |
| Encryption in transit | Optional: `encryption_control`, off by default because it costs money. Apps still use TLS. |
| IAM | Up to two small roles for flow logs. `managed_policy_arns` and `permissions_boundary_arn` for each, or your own role. |
| Public access | Only tiers of type `public`. See above. |
| Secrets | None. |
| Logs | Flow logs are on, 3 days. See [Flow logs](#flow-logs). |
| Alarms | Off by default. See [Alarms](#alarms). |
| Backup | Not supported by AWS for a VPC. The code is the copy. |
| Deletion protection | No AWS setting. AWS refuses to delete a VPC or subnet that is in use. For addresses see [above](#nat-and-fixed-addresses). |
| High availability | You choose the zones of each tier: use at least two. `nat.mode = "regional"` works in every zone. |
| Cost | Free by default, except the flow logs. See [Cost](#cost). |

### Alarms

Off by default: `alarms = { create = true, sns_topic_arn = module.alerts.arn }`. `disabled` and `thresholds` take the kind.
The NAT kinds create one alarm for each zone of the gateway, named `<kind>_<zone>`.

| Kind | Fires when | Default threshold | Do |
| --- | --- | --- | --- |
| `nat_port_errors` | Connections failed in 5 minutes, because no port was free | 1 | Raise `elastic_ips_per_zone`, or reuse connections in the app |
| `nat_packet_drops` | More than this percent of all packets is dropped, for 15 minutes | 0.01 | Look at the AWS Health Dashboard, and for packets above 8500 bytes |
| `nat_connections` | This many connections are open, for 15 minutes | None: set one, such as 80 percent of 55,000 for each address | Add addresses in time |
| `nat_bytes_out` | This many bytes go to the internet in an hour | None: set one | Look for the source in the flow logs |
| `address_usage` | The network address units of the VPC reach this number | 51200, 80 percent of the quota | Ask AWS for a higher quota |
| `peered_address_usage` | The same for the VPC and its peers | 102400, 80 percent of the quota | Ask AWS for a higher quota |
| `flow_log_bytes` | The log group gets this many bytes in an hour | None: set one | Look for unusual traffic, or log only `REJECT` |

- An alarm without a default exists only with an entry in `thresholds`.
- AWS sends the address numbers once a day. If the quota was raised, raise the threshold too.
- **AWS has no metric for the free addresses of one subnet.** Watch `AvailableIpAddressCount` of the subnet yourself.
- For a topic with a KMS key, the key and the topic must allow `cloudwatch.amazonaws.com`, as in the example.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23
nothing in this module was on the AWS maintenance, sunset or shutdown lists.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

A production network in three zones, with every main input:

- `public` for load balancers, `app` for servers, `pods` for Kubernetes in an extra range, `database` without internet.
- NAT with two fixed addresses in each zone. The output lists them for partners.
- The database tier takes only port 5432 from the app tier, over IPv4. These rules also keep it away from S3.
- Flow logs to the log group, to a central bucket and to a stream in the log account `444455556666`.
- A KMS key and an SNS topic from this repository.

**Before you apply it:** the IPAM pools, the bucket, the stream with its role, and the two IAM policies are placeholders. The
VPC does not create them. The example needs 6 Elastic IPs, more than the 5 that AWS allows at first. Remove
`encryption_control` if you do not want to pay for it.

These cannot be combined, so the example shows only one of them:

| Shown | Not together with |
| --- | --- |
| `nat.mode = "regional"` | `nat.zone`, `nat.public_tier` |
| `nat.elastic_ips_per_zone` | `nat.allocation_ids`, see [above](#nat-and-fixed-addresses) |
| `ipv6.enabled` with a range from Amazon | `ipv6.ipam_pool_id`, `ipv6.cidr_block` |
| `encryption_control` with `monitor` | `encryption_control.exclusions` |
| `flow_logs.cloudwatch.managed_policy_arns` | `flow_logs.cloudwatch.role` |

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `cidr_block` | Main IPv4 range, /16 to /28. A change replaces the VPC. | `string` | `**Required**` | Yes |
| `subnets` | The tiers. Fields under [Choosing inputs](#choosing-inputs). | `map(object({...}))` | `**Required**` | Yes |
| `kms_key_arn` | Key for the flow log group. Needed unless `encryption = "aws_key"` or `flow_logs.cloudwatch.enabled = false`. | `string` | `null` | No |
| `encryption` | `customer_key` uses `kms_key_arn`, `aws_key` uses a key that AWS owns. There is no `off`: CloudWatch Logs always encrypts. | `string` | `"customer_key"` | No |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `secondary_cidr_blocks` | More IPv4 ranges, /16 to /28. AWS refuses `172.31.0.0/16`, and `10.0.0.0/16` next to a `cidr_block` in `10.0.0.0/15`. | `list(string)` | `[]` | No |
| `ipam` | `pool_id` for `cidr_block`, `secondary_pool_id` for the extra ranges. | `object({...})` | `null` | No |
| `ipv6` | `enabled` (`false`), `ipam_pool_id` and `cidr_block` for an own range, `egress_only_gateway` (`true`). | `object({...})` | `{}` | No |
| `nat` | `mode` (`none`), `elastic_ips_per_zone` (`1`), `allocation_ids`, `zone`, `public_tier`. See [NAT](#nat-and-fixed-addresses). | `object({...})` | `{}` | No |
| `network_acls` | Tier to `ingress` and `egress`, each a map of rules: `rule_number`, `action` (`allow`), `protocol` (`tcp`), `cidr_block` or `ipv6_cidr_block`, `from_port`, `to_port`, `icmp_type`, `icmp_code`. The lowest number wins. | `map(object({...}))` | `{}` | No |
| `gateway_endpoints` | `s3`, `s3express` and `dynamodb`, each with `enabled` (`false`), `policy`, and `ip_address_type` (`ipv4`, or `dualstack` when every tier has IPv6). | `object({...})` | `{}` | No |
| `flow_logs` | `traffic_type` (`ALL`), `max_aggregation_interval` (`600`), `log_format`, `include_regional_nat_gateway` (`true`), `cloudwatch`, `s3`, `firehose`. Fields under [Flow logs](#flow-logs). | `object({...})` | `{}` | No |
| `dhcp_options` | `domain_name`, `domain_name_servers` (`["AmazonProvidedDNS"]`), `ntp_servers`, `ipv6_address_preferred_lease_time`. | `object({...})` | `null` | No |
| `encryption_control` | `mode` (`monitor` or `enforce`), `exclusions`. | `object({...})` | `null` | No |
| `block_public_access_exclusion` | `mode` (`allow-bidirectional` or `allow-egress`), `tiers` (empty: the whole VPC). | `object({...})` | `null` | No |
| `alarms` | `create` (`false`), `sns_topic_arn`, `disabled`, `thresholds`. See [Alarms](#alarms). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | VPC ID. | No |
| `arn` | VPC ARN. | No |
| `cidr_block` | Main IPv4 range. For rules in `network/security-group`. | No |
| `cidr_blocks` | All IPv4 ranges, the main one first. For routes of other networks. | No |
| `ipv6_cidr_block` | IPv6 range, or null. | No |
| `availability_zones` | Zones that have a subnet, sorted. | No |
| `subnet_ids` | Tier to list of subnet IDs, sorted by zone. For databases, load balancers and compute. | No |
| `subnet_ids_by_zone` | Tier to zone to subnet ID. For modules that need one subnet in each zone. | No |
| `subnet_arns` | Tier to list of subnet ARNs. For `shares[*].resource_arns` of `security/ram`. | No |
| `route_table_ids` | `<tier>` or `<tier>-<zone>` to route table ID. For the `routes` input of the connection modules. | No |
| `nat_public_ips` | Public addresses of the NAT gateway, sorted by zone. For partners. | No |
| `nat_gateway_ids` | List with the NAT gateway ID, or empty. | No |
| `default_security_group_id` | The empty default security group. | No |
| `flow_log_group_name` | Log group name, or null. For `observability/cloudwatch/export`. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm. | No |

The keys of all maps and the length of all lists are known at plan, so they work in `for_each`. `subnet_ids` waits until
routes, network ACLs and endpoints exist, so that a server does not start without network.

## Cost

| Part | You pay |
| --- | --- |
| VPC, subnets, route tables, network ACLs, internet gateways, S3, S3 Express and DynamoDB endpoints | Nothing |
| `nat` | Each hour **for each zone**, also without traffic, and each GB. Three zones cost three times as much as `single_zone` |
| Elastic IPs | Each hour for each address, in use or not |
| Flow logs | Each GB that is written, and its storage. `REJECT` only, or S3, costs less |
| `encryption_control` | Each hour for a VPC with network interfaces, also in `monitor` |
| `alarms` | Each alarm. `nat_packet_drops` counts as three |

Prices: [VPC](https://aws.amazon.com/vpc/pricing/), [CloudWatch](https://aws.amazon.com/cloudwatch/pricing/).

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `cidr_block`, `ipam.pool_id` | **Replaces the VPC and everything in it** |
| A tier name, a zone or a range of a subnet | Replaces that subnet only. AWS refuses while something is in it |
| A new tier, a new zone, a new range in `secondary_cidr_blocks` | Only adds |
| `route_table_per_zone` | New route tables. Routes of other modules must be added again, so there is a gap |
| `nat.mode` | Replaces the gateway. Private tiers have no internet for some minutes |
| `nat.elastic_ips_per_zone` | In place |
| Any field of `flow_logs` except the retention and the role settings | Replaces the flow log, with a short gap |
| `name`, `application`, `environment` | New tags in place. The flow log group and roles are replaced, and the old logs are gone |
| `ipv6_subnet_numbers` of a tier with `assign_ipv6 = true` | Replaces the subnet |
| Rules in `network_acls` | In place, with a short gap for the changed rule |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `AddressLimitExceeded` | More than 5 Elastic IPs in the Region | Ask AWS for more |
| An error about the number of addresses of the gateway | More than 2 addresses with `single_zone` | Ask AWS for more, up to 8 |
| An error for NAT in one zone only | A few old zones do not support a regional NAT gateway | Use another zone |
| AWS refuses an extra range | AWS does not allow the pair, or a route already uses the range | See [the AWS table](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-cidr-blocks.html#add-cidr-block-restrictions) |
| No internet in a private tier | `nat.mode` is `none`, or the account blocks public access | Set `nat`, or `block_public_access_exclusion` |
| The database does not answer | The network ACL blocks the answers | Allow outbound ports 1024 to 65535 |
| No flow logs arrive in S3 or Firehose | The policy or role in the other account | See [Flow logs](#flow-logs) |
| `terraform destroy` waits at a subnet | Something outside this stack is still in it | Delete it first. The message names the subnet |

**Quotas** that you can reach, all adjustable: 5 VPCs and 5 Elastic IPs for each Region, 5 IPv4 ranges for each VPC, 20 rules
for each direction of a network ACL, 50 exclusions from blocked public access.
[All quotas](https://docs.aws.amazon.com/vpc/latest/userguide/amazon-vpc-limits.html).

**Blocked public access.** Create the exclusion before `account-settings/ec2` turns on the block. Otherwise the VPC
has no internet for that time.

### Sandbox test

`tests/sandbox` creates a VPC with one tier, then turns on almost every feature, and then goes from a regional NAT gateway to
one zone. It checks that the VPC, the first subnet and the address stay, and that `resource_name_dns` can be turned on and off in a
subnet that exists. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Give two zones of your Region: `-var sandbox_zone_a=us-east-1a -var sandbox_zone_b=us-east-1b`. Both must support a
  regional NAT gateway, and the Region must have S3 Express One Zone.
- It costs money while it runs: NAT gateways, public addresses and encryption controls.
- It works only in the normal `aws` partition, not in China or GovCloud.
- Not covered: IPAM, S3 and Firehose destinations, own addresses and `enforce`.
- The KMS key stays in "Pending deletion" for 7 days.

## AWS References

- Subnet ranges: <https://docs.aws.amazon.com/vpc/latest/userguide/subnet-sizing.html>
- Extra ranges: <https://docs.aws.amazon.com/vpc/latest/userguide/vpc-cidr-blocks.html>
- Regional NAT gateway: <https://docs.aws.amazon.com/vpc/latest/userguide/nat-gateways-regional.html>
- NAT metrics: <https://docs.aws.amazon.com/vpc/latest/userguide/metrics-dimensions-nat-gateway.html>
- Policies of gateway endpoints: <https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-access.html>
- Flow logs to S3: <https://docs.aws.amazon.com/vpc/latest/userguide/flow-logs-s3-permissions.html>
- Flow logs to Firehose in another account: <https://docs.aws.amazon.com/vpc/latest/userguide/firehose-cross-account-delivery.html>
- Encryption control: <https://docs.aws.amazon.com/vpc/latest/userguide/vpc-encryption-controls.html>
- Blocked public access: <https://docs.aws.amazon.com/vpc/latest/userguide/security-vpc-bpa-basics.html>
- Network address units: <https://docs.aws.amazon.com/vpc/latest/userguide/network-address-usage.html>
