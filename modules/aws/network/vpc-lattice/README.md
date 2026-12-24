# AWS VPC Lattice Module

VPC Lattice is a network service of AWS that lets apps call HTTP services, and open private databases, in other VPCs and
accounts by name, without connecting the networks to each other. Use it when several teams, VPCs or accounts share single
services or databases, and use peering, a transit gateway or a load balancer when you need whole networks or visitors from
the internet.

One call has up to three parts. Each is optional, but at least one must be set:

| Part | What it makes | Who usually owns it |
| --- | --- | --- |
| `service_network` | The network: which VPCs may call, and the outer check of who may call | Platform team |
| `services` | HTTP services: listeners, rules, targets, an own name, and the inner check | App team |
| `resource_gateways` | Doors to private databases, host names and addresses | Database team |

**With one account,** write all parts in one call: services and resources join the network by themselves. **With an account
for each team,** each team makes a call with its own part, and joins the shared network by its ARN.

With `service_network = {}` alone you get an empty network that checks every request and lets only this AWS account call.

### Architecture & Managed Resources

```mermaid
flowchart LR
  app[App in a VPC] --> vpc["VPC in the network: service_network.vpcs"]
  vpc --> sn[Service network]
  sn -->|joins by itself| svc["Service: services"]
  svc --> li[Listeners and rules] -->|forward| tg[Target groups] --> targets[Containers, servers, function, load balancer]
  sn -->|joins by itself| res["Resource: resource_gateways.resources"]
  res --> gw[Resource gateway] -->|security_group_ids| db[(Database, host name or address)]
  other["Services and resources from outside: other_services, other_resources"] --> sn
  svc -->|other_service_networks| net2[Network of another call or account]
  res -->|other_service_networks| net2
  sn -->|service_network_arn| ram[security/ram] --> accounts[Other accounts]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_vpclattice_service_network.this[0]`, `aws_vpclattice_auth_policy.service_network[0]` | With `service_network` | `service_network.auth_type`, `access`, `auth_policy_json` |
| `aws_vpclattice_service_network_vpc_association.this["<vpc>"]` | One per entry | `service_network.vpcs` |
| `aws_vpclattice_service.this["<service>"]`, `aws_vpclattice_auth_policy.service["<service>"]` | One per entry | `services` |
| `aws_vpclattice_listener.this["<service>/<listener>"]`, `aws_vpclattice_listener_rule.this["<service>/<listener>/<rule>"]` | One per entry | `services[*].listeners` |
| `aws_vpclattice_target_group.this["<service>/<group>"]`, `aws_vpclattice_target_group_attachment.this["<service>/<group>/<target>"]` | One per entry | `services[*].target_groups` |
| `aws_lambda_permission.this["<service>/<group>/<target>"]` | One per function | Targets of type `LAMBDA` |
| `aws_route53_record.service["<service>/A"]` and `/AAAA` | When asked | `services[*].custom_domain.route53` |
| `aws_vpclattice_resource_gateway.this["<gateway>"]` | One per entry | `resource_gateways` |
| `aws_vpclattice_resource_configuration.this["<resource>"]` and `.member["<resource>/<member>"]` | One per entry | `resource_gateways[*].resources` |
| `aws_vpclattice_domain_verification.this["<label>"]`, `aws_route53_record.verification["<label>"]` | One per entry | `domain_verifications` |
| `aws_vpclattice_service_network_service_association` and `..._resource_association` `.this["<label>"]` | With `service_network` | `join_service_network` |
| The same two, `.other_network["<label>/<network>"]` | One per entry | `other_service_networks` |
| The same two, `.other_service["<label>"]`, `.other_resource["<label>"]` | One per entry | `service_network.other_services`, `other_resources` |
| `module.log_group["<part>"]`, `aws_vpclattice_access_log_subscription` | When asked | `access_logs` |
| `module.alarms` | When asked | `alarms` |

#### When to use what

| You need | Use |
| --- | --- |
| Many apps in many VPCs or accounts call each other over HTTP, with a check of who calls | VPC Lattice, `services` |
| One database or address of another VPC or account | VPC Lattice, `resource_gateways` |
| VPCs with the same address ranges | VPC Lattice. Peering and a transit gateway cannot do it |
| Two VPCs that must reach each other on every port | `network/vpc-peering` |
| Many whole networks, also a VPN or an office | `network/transit-gateway` |
| Visitors from the internet | `network/load-balancer` or `network/cloudfront`. Lattice is private |
| An app in one VPC, for callers in that VPC | `network/load-balancer` |

#### Who joins which network

| You need | Use |
| --- | --- |
| Services and resources of this call in the network of this call | Nothing. They join by themselves |
| One of them stays out | `join_service_network = false` |
| One of them in a network of another call or account | `other_service_networks`, with the ID, or the ARN from another account |
| A service or resource of another call or account in this network | `service_network.other_services` or `other_resources`, with the ID or ARN |

- **Make each association once.** Either the owner of the service uses `other_service_networks`, or the owner of the network
  uses `other_services`, never both. AWS refuses the second one.
- **You cannot join two things that are both shared with you.** One of them must be yours.
- A label in `other_services` must not be a label of `services`, and the same for resources. So one label means one thing in
  the outputs.

#### Fields of the service network

| Field of `service_network` | Meaning |
| --- | --- |
| `auth_type`, `access`, `auth_policy_json` | See [Who may call](#who-may-call) |
| `vpcs[*].vpc_id` | A VPC of this account. A VPC can be in one network only |
| `vpcs[*].security_group_ids` | Which clients get in: inbound rules for the ports of the services and databases, from the clients. At most 5. **Required**, because the access check does not cover databases. `[]` lets in everything in the VPC |
| `vpcs[*].private_dns.enabled` | `true`: databases answer to their own names in this VPC |
| `vpcs[*].private_dns.preference` | `VERIFIED_DOMAINS_ONLY`: only names whose owner proved the domain. `ALL_DOMAINS`, `VERIFIED_DOMAINS_AND_SPECIFIED_DOMAINS` and `SPECIFIED_DOMAINS_ONLY` allow more |
| `vpcs[*].private_dns.domains` | Names for the two `SPECIFIED` choices, such as `*.db.example.com` |
| `other_services` | Label to ID or ARN |
| `other_resources` | Label to `id` (ID or ARN) and `private_dns_enabled` |

Lattice makes a hidden DNS zone for each private name. That zone answers for **everything** under the name in this VPC, so
allow only domains whose traffic belongs to Lattice.

#### Fields of a service

| Your app runs on | Target group |
| --- | --- |
| Lambda | `{ type = "LAMBDA", targets = { live = { id = module.fn.alias_arn } } }`. Use an alias, so that a new version needs no change here |
| ECS | `{ type = "IP", vpc_id = ... }` without targets. Give `target_group_arns["<service>/<group>"]` to the ECS service (`vpc_lattice_configurations`), which registers its tasks. `compute/ecs` has no input for it yet |
| EC2 with Auto Scaling | `{ type = "INSTANCE", vpc_id = ... }` without targets. Give the ARN to the Auto Scaling group as traffic source |
| Single servers | `{ type = "INSTANCE", vpc_id = ..., targets = { first = { id = "i-..." } } }` |
| Fixed addresses in a VPC | `{ type = "IP", vpc_id = ..., targets = { first = { id = "10.0.0.10" } } }` |
| Behind an internal load balancer | `{ type = "ALB", vpc_id = ..., targets = { alb = { id = module.alb.arn } } }` |

| Field of `target_groups` | Meaning |
| --- | --- |
| `type` | `INSTANCE`, `IP`, `LAMBDA` or `ALB` |
| `vpc_id` | VPC of the targets. Not for `LAMBDA` |
| `protocol` | How Lattice talks to the target: `HTTPS` (default), `HTTP` or `TCP`. Lattice does not check the certificate of the target, so a self-signed one is fine |
| `port` | 443, or 80 with `HTTP`. For `ALB` the port of its listener |
| `protocol_version` | `HTTP1` (default), `HTTP2` or `GRPC`. The last two only for `INSTANCE` and `IP`, behind HTTPS |
| `ip_address_type` | `IPV4` (default) or `IPV6`. Only for `IP` |
| `lambda_event_version` | `V2` (default) or `V1`, the format of the event. Only for `LAMBDA` |
| `targets` | Label to `id` and an own `port`. `LAMBDA` and `ALB` take one |
| `health_check` | `enabled`, `path` (`/`), `port`, `protocol`, `protocol_version` (`HTTP1`), `success_codes` (`200`), `interval_seconds` (30), `timeout_seconds` (5), `healthy_threshold` (5), `unhealthy_threshold` (2). Only for `INSTANCE` and `IP` |

Without `health_check`, Lattice checks `/` for `HTTP1` groups, with the protocol of the group, and nothing for `HTTP2`,
`GRPC` and `TCP`, as AWS does. If every target is unhealthy, Lattice sends the requests to all of them.

| Field of `listeners` | Meaning |
| --- | --- |
| `protocol`, `port` | `HTTPS` on 443 by default. `HTTP` is plain, on 80. `TLS_PASSTHROUGH` lets TLS end in your app, with a `TCP` group |
| `forward` | Group label to weight, 0 to 999. `{ old = 90, new = 10 }` sends 10 percent to a new version |
| `fixed_response` | 404 (default without `forward`) or 500, the only ones that AWS allows |
| `rules[*].priority` | 1 to 100. The lowest number is tried first |
| `rules[*].path_prefix`, `path_exact` | One of them. No wildcards. `path_case_sensitive` is `true` |
| `rules[*].method` | Such as `GET` |
| `rules[*].headers` | Header name to one of `exact`, `prefix`, `contains`, and `case_sensitive` (`false`). At most 5 |
| `rules[*].forward`, `fixed_response` | What to do. One of them |

A rule with a path, a method and headers needs all of them to match.

| Other field of a service | Meaning |
| --- | --- |
| `auth_type`, `access`, `auth_policy_json` | See [Who may call](#who-may-call) |
| `custom_domain` | Your own `name`, `certificate_arn` for HTTPS, and `route53.zone_id` if the module makes the DNS records. See [Own names](#own-names) |
| `idle_timeout_seconds` | Closes a connection without data: 60 (default) to 600 |
| `join_service_network`, `other_service_networks` | See [Who joins which network](#who-joins-which-network) |

#### Fields of a resource gateway

| Field of `resource_gateways` | Meaning |
| --- | --- |
| `vpc_id`, `subnet_ids` | The VPC of the databases, and at least 2 subnets in different zones |
| `security_group_ids` | 1 to 5. Their **outbound** rules say what the gateway may reach |
| `ip_address_type` | `IPV4` (default), `IPV6` or `DUALSTACK`. It must fit the subnets and the databases |
| `ipv4_addresses_per_eni` | 16 by default, 1 to 62. Taken from **each** subnet. One address carries 55,000 connections to the same target |
| `dns_resolution` | `PUBLIC` (default): names that the internet can resolve, also RDS names. `IN_VPC`: names of a private zone. `rds` works only with `PUBLIC` |
| `resources` | What is behind the gateway, by label. **A label can be used once in a call,** also with several gateways |

Each entry of `resources` has exactly one of these:

| You want to open | Use |
| --- | --- |
| An RDS or Aurora database | `rds = { arn = module.db.arn }`. AWS knows the names, readers and port. Clients keep the normal RDS name |
| Something else with a host name, such as a cache | `dns = { domain_name = "..." }` and `port_ranges` |
| One address, also in an office that the VPC reaches | `ip = { address = "10.0.0.10" }` and `port_ranges` |
| Several that belong together, such as brokers | `members = { b1 = { dns = ... }, b2 = { ip = ... } }` and `port_ranges` |

| Other field of `resources` | Meaning |
| --- | --- |
| `port_ranges` | Such as `["5432"]` or `["8000-8010"]`. TCP only. Not for `rds`. A member without its own takes the ones of the group |
| `custom_domain` | Your own `name` for `dns` and `ip`. `verification` is a label of `domain_verifications`; `verification_id` is an ID from elsewhere. See [Own names](#own-names) |
| `private_dns_enabled` | `null` (default) lets AWS decide, which is on if the resource has its own name. `false` turns the name off in every VPC. An entry of `other_service_networks` can have its own value |
| `allow_shareable_service_networks` | `true` allows networks that are marked as shareable, whose owner can pass the resource on to more accounts |
| `join_service_network`, `other_service_networks` | See [Who joins which network](#who-joins-which-network). Here an entry is `{ id, private_dns_enabled }` |

Without a network, one VPC can also open one resource with a `Resource` endpoint of `network/vpc-endpoint` and
`resource_arns`. It has a price per hour.

#### Names

| Thing | Name | Longest |
| --- | --- | --- |
| Service network | `<application>-<environment>-<name>` | 63 |
| Service, resource gateway, resource | The same, with `-<label>` | 40 |
| Member of a group | The same, with `-<resource>-<member>` | 40 |
| Target group | The same, with `-<service>-<group>-<hash>` | 128 |

Too long names, and names that are used twice in a call, fail at plan. Keep `application` and `name` short. Two calls in
one account and Region need different names.

#### Who may call

A request to a service passes three checks, and all three must say yes:

1. The IAM policy of the caller allows `vpc-lattice-svcs:Invoke`. Take `client_policies_json["<service>"]`.
2. The access of the network.
3. The access of the service.

The network and each service have their own `auth_type`, `access` and `auth_policy_json`. AWS denies everything when
`AWS_IAM` is on and no policy exists. So the module always writes one:

| `access` | Who may call |
| --- | --- |
| Empty | Roles and users of this account |
| `organization_id` | Every account of the organization |
| `account_ids` | These accounts. Write your own account too, if it should call |
| `principal_arns` | Only these roles and users. They must exist. AWS can refuse a role that is only seconds old: apply again |
| Several fields | Each of them. Only what you write counts |

- **Callers from other accounts need it twice:** in `service_network.access` and in `access` of the service.
- **`auth_type = "NONE"`** turns one check off: of the whole network, or of one service. The other check stays. The policy
  stays too, asleep, so that you can go back.
- **Databases and other resources have no such check.** Only these things protect them: the security groups of the VPC in
  the network, of the gateway and of the database, the share in `security/ram`, and the login of the database. The
  database sees the addresses of the gateway, not of the client.
- Policies need some minutes until they work.

For rules on paths, methods or VPCs use `auth_policy_json` instead of `access`:

```hcl
auth_policy_json = jsonencode({
  Version = "2012-10-17"
  Statement = [{
    Effect    = "Allow"
    Principal = { AWS = "arn:aws:iam::111122223333:role/shop-prod-reports" }
    Action    = "vpc-lattice-svcs:Invoke"
    Resource  = "*"
    Condition = { StringEquals = { "vpc-lattice-svcs:RequestMethod" = "GET" } }
  }]
})
```

#### How a client calls a service

With `AWS_IAM`, the client signs each request with its AWS credentials (Signature Version 4). The service name in the
signature is `vpc-lattice-svcs`, and the header `x-amz-content-sha256` must be `UNSIGNED-PAYLOAD`, because Lattice does
not check the signature of the body. A request without a signature gets status 403.

```python
import boto3, requests
from botocore import crt
from botocore.awsrequest import AWSRequest

url = "https://prices.example.com/today"
request = AWSRequest(method="GET", url=url, headers={"x-amz-content-sha256": "UNSIGNED-PAYLOAD"})
request.context["payload_signing_enabled"] = False
signer = crt.auth.CrtSigV4Auth(boto3.Session().get_credentials(), "vpc-lattice-svcs", "us-east-1")
signer.add_auth(request)
print(requests.get(url, headers=dict(request.prepare().headers)).text)
```

It needs `pip install boto3 awscrt requests`. AWS has
[examples for Java, Node.js and Go](https://docs.aws.amazon.com/vpc-lattice/latest/ug/sigv4-authenticated-requests.html).
If your apps cannot sign, use `auth_type = "NONE"` on the network **and** on the service, and limit the callers with
security groups.

#### Own names

**For a service:**

1. A certificate for the name with `security/acm`, in the same Region, with an RSA 2048 key. Lattice takes one certificate
   for each service, and supports no other key type. The certificate is the proof, there is no domain verification.
2. `custom_domain = { name, certificate_arn, route53 = { zone_id } }`. The module makes the alias records A and AAAA. Without
   `route53`, make an alias or CNAME record to `service_dns_names` yourself. `service_dns_zone_ids` is for an alias.

Each client must be able to resolve the name. A public zone always works, and the name points to addresses that only work
inside the network. A private zone must be associated with every VPC of the clients.

**For a resource** with `dns` or `ip`: a name such as `db.example.com` works in the VPC of the client when Lattice makes a DNS
zone there. By default it does so only for **proven** domains:

1. Add `domain_verifications` and apply. With `route53` the module makes the TXT record in your public zone. Without it, take
   the record from `domain_verification_records`.
2. Wait until `status` is `VERIFIED`: run `terraform plan`, and look at the output. Terraform does not wait for it.
3. Add the resource with `custom_domain`.

In one apply it can happen that the resource joins a network before the domain is proven, and then clients may get no DNS
name. Set `join_service_network = false`, apply, and remove it again in that case. A proven domain also covers all names
under it. Keep the TXT record: without it the proof ends. `rds` needs none of this: clients use the RDS name.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account, with the parts that the account owns: `providers = { aws = aws.<alias> }` |
| Use it from another account | Share `service_network_arn` with `security/ram`, and set `access`. See the steps below |
| Create it in another Region | Pass a provider of that Region |
| Copy it to other Regions | Not supported by AWS: a network and everything in it is in one Region. Call the module once for each Region |

**How a second account joins,** as in the complete example:

1. The network account shares `service_network_arn` with the second account, through `security/ram`.
2. **To offer something,** the second account calls this module with `services` or `resource_gateways`, and writes the ARN
   into `other_service_networks`.
3. **To call something,** the second account makes a `ServiceNetwork` endpoint with `network/vpc-endpoint`.
   `service_network.vpcs` takes only VPCs of the own account, because AWS lets only the owner of a VPC connect it. The
   endpoint has no price per hour, and also works from an office, over peering or a transit gateway.

The other way round also works: the second account shares `service_arns` or `resource_arns`, and the network account writes
them into `other_services` or `other_resources`.

- **Only accounts, not single roles, can get a share.** AWS shares Lattice only with accounts, OUs and organizations.
- **The module writes no resource policy** (`aws_vpclattice_resource_policy`). It must hold the same actions as the RAM
  permission, so RAM makes it unnecessary.
- If a share does not allow the association of a database, its RAM permission is old. AWS asks for version 2.
- Ending the share stops new associations. The ones that exist stay.
- Share a group, not its members. New members are there for everybody who has the group.
- Targets, functions, load balancers and RDS databases must be in the account and Region of the call.

#### Not covered

- **Whole address ranges** (type `CIDR`). They need an endpoint of type `Tunnel` in the VPC of the client, which
  `network/vpc-endpoint` does not have.

#### What this module cannot set

The Terraform provider has no argument for these settings (checked with 6.75.0 on 2026-12-23).

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Allow sharing of a network (`sharingConfig`), fixed for its life | Only when the network is created, in the console or with `aws vpc-lattice create-service-network --sharing-config` | Not needed. The AWS samples share networks that Terraform made without it |
| Longest time for one request (`maxRequestDurationSeconds`), 60 to 1800 seconds | `aws vpc-lattice update-service`, if your version of the CLI has the option | Keep 900 seconds, the default of AWS |
| Own domain for a group and its members (`groupDomain`) | `aws vpc-lattice create-resource-configuration --group-domain`, when it is created | Use single entries with `custom_domain` if clients need own names |
| Change `private_dns` of a VPC without replacing the association | `aws vpc-lattice update-service-network-vpc-association` | Choose it before apps use it |
| Change `dns_resolution` without replacing the gateway | `aws vpc-lattice update-resource-gateway` | Choose it before you share something |

#### What Terraform does not show

- Services and resources that other accounts added to the network, networks to which another account added yours, and
  endpoints of other accounts. The owner can see and remove them in the console.
- Targets that ECS or Auto Scaling registered.
- Whether targets are healthy. Look at the target group in the console. Lattice has no metric for it.

### Security & Compliance Guardrails

- **Every request to a service is checked by default,** and only this account may call. AWS itself starts with no check.
- **HTTPS everywhere by default,** from the client to Lattice and from Lattice to the target. Plain HTTP exists only where
  you write it. AWS uses TLS 1.2 or 1.3, and nobody can change that.
- **You write who gets in and what the gateway reaches.** `security_group_ids` has no default.
- **A resource opens only its own ports on one target,** and only one way: the database cannot start a connection to the
  clients. Public addresses are refused at plan.
- **Private DNS only for proven domains,** so that nobody can take over a name in your VPC.
- **Only this target group may invoke a function,** by its ARN.
- A `TLS_PASSTHROUGH` listener that nobody could use fails at plan, also when only the network would refuse it.
- The policy of the network has `Resource = "*"`. In this place it means the services of this network, nothing else.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has no switch. It refuses to delete a network or service that still has associations. |
| Backup and recovery | Not supported: Lattice holds no data. The code is the copy. Back up the databases behind it. |
| KMS encryption | The log groups use `kms_key_arn`, or a key of AWS with `encryption = "aws_key"`. Lattice stores no data of yours. |
| Encryption in transit | Services: HTTPS on both sides by default. Connections to databases are passed on as they are, so use TLS in the database. |
| Logs | Off by default. `access_logs` writes them for 3 days, with your key. See [Access logs](#access-logs). |
| Alarms and alerts | Off by default, see [Alarms](#alarms). AWS documents no EventBridge events for Lattice. |
| IAM | The module creates no role. `client_policies_json` allows only one service. Logs to Firehose use a service-linked role that AWS makes. |
| Public access | Off. Nothing in Lattice can be reached from the internet. |
| High availability | Regional, managed by AWS. A gateway needs 2 subnets. Put targets into at least 2 zones. |
| Secrets | None. Logins of databases stay in Secrets Manager. |
| Cost | Per hour, per GB and per request, see [Cost](#cost). |

#### Access logs

One setting for the whole call. `access_logs = { cloudwatch = { enabled = true } }` makes these log groups:

| Log group | Holds | Key in `log_group_names` |
| --- | --- | --- |
| `/aws/vendedlogs/vpc-lattice/<name>/service-network` | Everything that goes through the network | `service_network` |
| `/aws/vendedlogs/vpc-lattice/<name>/service-<service>` | Requests to one service, from every network | The label of the service |
| `/aws/vendedlogs/vpc-lattice/<name>/resources` | Connections to all resources of the call | `resource_gateways` |

- **A request through the network is written twice,** by the network and by the service. To pay once, leave a part out:
  `parts = ["service_network"]` for one place, `parts = ["services", "resource_gateways"]` for one log group per team.
- `types` counts for the network only: `SERVICE` for requests, `RESOURCE` for connections to resources.
- `s3` and `firehose` get the logs of every chosen part. They have their own encryption and their own key. Set them there. AWS
  adds the policy that the bucket needs by itself, if it is missing.

With `encryption = "customer_key"` and a log group, the policy of the key needs this statement. The complete example has it.

| Principal | Actions | Condition |
| --- | --- | --- |
| `logs.<region>.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | `kms:EncryptionContext:aws:logs:arn` like `arn:aws:logs:<region>:<account>:*` |

#### Alarms

All off by default. `alarms = { create = true, sns_topic_arn = ... }` makes the ones with a default threshold.

| Alarm | Watches | Default threshold |
| --- | --- | --- |
| `<service>_error_rate` | Percent of answers with a 5xx status in a minute, 3 of 5 | 5 |
| `<service>_rate_limited` | Requests that Lattice refused with 429, in 5 minutes | 1 |
| `<service>_request_timeouts` | Requests without an answer in time, in 5 minutes, 2 of 3 | None: set one |
| `<service>_latency_p99` | Milliseconds of the slowest 1 percent, 5 minutes, 3 times in a row | None: set one |
| `<service>_denied_requests` | Requests that a policy denied with 403, in 5 minutes, 2 of 3 | None: set one |
| `<service>_request_count` | Requests in one hour, for the cost | None: set one |
| `<service>_<group>_target_connection_errors` | Failed connections to the targets, in 5 minutes, 2 of 3 | None: set one |
| `<service>_<group>_target_connection_timeouts` | Connections that timed out, in 5 minutes, 2 of 3 | None: set one |
| `<service>_<group>_target_tls_errors` | TLS errors with the targets, in 5 minutes, 2 of 3 | None: set one |
| `<gateway>_gateway_port_allocation_errors` | Connections that failed because the gateway had no free port, in 5 minutes | 1 |
| `<gateway>_gateway_bytes_processed` | Bytes through the gateway in one hour, for the cost | None: set one |
| `<resource>_resource_packets_dropped` | Lost packets to one resource in 5 minutes, 3 times in a row | None: set one |
| `<resource>_resource_active_flows` | Most open connections to one resource in 5 minutes, 3 times in a row | None: set one |
| `<vpc>_vpc_packets_dropped` | Lost packets from one VPC to resources in 5 minutes, 3 times in a row | None: set one |
| `<vpc>_vpc_active_flows` | Most open connections from one VPC to resources in 5 minutes, 3 times in a row | None: set one |
| `<vpc>_vpc_bytes_processed` | Bytes between one VPC and resources in one hour, for the cost | None: set one |

- **A key in `thresholds` without a label counts for everything:** `latency_p99 = 500` for every service.
  `prices_latency_p99 = 2000` counts for the service `prices` only, and wins. `disabled` takes the same keys, and wins over
  `thresholds`.
- Target groups of type `LAMBDA` have no alarms. With `TLS_PASSTHROUGH` only the `target_` alarms have data.
- Lattice has no metric for a network itself. AWS sends the metrics of a gateway only to the account that owns it.
- AWS documents the dimensions `Service` and `TargetGroup`, but not whether their value is the ID or the name. The module uses
  the ID. **Send a few requests after the first apply and check that the alarms have data.**

#### Cost

- **Free:** the network, its VPCs, `ServiceNetwork` endpoints, target groups, and traffic between zones.
- **Each service:** per hour, also without requests, per GB, and per request above 300,000 in an hour. Its owner pays.
- **Each resource in a network:** per hour and per GB. The account of the network pays. The gateway costs per GB, and nothing
  per hour. A `Resource` endpoint costs per hour and per GB.
- **Access logs:** per GB. In a busy network they can cost more than Lattice.

[VPC Lattice pricing](https://aws.amazon.com/vpc/lattice/pricing/)

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet.

On 2026-12-23 none of the resources or arguments was marked deprecated in the provider schema, and VPC Lattice was on none of
the AWS maintenance, sunset or shutdown lists.

## Usage Examples

### Minimal Working Example

A network with one VPC, and one service that a function answers.

```hcl
module "lattice" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-lattice?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lattice"

  service_network = {
    vpcs = { app = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  services = {
    prices = {
      target_groups = { function = { type = "LAMBDA", targets = { live = { id = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-prices" } } } }
      listeners     = { https = { forward = { function = 100 } } }
    }
  }
}
```

An app team with its own account writes only its part:

```hcl
module "lattice" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-lattice?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lattice"

  services = {
    prices = {
      access                 = { organization_id = "o-exampleorgid" }
      target_groups          = { function = { type = "LAMBDA", targets = { live = { id = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-prices" } } } }
      listeners              = { https = { forward = { function = 100 } } }
      other_service_networks = { platform = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef0" }
    }
  }
}
```

And a database team:

```hcl
module "lattice" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-lattice?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lattice"

  resource_gateways = {
    databases = {
      vpc_id             = "vpc-0123456789abcdef0"
      subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      security_group_ids = ["sg-0123456789abcdef0"]

      resources = {
        orders = {
          rds                    = { arn = "arn:aws:rds:us-east-1:111122223333:cluster:shop-prod-orders" }
          other_service_networks = { platform = { id = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef0" } }
        }
      }
    }
  }
}
```

### Complete Production Example

The network account has the network, its VPC, the service `prices`, and the databases. A second account offers the service
`sales` in the same network, and calls the others through an endpoint. In real life the two accounts have two states.
`depends_on` is only there because the example has both in one: the share must exist first.

The function, load balancer, certificate, database and roles are placeholders. Use the outputs of your own modules there.

```hcl
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "reports"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lattice"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:*"] },
      ]
    }
  }

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lattice-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  kms_key_arn = module.kms.arn

  subnets = {
    app      = { type = "private", cidr_blocks = { "us-east-1a" = "10.20.16.0/20", "us-east-1b" = "10.20.32.0/20" } }
    database = { type = "isolated", cidr_blocks = { "us-east-1a" = "10.20.64.0/24", "us-east-1b" = "10.20.65.0/24" } }
  }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "app"
  description = "Apps that call services and databases"
  vpc_id      = module.vpc.id

  egress = {
    services = { prefix_list_id = module.lattice.prefix_list_id, from_port = 443 }
    postgres = { cidr_ipv4 = "129.224.0.0/17", from_port = 5432 }
  }
}

module "network_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "service-network"
  description = "Who in the VPC may use the service network"
  vpc_id      = module.vpc.id

  ingress = {
    services = { security_group_id = module.app_security_group.id, from_port = 443 }
    postgres = { security_group_id = module.app_security_group.id, from_port = 5432 }
  }
}

module "targets_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "prices"
  description = "Prices containers"
  vpc_id      = module.vpc.id

  ingress = { lattice = { prefix_list_id = module.lattice.prefix_list_id, from_port = 8443 } }
}

module "gateway_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "db-gateway"
  description = "Resource gateway to the databases"
  vpc_id      = module.vpc.id

  egress = {
    postgres = { security_group_id = module.database_security_group.id, from_port = 5432 }
    others   = { cidr_ipv4 = module.vpc.cidr_block, from_port = 1024, to_port = 65535 }
  }
}

module "database_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "database"
  description = "Orders database"
  vpc_id      = module.vpc.id

  ingress = { lattice = { security_group_id = module.gateway_security_group.id, from_port = 5432 } }
}

module "lattice" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-lattice?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lattice"
  tags        = { Team = "platform" }

  service_network = {
    auth_type = "AWS_IAM"
    access    = { organization_id = "o-exampleorgid" }

    vpcs = {
      main = {
        vpc_id             = module.vpc.id
        security_group_ids = [module.network_security_group.id]

        private_dns = {
          enabled    = true
          preference = "VERIFIED_DOMAINS_AND_SPECIFIED_DOMAINS"
          domains    = ["*.db.example.com"]
        }
      }
    }

    other_services = {
      billing = "arn:aws:vpc-lattice:us-east-1:444455556666:service/svc-0123456789abcdef0"
    }

    other_resources = {
      archive = {
        id                  = "arn:aws:vpc-lattice:us-east-1:444455556666:resourceconfiguration/rcfg-0123456789abcdef0"
        private_dns_enabled = false
      }
    }
  }

  services = {
    prices = {
      auth_type            = "AWS_IAM"
      idle_timeout_seconds = 120

      access = {
        account_ids    = ["111122223333"]
        principal_arns = ["arn:aws:iam::444455556666:role/shop-prod-reports"]
      }

      custom_domain = {
        name            = "prices.example.com"
        certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
        route53         = { zone_id = "Z0123456789ABCDEFGHIJ" }
      }

      target_groups = {
        containers = {
          type            = "IP"
          vpc_id          = module.vpc.id
          port            = 8443
          protocol        = "HTTPS"
          ip_address_type = "IPV4"

          health_check = {
            enabled             = true
            path                = "/health"
            port                = 8443
            protocol            = "HTTPS"
            protocol_version    = "HTTP1"
            success_codes       = "200-299"
            interval_seconds    = 15
            timeout_seconds     = 5
            healthy_threshold   = 3
            unhealthy_threshold = 2
          }
        }

        servers = {
          type             = "INSTANCE"
          vpc_id           = module.vpc.id
          port             = 50051
          protocol_version = "GRPC"
          targets          = { first = { id = "i-0123456789abcdef0" }, second = { id = "i-0123456789abcdef1", port = 50052 } }
        }

        function = {
          type                 = "LAMBDA"
          lambda_event_version = "V2"
          targets              = { live = { id = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-prices:live" } }
        }

        old-site = {
          type    = "ALB"
          vpc_id  = module.vpc.id
          targets = { alb = { id = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop-prod-site/0123456789abcdef" } }
        }
      }

      listeners = {
        https = {
          protocol = "HTTPS"
          port     = 443
          forward  = { containers = 90, function = 10 }

          rules = {
            grpc = {
              priority = 10
              headers  = { content-type = { prefix = "application/grpc" } }
              forward  = { servers = 100 }
            }

            old-paths = {
              priority            = 20
              path_prefix         = "/old"
              path_case_sensitive = false
              method              = "GET"
              forward             = { old-site = 100 }
            }

            blocked = {
              priority       = 30
              path_exact     = "/internal"
              headers        = { x-client = { exact = "test", case_sensitive = true }, user-agent = { contains = "bot" } }
              fixed_response = 404
            }
          }
        }

        admin = {
          port           = 8443
          fixed_response = 404
          rules          = { stock = { priority = 1, path_prefix = "/stock", forward = { function = 100 } } }
        }
      }

      join_service_network   = true
      other_service_networks = { partner = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef0" }
    }
  }

  resource_gateways = {
    databases = {
      vpc_id                 = module.vpc.id
      subnet_ids             = module.vpc.subnet_ids["database"]
      security_group_ids     = [module.gateway_security_group.id]
      ip_address_type        = "IPV4"
      ipv4_addresses_per_eni = 16
      dns_resolution         = "PUBLIC"

      resources = {
        orders = { rds = { arn = "arn:aws:rds:us-east-1:111122223333:cluster:shop-prod-orders" } }

        cache = {
          dns                  = { domain_name = "shop-prod-cache.example.cache.amazonaws.com", ip_address_type = "IPV4" }
          port_ranges          = ["6379"]
          custom_domain        = { name = "cache.example.com", verification = "company" }
          private_dns_enabled  = true
          join_service_network = true
        }

        legacy = {
          ip                               = { address = "10.20.64.20" }
          port_ranges                      = ["1521", "8000-8010"]
          custom_domain                    = { name = "legacy.example.org", verification_id = "dv-0123456789abcdef0" }
          allow_shareable_service_networks = true
          join_service_network             = false

          other_service_networks = {
            partner = { id = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef0", private_dns_enabled = false }
          }
        }

        kafka = {
          port_ranges = ["9098"]

          members = {
            b1 = { dns = { domain_name = "b-1.shop.example.kafka.us-east-1.amazonaws.com" } }
            b2 = { ip = { address = "10.20.65.30" }, port_ranges = ["9096", "9098"] }
          }
        }
      }
    }
  }

  domain_verifications = {
    company = {
      domain_name = "example.com"
      route53     = { zone_id = "Z0123456789ABCDEFGHIJ" }
    }
  }

  access_logs = {
    parts      = ["service_network", "services", "resource_gateways"]
    types      = ["SERVICE", "RESOURCE"]
    cloudwatch = { enabled = true, retention_in_days = 14 }
    s3         = { bucket_arn = "arn:aws:s3:::shop-prod-logs/lattice" }
    firehose   = { stream_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/shop-prod-logs" }
  }

  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["prices_servers_target_tls_errors", "legacy_resource_active_flows"]

    thresholds = {
      error_rate                     = 2
      rate_limited                   = 1
      request_timeouts               = 10
      latency_p99                    = 2000
      denied_requests                = 50
      prices_request_count           = 5000000
      target_connection_errors       = 20
      target_connection_timeouts     = 20
      target_tls_errors              = 20
      gateway_port_allocation_errors = 1
      gateway_bytes_processed        = 100000000000
      resource_packets_dropped       = 100
      resource_active_flows          = 500
      vpc_packets_dropped            = 100
      vpc_active_flows               = 500
      vpc_bytes_processed            = 100000000000
    }
  }
}

module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "service-network"

  shares = {
    service-network = {
      resource_arns = [module.lattice.service_network_arn]
      share_with    = ["444455556666"]
    }
  }
}

module "reports_lattice" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-lattice?ref=<version>"
  providers = { aws = aws.reports }

  application = "reports"
  environment = "prod"
  name        = "lattice"

  services = {
    sales = {
      access                 = { organization_id = "o-exampleorgid" }
      target_groups          = { function = { type = "LAMBDA", targets = { live = { id = "arn:aws:lambda:us-east-1:444455556666:function:reports-prod-sales:live" } } } }
      listeners              = { https = { forward = { function = 100 } } }
      other_service_networks = { shop = module.lattice.service_network_arn }
    }
  }

  depends_on = [module.ram]
}

module "reports_endpoint" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"
  providers = { aws = aws.reports }

  application = "reports"
  environment = "prod"
  name        = "shop"
  vpc_id      = "vpc-0123456789abcdef1"
  subnet_ids  = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3"]

  endpoints = {
    shop = {
      type               = "ServiceNetwork"
      service_network    = { arn = module.lattice.service_network_arn }
      security_group_ids = { clients = "sg-0123456789abcdef1" }
    }
  }

  depends_on = [module.ram]
}
```

The role of a client gets the policy from the module, and can be in `access` in the same apply:

```hcl
module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "app"
  description      = "App that calls the prices service."
  trusted_services = ["ec2.amazonaws.com"]
  inline_policies  = { call-prices = { json = module.lattice.client_policies_json["prices"] } }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Lowercase letters, digits and single hyphens. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. See [Names](#names) for the lengths. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `service_network` | `{ auth_type = "AWS_IAM", access = {}, auth_policy_json, vpcs = {}, other_services = {}, other_resources = {} }`. See [Fields of the service network](#fields-of-the-service-network). | `object({...})` | `null` | No |
| `services` | Label to `{ listeners, target_groups = {}, auth_type = "AWS_IAM", access = {}, auth_policy_json, idle_timeout_seconds = 60, custom_domain, join_service_network = true, other_service_networks = {} }`. Only `listeners` is required. See [Fields of a service](#fields-of-a-service). | `map(object({...}))` | `{}` | No |
| `resource_gateways` | Label to `{ vpc_id, subnet_ids, security_group_ids, ip_address_type = "IPV4", ipv4_addresses_per_eni = 16, dns_resolution = "PUBLIC", resources = {} }`. The first three are required. See [Fields of a resource gateway](#fields-of-a-resource-gateway). | `map(object({...}))` | `{}` | No |
| `domain_verifications` | Label to `{ domain_name, route53 = { zone_id } }`, for `custom_domain` of resources. | `map(object({...}))` | `{}` | No |
| `access_logs` | `{ parts = ["service_network", "services", "resource_gateways"], types = ["SERVICE", "RESOURCE"], cloudwatch = { enabled = false, retention_in_days = 3 }, s3 = { bucket_arn }, firehose = { stream_arn } }`. | `object({...})` | `{}` | No |
| `encryption` | Key of the log groups: `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | ARN of the key. Needed with `customer_key` while `access_logs.cloudwatch` is on. | `string` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`. See [Alarms](#alarms). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `service_network_id` | ID of the network. Used by `other_service_networks` in the same account. Null without a network. | No |
| `service_network_arn` | ARN of the network. Used by `security/ram`, `network/vpc-endpoint`, and `other_service_networks` in other accounts. Null without a network. | No |
| `service_ids` | Service to ID. Used by `service_network.other_services` of another call. | No |
| `service_arns` | Service to ARN. Used by `security/ram`, and by a network in another account. | No |
| `service_dns_names` | Service, also of `other_services`, to the name that AWS made. Used in the environment of clients. | No |
| `service_dns_zone_ids` | Service to the zone ID of that name. Used in your own alias record. | No |
| `target_group_arns` | `<service>/<group>` to ARN. Used by ECS services and Auto Scaling groups. | No |
| `client_policies_json` | Service to the IAM policy for callers. Used by `inline_policies` of `security/iam/role`. | No |
| `prefix_list_id` | Addresses of Lattice (IPv4). Used in rules of `network/security-group`, for targets and for clients. | No |
| `resource_gateway_ids` | Gateway to ID. | No |
| `resource_gateway_arns` | Gateway to ARN. | No |
| `resource_ids` | Resource to ID. Used by `service_network.other_resources` of another call. | No |
| `resource_arns` | Resource to ARN. Used by `security/ram`, by the `Resource` type of `network/vpc-endpoint`, and by a network in another account. | No |
| `resource_dns_names` | Resource, also of `other_resources`, to the name that AWS made in this network, and `<resource>/<network>` for other networks. Used in the environment of apps. | No |
| `domain_verification_records` | Label to `{ name, value, status }` of the TXT record. Used in your DNS. | No |
| `log_group_names` | Part to the name of its log group. Used by `observability/cloudwatch/export`. Empty when it is off. | No |
| `alarm_arns` | Alarm key to ARN. Used in a composite alarm. | No |

There is no single `id` and `arn`, because one call can make several main things.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name` | **Replaces everything in the call** |
| Removing `service_network` | Deletes the network and its associations. Services and gateways stay |
| `auth_type`, `access`, `auth_policy_json`, `idle_timeout_seconds`, `certificate_arn`, `tags` | In place |
| A label of `services`, `custom_domain.name` of a service | **Replaces the service. The name of AWS changes**, and clients that use it must change too. An own domain hides that |
| `vpcs[*].security_group_ids` | In place. **You cannot go back to `[]`**: AWS keeps at least one group. Give the entry a new label |
| `vpcs[*].vpc_id`, `private_dns`, a label | Replaces the association. Apps in that VPC lose the network for some minutes |
| `protocol`, `port` or name of a listener | Replaces the listener and its rules. Clients fail for a moment |
| `forward`, `fixed_response`, fields of a rule, `health_check` | In place |
| `type`, `vpc_id`, `port`, `protocol`, `protocol_version`, `ip_address_type` or `lambda_event_version` of a target group | A new group, then the listeners move to it, then the old one goes. The name of a group ends in a hash of these fields, so that both can exist |
| `id` or `port` of a target | Registers the new target, then removes the old one |
| A label of `resource_gateways`, every field of a gateway but `security_group_ids` and `resources` | **Replaces the gateway and everything behind it.** All clients lose the databases, and the ARNs change |
| `port_ranges`, `ip`, `allow_shareable_service_networks` of a resource | In place |
| `rds`, `dns`, `custom_domain`, a label or the kind of a resource, moving it to another gateway | Replaces that resource. Its ARN changes, and other accounts must associate it again |
| `domain_verifications[*].domain_name` | Replaces the verification, and every resource that uses it |
| `private_dns_enabled`, a network or a label in an association | Replaces that association |
| A destination, part or type of `access_logs` | Replaces that subscription. Turning `cloudwatch` off deletes the log groups and their logs |

- **A replacement can fail while another account or state still uses the thing,** and cuts its clients off if not. Add a new
  entry with another label, move the clients, then remove the old one.
- A new target group starts without the targets of ECS and Auto Scaling, until they register in the new ARN.
- A new label for the same VPC, service or resource can fail, because AWS allows the pair only once. Apply again, or remove
  it in one step and add it in the next.

### Destroy order

Terraform removes the associations of the call first, then the rest. Remove by hand or in their own code before that:
associations that other accounts or calls made, and endpoints. Only the owner of an endpoint can delete it, so ask the other
accounts first.

### Traps

- **A client needs outbound rules in its security group.** Services: `prefix_list_id`. Databases in a VPC of the network:
  `129.224.0.0/17`, a range that AWS owns for this. The complete example has both.
- **Open the security group of the targets for Lattice, not for the clients.** Requests come from `prefix_list_id`, on the
  port of the target and of the health check. The rule of a database names the group of the gateway.
- **The security groups of a VPC in the network cannot name a client by its group in another VPC.**
- **Only clients inside a VPC of the network can use it.** Traffic that comes in over peering, a transit gateway or a VPN
  needs a `ServiceNetwork` endpoint.
- **Some zones have no Lattice:** `use1-az3`, `usw1-az2`, `apne1-az3`, `euw1-az4`, `cac1-az3` and `ilc1-az2`. The client and
  the gateway need a common zone when the client uses an endpoint.
- **`TLS_PASSTHROUGH` cannot check who calls,** because Lattice cannot read a signature inside TLS. It needs
  `auth_type = "NONE"`, or an own policy that allows `vpc-lattice-svcs:Connect` without a signature, on the service and on
  every network that it joins.
- **A connection to a service lives 10 minutes at most.** WebSockets work only with `TLS_PASSTHROUGH`, inside this limit. A
  connection to a resource ends after 350 seconds without data: use TCP keepalive.
- **A function gets at most 6 MB.** An HTTPS load balancer as target must have the same certificate as the service.
- **Two rules cannot swap their priority in one apply.** AWS refuses a number that is in use. Use a free number in between.
- **Plan the addresses.** With the default a gateway takes 16 addresses in each subnet, and AWS can add interfaces.
- **Only RDS works by ARN,** and only a database that is not public.
- **DNS servers in a DHCP option set** reach a gateway with `IN_VPC` only after 24 hours.
- **A role that you delete and make again** loses access, although its ARN is the same. Apply again.
- **Quotas**, for each Region ([VPC Lattice quotas](https://docs.aws.amazon.com/vpc-lattice/latest/ug/quotas.html)). AWS can
  raise these: 50 networks, 2,000 services, 500 target groups, 2,000 resources, 5 domain verifications; 500 VPCs, 500
  services, 500 resources and 200 endpoints for each network; 2 listeners and 10 target groups for each service, 10 rules for
  each listener, 1,000 targets for each group; 10,000 requests per second and 10 Gbps for each service and zone; 500 gateways
  for each VPC, 60 members for each group. Fixed: 1 network for each VPC, 5 security groups for each VPC, 10 KB for each auth
  policy.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| Status 403 | One of the three checks says no, or there is no signature | `authDeniedReason` in the access logs says `Service`, `Network` or `Identity` |
| Status 404 | No rule matches, or the service is not in this network | Add `forward`, or join the network |
| Status 500, 502 or 504 | Lattice does not reach the target, or gets no answer | `failureReason` in the access logs, and the security group of the targets |
| Every HTTPS call to the own name fails | The certificate does not cover the name | A certificate with this name, or one level of wildcard |
| Timeout | A security group: client, VPC in the network, gateway or database | Check all of them. `resource_packets_dropped` shows it |
| A database name does not resolve, or gives the old address | Private DNS is off, the domain was not proven when the resource joined, or the client is in the VPC of the gateway, where Lattice makes no zone | See [Own names](#own-names), or connect directly there |
| `ConflictException` for a VPC | The VPC is already in a network | Use an endpoint for the second network |
| `rds` is refused | The database is public, or in another account | Use `dns`, or make the gateway in that account |
| Not enough free addresses | The subnets are too small | A lower `ipv4_addresses_per_eni`, or other subnets |

### Sandbox test

`tests/sandbox` makes a VPC and a security group, a second call with a service and a resource, then a call with all three
parts, logs and alarms that takes them in, and at last removes most of it, replaces a target group and turns the checks off.
How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Set `sandbox_zone` and `sandbox_second_zone` to two zones of the Region, with `-var`. Not one of the zones above.
- It sends no request, and does not cover RDS, a proven domain, an own name of a service, functions, load balancers, sharing
  or other accounts.
- It answers what is open: whether AWS accepts both log types in one log group, and access logs of a single resource.

## AWS References

- Service networks: https://docs.aws.amazon.com/vpc-lattice/latest/ug/service-networks.html
- Associations: https://docs.aws.amazon.com/vpc-lattice/latest/ug/service-network-associations.html
- Security groups: https://docs.aws.amazon.com/vpc-lattice/latest/ug/security-groups.html
- Auth policies: https://docs.aws.amazon.com/vpc-lattice/latest/ug/auth-policies.html
- Sharing: https://docs.aws.amazon.com/vpc-lattice/latest/ug/sharing.html
- Services: https://docs.aws.amazon.com/vpc-lattice/latest/ug/services.html
- Target groups: https://docs.aws.amazon.com/vpc-lattice/latest/ug/target-groups.html
- Health checks: https://docs.aws.amazon.com/vpc-lattice/latest/ug/target-group-health-checks.html
- Listeners and rules: https://docs.aws.amazon.com/vpc-lattice/latest/ug/listeners.html
- TLS listeners: https://docs.aws.amazon.com/vpc-lattice/latest/ug/tls-listeners.html
- Own domain of a service: https://docs.aws.amazon.com/vpc-lattice/latest/ug/service-custom-domain-name.html
- Certificates: https://docs.aws.amazon.com/vpc-lattice/latest/ug/service-byoc.html
- Resource gateways: https://docs.aws.amazon.com/vpc-lattice/latest/ug/resource-gateway.html
- Resource configurations: https://docs.aws.amazon.com/vpc-lattice/latest/ug/resource-configuration.html
- Domain verification: https://docs.aws.amazon.com/vpc-lattice/latest/ug/create-and-verify.html
- Endpoints to resources: https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-access-resources.html
- Access logs: https://docs.aws.amazon.com/vpc-lattice/latest/ug/monitoring-access-logs.html
- Metrics: https://docs.aws.amazon.com/vpc-lattice/latest/ug/monitoring-cloudwatch.html
