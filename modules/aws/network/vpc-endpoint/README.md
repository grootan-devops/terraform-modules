# AWS VPC Endpoint Module

Private paths from your VPC to AWS services, partner services and resources of other accounts, without internet or NAT.
It creates the endpoints that have a network interface and, for most types, an hourly price: `Interface`,
`GatewayLoadBalancer`, `Resource` and `ServiceNetwork`. It can also create the EC2 Instance Connect endpoint.

The free gateway endpoints for S3 and DynamoDB are not here: `network/vpc` creates them (`gateway_endpoints`).

With only the required inputs it creates nothing. Add entries to `endpoints`. Each endpoint then has private DNS where
the service has a private name, and a policy that allows only your own account.

### Architecture & Managed Resources

```mermaid
flowchart LR
  eps[endpoints] --> ep["aws_vpc_endpoint.this[key]"]
  vpc[vpc_id, subnet_ids] --> ep
  sgin[security_group] --> sg[module.security_group]
  sg -->|security_group_ids| ep
  eice[instance_connect] --> ic[aws_ec2_instance_connect_endpoint.this]
  eice --> icsg[module.instance_connect_security_group]
  icsg -->|security_group_ids| ic
  note[notifications] --> n["aws_vpc_endpoint_connection_notification.this[key]"]
  ep -->|vpc_endpoint_id| n
  al[alarms] --> alm[module.alarms]
  ep --> alm
  ep --> out[ids, arns, dns_entries]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_vpc_endpoint.this["<key>"]` | One per entry | `endpoints` |
| `module.security_group[0]` (`network/security-group`) | When an Interface or ServiceNetwork endpoint has no own group and `security_group.ids` is empty | `security_group` |
| `aws_ec2_instance_connect_endpoint.this[0]` | When asked | `instance_connect` |
| `module.instance_connect_security_group[0]` | With `instance_connect` without `security_group_ids` | `instance_connect` |
| `aws_vpc_endpoint_connection_notification.this["<key>"]` | One per Interface and GatewayLoadBalancer endpoint | `notifications` |
| `module.alarms` (`observability/cloudwatch/alarm`) | When asked | `alarms` |

Each endpoint has the `Name` tag `<application>-<environment>-<name>-<key>`.

#### Choosing inputs

| You need | Use |
| --- | --- |
| An AWS service, such as SSM or ECR | `{ service = "ssm" }` |
| A partner or own service behind PrivateLink | `{ service_name = "com.amazonaws.vpce...." }` |
| An AWS service in another Region | `service` and `service_region` |
| A firewall or other appliance behind a Gateway Load Balancer | `type = "GatewayLoadBalancer"`, `service_name`, one subnet |
| A database or address that another account shares | `type = "Resource"`, `resource_configuration` |
| A VPC Lattice service network that another account shares | `type = "ServiceNetwork"`, `service_network` |
| SSH or RDP to instances without a public address | `instance_connect` |
| S3 or DynamoDB from inside the VPC | `network/vpc`, `gateway_endpoints`. It is free |
| S3 from your offices over VPN or Direct Connect | `{ service = "s3" }` here, and the gateway endpoint in `network/vpc` |

#### Fields of an endpoint

| Field | Meaning | Default |
| --- | --- | --- |
| `type` | `Interface`, `GatewayLoadBalancer`, `Resource` or `ServiceNetwork` | `Interface` |
| `service` | Short AWS name. The module builds `com.amazonaws.<region>.<service>` | None |
| `service_name` | Full name, used as it is | None |
| `service_region` | Region of the service, Interface only | Region of the provider |
| `resource_configuration` | `{ arn = ... }`, for `Resource` | None |
| `service_network` | `{ arn = ... }`, for `ServiceNetwork` | None |
| `subnet_ids` | Own subnets of this endpoint | `subnet_ids` of the module |
| `security_group_ids` | Own groups by a label | The group of the module or `security_group.ids` |
| `policy` | Endpoint policy as JSON, Interface only | See [Endpoint policy](#endpoint-policy) |
| `default_policy` | `false` sends no policy when `policy` is not set | `true` |
| `private_dns.enabled` | Private DNS on or off | See [Private DNS](#private-dns) |
| `private_dns.inbound_only` | S3 only: private DNS only for on-premises traffic | `true` in the own Region |
| `private_dns.preference`, `.domains` | `Resource` and `ServiceNetwork` with private DNS on | `VERIFIED_DOMAINS_ONLY` |
| `ip_address_type` | `ipv4`, `dualstack` or `ipv6`. The subnets and the service must support it | AWS decides |
| `dns_record_ip_type` | `ipv4`, `dualstack`, `ipv6` or `service-defined`, Interface only | AWS decides |
| `fixed_ips` | Label to `{ subnet_id, ipv4, ipv6 }`, Interface only | AWS picks addresses |
| `auto_accept` | Accepts the connection, only for a service of the same account | Not set |

Use one subnet in each Availability Zone, two or more for production. AWS refuses two subnets of the same zone.

#### Service names

- `service = "ssm"`, `"ssmmessages"`, `"logs"`, `"ecr.api"`, `"ecr.dkr"`, `"sts"`, `"secretsmanager"`, `"kms"`, `"s3"`.
  The [list of AWS](https://docs.aws.amazon.com/vpc/latest/privatelink/aws-services-privatelink-support.html) has them all.
- Some names have another form. Give them in `service_name`: `com.amazonaws.iam` and `com.amazonaws.route53` (no
  Region), `aws.api.<region>.<service>`, `aws.sagemaker.<region>.notebook`. In the China Regions some names start with
  `cn.`: give the full name there.
- **Another Region:** `service_region` works only for the
  [services that support it](https://docs.aws.amazon.com/vpc/latest/privatelink/aws-services-cross-region-privatelink-support.html)
  and for endpoint services with `supported_regions`. Whoever applies needs the permission `vpce:AllowMultiRegion`, and
  no SCP may deny it.
- Partner services: the owner must allow your account first, and often must accept the connection.

The module looks up each Interface service in AWS at plan (`data.aws_vpc_endpoint_service`). The lookup says whether the
service has a private DNS name and supports policies. A wrong name, or a partner that did not allow you, fails here.

#### Endpoint policy

A policy limits who can use the endpoint and for what. It gives no permission by itself: IAM must still allow it.

Without `policy`, an Interface endpoint of a service that supports policies gets this:

| Case | Allows |
| --- | --- |
| Without `organization_id` | Principals of this account |
| With `organization_id` | Principals of the organization |
| `sts` | Also `AssumeRoleWithSAML` and `AssumeRoleWithWebIdentity` for roles of the account or organization |
| `execute-api`, `appsync-api`, `cognito-idp`, `cognito-identity` | **No policy is sent** (full access) |
| Services without policy support, such as most partner and own services | No policy is sent |

The resources are not limited, because AWS services read buckets and documents that AWS owns.

**Side effects of the default. Read this before you use it.**

- **Calls without AWS credentials are refused:** an anonymous S3 request, or a URL signed with the credentials of another
  account.
- **Buckets that AWS owns** hold ECR image layers, SSM agent files and Linux packages. If an S3 Interface endpoint serves
  your VPC (`private_dns.inbound_only = false`), those downloads can be refused. Keep the gateway endpoint of
  `network/vpc` for the VPC, or give your own `policy`.
- **Credentials of other accounts are refused**, such as keys that a partner gave you. Give your own `policy`.
- **Central endpoints:** set `organization_id`, or the other accounts are refused.
- **STS:** the extra statement keeps sign-in with OIDC and SAML working, such as IAM roles for service accounts on EKS
  ([AWS example](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_sts_vpc_endpoint_policies.html)).
- **API Gateway, AppSync and Cognito** get no default, because their clients often send a token or nothing, which AWS
  treats as anonymous ([API Gateway](https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-vpc-endpoint-policies.html),
  [Cognito](https://docs.aws.amazon.com/cognito/latest/developerguide/vpc-interface-endpoints.html)). Give your own
  `policy` to limit them.
- Another service whose clients call without credentials: `default_policy = false`.

To go from the default back to full access, set `policy` to a full access policy. `default_policy = false` on an existing
endpoint sends nothing, and AWS keeps the old policy.

#### Private DNS

With private DNS, the normal name of the service, such as `ssm.us-east-1.amazonaws.com`, leads to your endpoint. No app
needs a change. The VPC needs DNS support and DNS hostnames (`network/vpc` turns both on).

| Type | Default |
| --- | --- |
| Interface | On when the service has a private DNS name, else off |
| Resource, ServiceNetwork | Off. `private_dns = { enabled = true }` turns it on; a change replaces the endpoint |
| GatewayLoadBalancer | Not supported by AWS |

- A partner service whose domain is not verified yet: `private_dns = { enabled = false }`.
- **S3:** private DNS is only for the inbound resolver by default (`inbound_only = true`). The VPC then uses the free
  gateway endpoint, and your offices use this endpoint. **The gateway endpoint must exist first**, or AWS refuses. With
  `module.vpc.subnet_ids` of `network/vpc` the order is right by itself.
- Without a gateway endpoint, set `inbound_only = false`, and remember the side effects of the policy.
- AWS refuses two endpoints of the same service with private DNS in one VPC.

#### Central endpoints for many VPCs

One hub VPC holds the endpoints, and other VPCs reach them over a transit gateway. You pay the endpoints once.

1. In the hub, turn private DNS off for each endpoint, and allow the ranges of the other VPCs.
2. Make a private zone with the name of the service, and an alias record to the endpoint.
3. Connect the VPCs with `network/transit-gateway/hub` and `network/transit-gateway/vpc-attachment`, with routes in both
   directions.

```hcl
module "endpoints" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application     = "platform"
  environment     = "prod"
  name            = "central"
  vpc_id          = module.hub_vpc.id
  subnet_ids      = module.hub_vpc.subnet_ids["private"]
  organization_id = "o-exampleorgid"

  security_group = {
    allowed_cidr_blocks = { hub = "10.0.0.0/16", spoke = "10.1.0.0/16" }
  }

  endpoints = {
    ssm = { service = "ssm", private_dns = { enabled = false } }
  }
}

module "ssm_zone" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  application = "platform"
  environment = "prod"
  name        = "ssm"
  kms_key_arn = module.dns_key.arn

  zone = {
    domain_name = "ssm.us-east-1.amazonaws.com"
    type        = "private"
    vpc_ids     = { hub = module.hub_vpc.id, spoke = module.spoke_vpc.id }
  }
}

resource "aws_route53_record" "ssm" {
  zone_id = module.ssm_zone.id
  name    = "ssm.us-east-1.amazonaws.com"
  type    = "A"

  alias {
    name                   = module.endpoints.dns_entries["ssm"][0].dns_name
    zone_id                = module.endpoints.dns_entries["ssm"][0].hosted_zone_id
    evaluate_target_health = true
  }
}

module "spoke_attachment" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "spoke"
  transit_gateway_id = module.transit_gateway.id
  vpc_id             = module.spoke_vpc.id
  subnet_ids         = module.spoke_vpc.subnet_ids_by_zone["private"]

  routes = {
    route_table_ids         = module.spoke_vpc.route_table_ids
    destination_cidr_blocks = ["10.0.0.0/16"]
  }
}
```

- `module.dns_key` is a `security/kms` key in `us-east-1`, which `route53/zone` needs.
- The hub VPC needs its own attachment with routes back to the spoke ranges. The hub must accept each attachment, and
  its route tables must connect the two.
- The first entry of `dns_entries` is used as the Regional name, as in the examples of the provider.
- **A spoke in another account:** call `route53/zone` and the record there, with the VPC of that account. `route53/zone`
  cannot add a VPC of another account to a zone.
- S3 has many names under its own domain (bucket names). The zone then also needs a `*` record.

#### Security group

One group for all endpoints of the call. It allows only inbound 443, only from what you name, and no outbound traffic.

- `security_group = { allowed_cidr_blocks = { vpc = module.vpc.cidr_block } }`. The keys are yours; the values may be
  new in the same apply.
- Or `security_group = { ids = { web = module.sg.id } }`, and the module makes none.
- A `Resource` endpoint listens on the port of the resource, such as 5432. It needs its own `security_group_ids` or
  `security_group.ids`. So does a `ServiceNetwork` endpoint that serves other ports than 443.

#### Instance Connect

- AWS allows one EC2 Instance Connect endpoint per VPC and five per Region, with 20 open connections each.
- The group of the module allows only outbound traffic on `ports` to your targets. The instances must allow the group
  in `instance_connect_security_group_id`.
- Who may connect is IAM: `ec2-instance-connect:OpenTunnel` on `instance_connect_endpoint_arn`.
- `preserve_client_ip` is off: instances see the address of the endpoint. On, their group must allow the address of
  each client, and only IPv4 works.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each VPC: `providers = { aws = aws.<alias> }`. In a subnet that is shared with you, AWS does not let you create endpoints: the VPC owner does it |
| Use it from another account | Over a transit gateway or peering, see [Central endpoints](#central-endpoints-for-many-vpcs), with `organization_id`. In shared subnets the accounts use the endpoints of the owner |
| Create it in another Region | `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not needed: one call for each Region, or `service_region` for a service of another Region |

`Resource` and `ServiceNetwork` endpoints for another account: the owner shares with `security/ram`, you accept if AWS
asks, and then give the full ARN.

#### Argument coverage

Every argument of `aws_vpc_endpoint` and `aws_ec2_instance_connect_endpoint` in `hashicorp/aws` v6.75.0.

| Argument | Input |
| --- | --- |
| `vpc_id`, `subnet_ids`, `security_group_ids` | `vpc_id`, `subnet_ids`, `security_group` |
| `vpc_endpoint_type`, `service_name`, `service_region`, `resource_configuration_arn`, `service_network_arn` | `endpoints[*]` |
| `policy`, `private_dns_enabled`, `dns_options`, `ip_address_type`, `subnet_configuration`, `auto_accept` | `endpoints[*]` |
| `route_table_ids` | Gateway endpoints: `network/vpc` |
| `tags` | `tags` and the governance tags |
| `region`, `timeouts` | Not inputs: pass a provider; the provider defaults are enough |
| Instance Connect: `subnet_id`, `security_group_ids`, `preserve_client_ip`, `ip_address_type` | `instance_connect` |

**Not covered:** endpoints of type `Tunnel` (only for clients that send GENEVE), Route 53 Profile associations, the
association resources of the provider (the module sets subnets and groups on the endpoint).

#### What this module cannot set

Checked with `hashicorp/aws` 6.75.0 on 2026-12-23.

| Setting | How to set it |
| --- | --- |
| "Private DNS only for inbound endpoint" for DynamoDB. The provider sends it only for S3 | Console or `aws ec2 modify-vpc-endpoint` |

### Security & Compliance Guardrails

- **Nothing is open by default.** The group allows only what you name, and only 443.
- **Only your account or organization** by default, see [Endpoint policy](#endpoint-policy) and its exceptions.
- **The default group of the VPC is never used:** every endpoint that has groups gets an explicit one.
- **Wrong input fails at plan:** a gateway type, two targets, a policy on a type without policies, a subnet count that
  AWS refuses, a group that nothing uses.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not supported by AWS for endpoints. |
| Backup and recovery | Not applicable: no data. The code creates it again. A new endpoint has new addresses and names. |
| KMS encryption | Not applicable: nothing is stored, so there is no key input. |
| Encryption in transit | The traffic stays on the AWS network. TLS is between your client and the service; AWS service APIs use HTTPS. |
| Logs | Not supported: endpoints write no logs. Use the flow logs of `network/vpc`. CloudTrail records the API calls. |
| Alarms and alerts | Off by default: `alarms`, and `notifications` for connection events. |
| IAM | No role. The default endpoint policy allows only your account or organization; `policy` replaces it. |
| Public access | None: the interfaces have private addresses. The Instance Connect endpoint is reached through AWS with IAM. |
| High availability | One interface per subnet. Give subnets in two or more zones. |
| Secrets | None. |
| Cost | Nothing without `endpoints`. See [Cost](#cost). |

#### Alarms

Off by default. `alarms = { create = true, sns_topic_arn = ... }`. Keys are `<endpoint key>_<alarm>`.

| Key | For | Metric | Default threshold |
| --- | --- | --- | --- |
| `<key>_packets_dropped` | Interface, GatewayLoadBalancer | `AWS/PrivateLinkEndpoints` `PacketsDropped` | 1 in each of 3 periods of 5 minutes |
| `<key>_rst_packets_received` | Interface, GatewayLoadBalancer | `AWS/PrivateLinkEndpoints` `RstPacketsReceived` | None: only with a threshold. Same Region only |
| `<key>_packets_dropped` | Resource, ServiceNetwork | `AWS/VpcLattice` `PacketsDropped` | 1 in each of 3 periods of 5 minutes |

#### Notifications

`notifications = { sns_topic_arn = ... }` sends `Connect`, `Accept`, `Reject` and `Delete` events of the Interface and
GatewayLoadBalancer endpoints. The topic must be in the same Region, and must allow `vpce.amazonaws.com` to publish. A
topic with your own key also needs `kms:GenerateDataKey` and `kms:Decrypt` for `vpce.amazonaws.com` in the key policy.
The complete example shows both.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 PrivateLink was on none of the AWS maintenance, sunset or shutdown lists.

The role that applies also needs `ec2:DescribeVpcEndpointServices`.

#### Cost

| Item | Billed |
| --- | --- |
| Interface and GatewayLoadBalancer endpoint | Per hour for each zone, and per GB. Cross-Region traffic is extra |
| Resource endpoint | Per hour, and per GB |
| ServiceNetwork endpoint | No hourly price for the endpoint; the resources in the network per hour, and per GB |
| Instance Connect endpoint | No charge of its own; data between zones is billed |
| Alarms | Per alarm |

Prices: [PrivateLink](https://aws.amazon.com/privatelink/pricing/), [VPC Lattice](https://aws.amazon.com/vpc/lattice/pricing/).

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "us-east-1"
}

module "endpoints" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "network"

  vpc_id     = "vpc-0123456789abcdef0"
  subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]

  security_group = {
    allowed_cidr_blocks = { vpc = "10.0.0.0/16" }
  }

  endpoints = {
    ssm         = { service = "ssm" }
    ssmmessages = { service = "ssmmessages" }
  }
}
```

### Complete Production Example

Every input, in one account. It creates a VPC with the S3 gateway endpoint, security groups, an encrypted
topic and every endpoint type.

**Replace the placeholders before you apply:** the two partner service names, the resource configuration ARN, the service
network ARN and the organization ID exist only in your AWS Organizations or at your partner. The secrets policy names
the same organization.

These cannot be combined: `security_group.ids` with `security_group.allowed_*`; `instance_connect.security_group_ids`
with `instance_connect.target_*`; `service` with `service_name`.

```hcl
provider "aws" {
  region = "us-east-1"
}

data "aws_caller_identity" "current" {}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "us-east-1a" = "10.0.10.0/24", "us-east-1b" = "10.0.11.0/24" }
    }
    inspection = {
      type        = "isolated"
      cidr_blocks = { "us-east-1a" = "10.0.20.0/28" }
    }
    admin = {
      type        = "private"
      cidr_blocks = { "us-east-1a" = "10.0.30.0/28" }
    }
  }

  gateway_endpoints = {
    s3 = { enabled = true }
  }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "app"
  vpc_id      = module.vpc.id

  egress = {
    vpc = { cidr_ipv4 = "10.0.0.0/16", from_port = 443 }
  }
}

module "database_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-db-endpoint"
  vpc_id      = module.vpc.id

  ingress = {
    app = { security_group_id = module.app_security_group.id, from_port = 5432 }
  }
}

module "topic_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "network-events"

  service_principals = {
    vpce = {
      service         = "vpce.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [data.aws_caller_identity.current.account_id]
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [data.aws_caller_identity.current.account_id]
    }
  }
}

module "topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "network-events"
  kms_key_arn = module.topic_key.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:us-east-1:${data.aws_caller_identity.current.account_id}:alarm:*"
  }

  policy_statements = {
    AllowPrivateLink = {
      actions            = ["SNS:Publish"]
      service_principals = ["vpce.amazonaws.com"]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [data.aws_caller_identity.current.account_id] },
      ]
    }
  }
}

data "aws_iam_policy_document" "secrets" {
  statement {
    actions   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
    resources = ["arn:aws:secretsmanager:us-east-1:${data.aws_caller_identity.current.account_id}:secret:shop/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalOrgID"
      values   = ["o-exampleorgid"]
    }
  }
}

module "endpoints" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "network"

  tags = {
    Team = "platform"
  }

  vpc_id          = module.vpc.id
  subnet_ids      = module.vpc.subnet_ids["private"]
  organization_id = "o-exampleorgid"

  security_group = {
    allowed_cidr_blocks        = { vpc = module.vpc.cidr_block }
    allowed_ipv6_cidr_blocks   = { lab = "2001:db8:1234:1a00::/56" }
    allowed_security_group_ids = { app = module.app_security_group.id }
    allowed_prefix_list_ids    = { offices = "pl-0123456789abcdef0" }
  }

  endpoints = {
    ssm         = { service = "ssm" }
    ssmmessages = { service = "ssmmessages" }
    ecr_api     = { service = "ecr.api" }
    ecr_dkr     = { service = "ecr.dkr" }
    logs        = { service = "logs" }
    sts         = { service = "sts" }

    secrets = {
      service            = "secretsmanager"
      policy             = data.aws_iam_policy_document.secrets.json
      ip_address_type    = "ipv4"
      dns_record_ip_type = "ipv4"
      fixed_ips = {
        a = { subnet_id = module.vpc.subnet_ids_by_zone["private"]["us-east-1a"], ipv4 = "10.0.10.10" }
        b = { subnet_id = module.vpc.subnet_ids_by_zone["private"]["us-east-1b"], ipv4 = "10.0.11.10" }
      }
    }

    s3 = {
      service     = "s3"
      private_dns = { inbound_only = true }
    }

    iam = {
      service_name   = "com.amazonaws.iam"
      service_region = "us-east-1"
    }

    kms_frankfurt = {
      service        = "kms"
      service_region = "eu-central-1"
    }

    partner = {
      service_name   = "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0"
      default_policy = false
      private_dns    = { enabled = false }
      auto_accept    = false
    }

    inspection = {
      type         = "GatewayLoadBalancer"
      service_name = "com.amazonaws.vpce.us-east-1.vpce-svc-0fedcba9876543210"
      subnet_ids   = module.vpc.subnet_ids["inspection"]
    }

    orders_db = {
      type                   = "Resource"
      resource_configuration = { arn = "arn:aws:vpc-lattice:us-east-1:444455556666:resourceconfiguration/rcfg-0123456789abcdef0" }
      security_group_ids     = { database = module.database_security_group.id }
    }

    shared = {
      type            = "ServiceNetwork"
      service_network = { arn = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef0" }
      private_dns = {
        enabled    = true
        preference = "VERIFIED_DOMAINS_AND_SPECIFIED_DOMAINS"
        domains    = ["*.internal.example.com"]
      }
    }
  }

  instance_connect = {
    subnet_id                 = module.vpc.subnet_ids["admin"][0]
    target_cidr_blocks        = { vpc = module.vpc.cidr_block }
    target_security_group_ids = { app = module.app_security_group.id }
    ports                     = [22, 3389]
    preserve_client_ip        = false
    ip_address_type           = "ipv4"
  }

  notifications = {
    sns_topic_arn = module.topic.arn
    events        = ["Accept", "Reject", "Delete"]
  }

  alarms = {
    create        = true
    sns_topic_arn = module.topic.arn
    disabled      = ["inspection_packets_dropped"]
    thresholds = {
      ssm_rst_packets_received = 100
      s3_packets_dropped       = 10
    }
  }
}

output "endpoint_ids" {
  description = "Endpoint ID by key."
  value       = module.endpoints.ids
}

output "dns_entries" {
  description = "DNS names of the endpoints by key."
  value       = module.endpoints.dns_entries
}

output "instance_connect_security_group_id" {
  description = "Group to allow in the security group of the instances."
  value       = module.endpoints.instance_connect_security_group_id
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Letters, digits and `_ . -`, not starting with `sg-`. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. The full name has at most 123 characters. | `string` | `**Required**` | Yes |
| `vpc_id` | VPC of the endpoints. A change replaces every endpoint. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. The governance tags always win. | `map(string)` | `{}` | No |
| `subnet_ids` | Subnets for every endpoint, one per zone. | `list(string)` | `[]` | No |
| `organization_id` | The default policy then allows the organization instead of the account. | `string` | `null` | No |
| `endpoints` | Key to endpoint, see [Fields of an endpoint](#fields-of-an-endpoint). | `map(object({...}))` | `{}` | No |
| `security_group` | `{ ids, allowed_cidr_blocks, allowed_ipv6_cidr_blocks, allowed_security_group_ids, allowed_prefix_list_ids }`, each label to value. | `object({...})` | `{}` | No |
| `instance_connect` | `{ subnet_id, security_group_ids, target_cidr_blocks, target_ipv6_cidr_blocks, target_security_group_ids, ports = [22], preserve_client_ip = false, ip_address_type }`. | `object({...})` | `null` | No |
| `notifications` | `{ sns_topic_arn, events = ["Connect", "Accept", "Reject", "Delete"] }`. | `object({...})` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `ids` | Key to endpoint ID. Used for routes to GatewayLoadBalancer endpoints, `accept_connections` of `network/vpc-endpoint-service` and `aws:SourceVpce` conditions. | No |
| `arns` | Key to endpoint ARN. | No |
| `dns_entries` | Key to a list of `{ dns_name, hosted_zone_id }`, for alias records. | No |
| `security_group_id` | Group that the module made, or null. Used in egress rules of the clients. | No |
| `instance_connect_endpoint_arn` | For `ec2-instance-connect:OpenTunnel` in `security/iam/role`. Null without one. | No |
| `instance_connect_security_group_id` | Allow it in the group of the instances. Null without one. | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm. | No |

There is no single `id` or `arn`: the module manages several endpoints, so they are the maps `ids` and `arns`.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `vpc_id`, `type`, `service`, `service_name`, `service_region`, a key of `endpoints` | Replaces the endpoint: new addresses and DNS names, connections break |
| `private_dns` of a `Resource` or `ServiceNetwork` endpoint turned on or off | Replaces the endpoint |
| The subnet of a `GatewayLoadBalancer` endpoint | Replaces the endpoint; change the routes with it |
| `policy`, `security_group_ids`, subnets and private DNS of an Interface endpoint | In place. A new policy can take some minutes |
| `subnet_id` of `instance_connect` | Replaces the endpoint |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `no matching EC2 VPC Endpoint Service found` | Wrong name, service not in this Region, or the partner has not allowed you | Check the name; ask the owner |
| Error about private DNS and a gateway endpoint | S3 with `inbound_only` without the gateway endpoint | `gateway_endpoints.s3` in `network/vpc`, or `inbound_only = false` |
| Error about conflicting DNS domain | Another endpoint of this service has private DNS in the VPC | Keep one, or turn private DNS off |
| Error about the policy | The service takes no policy | `default_policy = false` |
| Calls time out | The group does not allow the client, or the client is in another VPC without routes | `security_group`, routes |
| `AccessDenied` through the endpoint | The endpoint policy | See [Endpoint policy](#endpoint-policy) |
| Endpoint stays `pendingAcceptance` | The service owner must accept | Ask the owner |

### Quotas

50 Interface and GatewayLoadBalancer endpoints per VPC, 200 Resource and 50 ServiceNetwork endpoints per VPC, 20,480
characters per policy. A `ServiceNetwork` endpoint needs a free block of 16 addresses (`/28`) in each subnet. All but the
policy size can be raised: [quotas](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-limits-endpoints.html).

### Sandbox test

`tests/sandbox` creates a VPC with the S3 gateway endpoint, a key and a topic, then an endpoint with the defaults, then
S3, STS, API Gateway, Secrets Manager, KMS in another Region, Instance Connect, notifications and alarms. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Run it with `-var sandbox_zone=<zone> -var sandbox_other_region=<Region>`.
- The KMS key stays in "Pending deletion" for 7 days. It costs money while it runs.
- It does not cover `GatewayLoadBalancer`, `Resource` and `ServiceNetwork` endpoints: they need a service of another
  owner.

## AWS References

- Interface endpoints: https://docs.aws.amazon.com/vpc/latest/privatelink/create-interface-endpoint.html
- Endpoint policies: https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-access.html
- S3 private DNS: https://docs.aws.amazon.com/AmazonS3/latest/userguide/privatelink-interface-endpoints.html
- Resource endpoints: https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-access-resources.html
- Service network endpoints: https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-access-service-networks.html
- Metrics: https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-cloudwatch-metrics.html
- Instance Connect endpoint: https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/connect-with-ec2-instance-connect-endpoint.html
