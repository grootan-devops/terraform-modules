# AWS Client VPN Module

A VPN for people, run by AWS. A person signs in on their device and reaches networks of a VPC, or everything behind a
transit gateway. With only the required inputs you get an endpoint that people can sign in to, with **no access to any
network**: you add one authorization rule for each network and group. Connection logs and alarms are off.

### Architecture & Managed Resources

```mermaid
flowchart LR
  idp[Login provider] -->|SAML metadata| saml[security/iam/identity-provider]
  saml -->|authentication.saml| ep[aws_ec2_client_vpn_endpoint.this]
  acm[security/acm] -->|server_certificate_arn| ep
  people[People with the AWS client] -->|TLS, 443| ep
  vpc[network/vpc] -->|vpc.subnet_ids| assoc["aws_ec2_client_vpn_network_association.this[label]"]
  sg[network/security-group] -->|vpc.security_group_ids| ep
  assoc --> ep
  hub[network/transit-gateway/hub] -->|transit_gateway.id| ep
  ep -->|transit_gateway_attachment_id| hub
  rules["aws_ec2_client_vpn_authorization_rule.this[key]"] --> ep
  routes["aws_ec2_client_vpn_route.this[route/subnet]"] --> ep
  logs[observability/cloudwatch/log-group] -->|connection_log_options| ep
  alarms[observability/cloudwatch/alarm] -->|Endpoint| ep
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_ec2_client_vpn_endpoint.this` | Always | Almost every input |
| `aws_ec2_client_vpn_network_association.this["<label>"]` | One per subnet, only with `vpc` | `vpc.subnet_ids` |
| `aws_ec2_client_vpn_route.this["<route>/<label>"]` | One per route and subnet, with `vpc` | `routes`, `vpc.subnet_ids` |
| `aws_ec2_client_vpn_route.this["<route>"]` | One per route, with `transit_gateway` | `routes` |
| `aws_ec2_client_vpn_authorization_rule.this["<key>"]` | One per entry | `authorization_rules` |
| Log group, through `observability/cloudwatch/log-group` | When asked | `connection_logs`, `encryption`, `kms_key_arn` |
| Alarms, through `observability/cloudwatch/alarm` | When asked | `alarms` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| People sign in with Okta, Entra ID, JumpCloud, IAM Identity Center, Keycloak or another SAML 2.0 provider | `authentication.saml`. Recommended: MFA and groups come from the login provider |
| Only devices with a certificate, no user names | `authentication.certificate` |
| People sign in with Active Directory | `authentication.active_directory` |
| A certificate on the device **and** a user sign-in | `certificate` together with `saml` or `active_directory` |
| One VPC, and what that VPC can reach | `vpc` |
| Many VPCs and offices behind one hub | `transit_gateway` |
| Reach the VPC of the endpoint | Only a rule. AWS adds the route |
| Reach a peered VPC or an office through the VPC | A route, a rule, and a way there in the route table of the subnet |
| Reach the internet through the VPN | `split_tunnel = false`, a route and a rule for `0.0.0.0/0`, a NAT gateway and an outbound rule |

What AWS does **not** allow, so the module stops at plan:

- `saml` together with `active_directory`.
- `vpc` together with `transit_gateway`, and security groups with a transit gateway.
- `self_service_portal` with `certificate`.
- `group_id` when people sign in with certificates only: there are no groups.

#### Login providers

Every SAML 2.0 provider needs the same values
([AWS](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/federated-authentication.html)):

| Value | What to enter |
| --- | --- |
| Entity ID (audience) | `urn:amazon:webservices:clientvpn` |
| Reply URL (ACS) | `http://127.0.0.1:35001` |
| Second reply URL, for the self-service portal | `https://self-service.clientvpn.amazonaws.com/api/auth/sso/saml`. GovCloud: `https://gov.self-service.clientvpn.amazonaws.com/api/auth/sso/saml` |
| Name ID | In email address format |
| Groups attribute | `memberOf`, exactly so. Its values are what you write in `group_id` |
| Signing | Sign the response and the assertion |
| Attributes | At least one, or sign-in fails. `FirstName`, `LastName`, `memberOf` |

Then download the metadata XML and pass it to `security/iam/identity-provider`. Make an app and a SAML provider of its
own for the VPN. If your provider takes only one reply URL per app, make a second app for the portal and pass its
provider as `self_service_provider_arn`.

AWS has tested the first four. Every other provider works if it speaks SAML 2.0 and accepts the values above.

| Login provider | Tested by AWS | Hint |
| --- | --- | --- |
| Okta | Yes | Add the app `AWS ClientVPN` from the catalogue. In Sign On, set the filter of `memberOf`, such as `Matches regex .*`, and the port `35001`. Download the Identity Provider metadata ([AWS blog](https://aws.amazon.com/blogs/networking-and-content-delivery/authenticate-aws-client-vpn-users-with-saml/)). The blog is old: menu names may differ today. Two reply URLs in this app: not confirmed |
| Microsoft Entra ID | Yes | Add the gallery app `AWS ClientVPN`. Set both reply URLs, the claim `memberOf` = `user.groups`, and the signing option "Sign SAML response and assertion". Download the Federation Metadata XML ([Microsoft](https://learn.microsoft.com/en-us/entra/identity/saas-apps/aws-clientvpn-tutorial)). Entra can send groups as object IDs: read the value in a real assertion and write that in `group_id`. With many groups, send only the groups assigned to the app, or Entra drops the claim ([Microsoft](https://learn.microsoft.com/en-us/entra/identity/hybrid/connect/how-to-connect-fed-group-claims)) |
| JumpCloud | Yes | Follow the [guide of JumpCloud](https://jumpcloud.com/support/integrate-with-aws-client-vpn) |
| IAM Identity Center | Yes | Add a customer managed SAML 2.0 application with the values above. Map `Subject` to `${user:email}` (emailAddress) and `memberOf` to `${user:groups}` (unspecified). Assign your groups to the application, and pass its metadata to `security/iam/identity-provider`. `group_id` is the ID of the group, not its name ([AWS blog](https://aws.amazon.com/blogs/networking-and-content-delivery/using-aws-sso-with-aws-client-vpn-for-authentication-and-authorization/)) |
| Keycloak | No | Create a client of type SAML with Client ID `urn:amazon:webservices:clientvpn` and the reply URLs as Valid redirect URIs. Name ID format `email` with Force Name ID Format on, Sign documents and Sign assertions on, Client signature required off (AWS does not sign its requests). Add a mapper of type "Group list" with the attribute name `memberOf` and Full group path off. Metadata: `<server>/realms/<realm>/protocol/saml/descriptor` |
| Google Workspace | No | Google may accept only `https` reply URLs, and AWS needs `http://127.0.0.1:35001`. Test this before you choose Google |
| Ping, OneLogin, Auth0, AD FS and others | No | Create a SAML 2.0 app with the values above |

For **Active Directory**, the directory (AWS Managed Microsoft AD or AD Connector) is in the same account and Region,
`group_id` is the **SID** of the group, and MFA is set on the directory.

For **certificates**, run your own certificate authority. Import the certificates into ACM by hand, so no private key
reaches Terraform ([AWS](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/client-auth-mutual-enable.html)).
AWS takes RSA keys of 1024 or 2048 bits only; use 2048. Never use a public certificate authority for the client
certificates: everybody who gets a certificate from it could connect.

#### With a transit gateway

1. The hub needs `cidr_blocks`, and `encryption_support` must be off.
2. This module creates the endpoint. AWS creates an attachment of the type `client-vpn`.
3. The hub takes `transit_gateway_attachment_id` in `attachments` with `type = "client-vpn"`, a `route_table`, and
   `propagate_to` so that the VPCs learn `client_cidr`.
4. Every VPC needs a route to `client_cidr` back to the hub (`routes` of `network/transit-gateway/vpc-attachment`).
5. Write every network in `routes`. AWS does not take them over from the hub.

No security group and no address translation here: the networks see the address from `client_cidr`. Allow that range in
their security groups. For private names, use a Route 53 Resolver inbound endpoint as `dns_servers`; the resolver
address of a VPC is not reachable through a transit gateway (not confirmed for Client VPN by AWS).

#### Get the client file

People need the AWS client and a client file. With `self_service_portal = true` they download both from
`self_service_portal_url`. Otherwise export the file and send it:

```bash
aws ec2 export-client-vpn-client-configuration --client-vpn-endpoint-id <id> --output text > client.ovpn
```

With certificates, add `<cert>` and `<key>` of the person to the file.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }`. The certificate, SAML provider, directory, Lambda function, log group and key are in that account |
| Use it from another account | People need no AWS account. Networks of other accounts: through a transit gateway, which `security/ram` shares with this account, or through VPC peering |
| Create it in another Region | Pass a provider of that Region. The certificate must be in that Region |
| Copy it to other Regions | Not supported by AWS. Call the module once for each Region; each endpoint has its own client file |

A transit gateway of another account: share it first. Without automatic acceptance the network team must accept the
attachment in the console **while the apply waits for it**. The hub module cannot accept this type.

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-23.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Client certificate revocation list | Console, or `aws ec2 import-client-vpn-client-certificate-revocation-list` | With certificates, import one, and import it again before it expires |
| Authorization policy (Cedar) | Console or AWS CLI | Only if rules by network and group are not enough |
| Device posture (CrowdStrike, Jamf, JumpCloud) | Console or AWS CLI | |

`terraform plan` does not show these, or a rule or route that somebody added by hand.

Not covered by this module: IPv6 and dual-stack endpoints, traffic between two connected people, a log stream name of
your own (AWS makes one), and certificates and keys of people.

### Security & Compliance Guardrails

- Nobody reaches a network without a rule that you wrote. A rule for everybody exists only with `all_users = true`.
- Split tunnel on: only the networks in the route table go through the VPN.
- A connection ends after 12 hours and the person signs in again.
- The server certificate is an ARN. No private key is in the Terraform state.
- Turn `connection_logs` on in production. Security Hub control EC2.51 asks for it.
- `client_route_enforcement` is off, because it needs the AWS client 5.2.0 or newer
  ([AWS](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/cvpn-working-cre.html)). Turn it on when all devices
  have it. What an older client does then is not confirmed.

The KMS key policy of `kms_key_arn` must let CloudWatch Logs use the key:

| Field | Value |
| --- | --- |
| Principal | `logs.<region>.amazonaws.com` |
| Actions | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:DescribeKey` |
| Condition | `ArnLike kms:EncryptionContext:aws:logs:arn` = `arn:aws:logs:<region>:<account>:log-group:/aws/client-vpn/*` |

#### Baseline features

| Point | This module |
| --- | --- |
| Deletion protection | Not offered by AWS for Client VPN |
| Backup and recovery | Not supported. The code is the backup. A new endpoint has a new address, so everybody needs a new client file |
| KMS encryption | Only the connection log group: your key by default, or `aws_key` |
| Encryption in transit | Always on: TLS 1.2 or 1.3 with AES-256-GCM ([AWS](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/security-best-practices.html)). Nothing to set |
| Logs | Connection logs off by default, 3 days when on, `/aws/client-vpn/<name>/connections` |
| Alarms and alerts | Alarms off by default. No EventBridge alerts |
| IAM | The module creates no role. AWS creates its own service-linked roles |
| Public access | The endpoint is reachable from the internet, which is its job. Everybody signs in, and no rule exists by default |
| High availability | At least two subnets or zones in different Availability Zones |
| Secrets | None in the state. Keys stay in ACM; SAML metadata is public |
| Cost | Logs keep 3 days. The endpoint costs money for each hour, see [Cost](#cost) |

#### Alarms

Namespace `AWS/ClientVPN`, dimension `Endpoint`. AWS publishes the metrics every five minutes
([AWS](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/monitoring-cloudwatch.html)).

| Key | Metric | Default threshold | Exists with | What to do |
| --- | --- | --- | --- | --- |
| `idp_certificate_expiry` | `IdpCertDaysToExpiry` | below 30 days | `saml` | Download new metadata and update the SAML provider |
| `crl_expiry` | `CrlDaysToExpiry` | below 14 days | `certificate` | Import a new revocation list. Silent while there is no list |
| `client_connect_errors` | Sum of five `ClientConnectHandler...` error metrics | 1 in 5 minutes | `client_connect` | Read the logs of the function |
| `authentication_failures` | `AuthenticationFailures` | none: set it | Always | Read the connection logs, check the login provider |
| `active_connections` | `ActiveConnectionsCount` | none: set it | Always | Check who is connected |

`alarms.disabled` turns single ones off.

#### Cost

AWS charges ([prices](https://aws.amazon.com/vpn/pricing/)):

- **Each subnet association, each hour**, also when nobody is connected. Two subnets cost twice as much as one.
- **Each connected person, each hour.** A part of an hour is counted in part.
- A public IPv4 address for each connection, as the pricing page says.
- With a transit gateway: the attachment each hour and the traffic through it. How the pricing page counts the zones of
  such an endpoint is not confirmed.
- Data that leaves AWS, a NAT gateway for internet through the VPN, connection logs for each GB, and alarms.

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | >= 1.17.0 |
| hashicorp/aws | >= 6.75.0 |

## Usage Examples

### Minimal Working Example

People can sign in and reach nothing until you add `authorization_rules`.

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
  region = "eu-central-1"
}

module "client_vpn" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/client-vpn?ref=<version>"

  application            = "platform"
  environment            = "prod"
  name                   = "remote-access"
  server_certificate_arn = "arn:aws:acm:eu-central-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  client_cidr            = "172.16.0.0/22"

  authentication = {
    saml = { provider_arn = "arn:aws:iam::111122223333:saml-provider/platform-prod-login-vpn" }
  }

  vpc = {
    id                 = "vpc-0123456789abcdef0"
    subnet_ids         = { eu-central-1a = "subnet-0123456789abcdef0", eu-central-1b = "subnet-0123456789abcdef1" }
    security_group_ids = ["sg-0123456789abcdef0"]
  }
}
```

### Complete Production Example

Two endpoints, so that every input appears: one in a VPC with SAML and the self-service portal, and one on a transit
gateway with a certificate and Active Directory. The inputs of the two cannot be combined in one call, see
[Choosing inputs](#choosing-inputs). A real stack needs only one of them.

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
  region = "eu-central-1"
}

variable "zone_id" {
  description = "ID of the public Route 53 hosted zone for example.com."
  type        = string
}

variable "saml_metadata" {
  description = "SAML metadata XML of the VPN app in your login provider."
  type        = string
}

variable "self_service_saml_metadata" {
  description = "SAML metadata XML of the self-service portal app. Needed only if your login provider takes one reply URL per app."
  type        = string
}

variable "client_connect_lambda_arn" {
  description = "ARN of a Lambda function whose name starts with AWSClientVPN-."
  type        = string
}

variable "directory_id" {
  description = "ID of the directory in Directory Service."
  type        = string
}

variable "client_certificate_chain_arn" {
  description = "ARN of a certificate from your own certificate authority, imported into ACM by hand."
  type        = string
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "network"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-central-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-central-1:111122223333:*"] },
      ]
    }
  }

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = ["111122223333"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-central-1:111122223333:platform-prod-network-alarms" }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "network-alarms"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-central-1:111122223333:alarm:*" }
}

module "login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "login"

  saml_providers = {
    vpn    = { metadata_document = var.saml_metadata }
    portal = { metadata_document = var.self_service_saml_metadata }
  }
}

module "server_certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "vpn"
  certificate = { domain_name = "vpn.example.com" }
  validation  = { zone_id = var.zone_id }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  kms_key_arn = module.kms.arn

  subnets = {
    vpn = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.20.0.0/27", eu-central-1b = "10.20.0.32/27" }
    }
    app = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.20.1.0/24", eu-central-1b = "10.20.2.0/24" }
    }
    hub = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.20.3.0/28", eu-central-1b = "10.20.3.16/28" }
    }
  }
}

module "vpn_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "vpn"
  vpc_id      = module.vpc.id

  egress = {
    app    = { security_group_id = module.app_security_group.id, from_port = 443 }
    dns    = { cidr_ipv4 = "10.20.0.2/32", protocol = "udp", from_port = 53 }
    office = { cidr_ipv4 = "10.30.0.0/16", from_port = 443 }
  }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "app"
  vpc_id      = module.vpc.id

  ingress = {
    vpn = { security_group_id = module.vpn_security_group.id, from_port = 443 }
    hub = { cidr_ipv4 = "172.17.0.0/22", from_port = 443 }
  }
}

module "client_vpn" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/client-vpn?ref=<version>"

  application            = "platform"
  environment            = "prod"
  name                   = "remote-access"
  tags                   = { CostCentre = "platform" }
  server_certificate_arn = module.server_certificate.arn
  client_cidr            = "172.16.0.0/22"

  authentication = {
    saml = {
      provider_arn              = module.login.saml_provider_arns["vpn"]
      self_service_provider_arn = module.login.saml_provider_arns["portal"]
    }
  }

  vpc = {
    id                 = module.vpc.id
    subnet_ids         = module.vpc.subnet_ids_by_zone["vpn"]
    security_group_ids = [module.vpn_security_group.id]
  }

  authorization_rules = {
    engineers = { cidr = "10.20.0.0/16", group_id = "engineers", description = "Engineers reach the VPC" }
    support   = { cidr = "10.30.0.0/16", group_id = "support", description = "Support reaches the office" }
    dns       = { cidr = "10.20.0.2/32", all_users = true, description = "Everybody may ask for names" }
  }

  routes = {
    office = { cidr = "10.30.0.0/16", description = "Office, behind the transit gateway" }
  }

  split_tunnel                  = true
  session_timeout_hours         = 10
  disconnect_on_session_timeout = true
  client_route_enforcement      = true
  login_banner                  = "Company systems. Your connection is logged."
  dns_servers                   = ["10.20.0.2"]
  transport_protocol            = "udp"
  vpn_port                      = 443
  self_service_portal           = true
  client_connect                = { lambda_arn = var.client_connect_lambda_arn }

  connection_logs = { create = true, retention_in_days = 30 }
  encryption      = "customer_key"
  kms_key_arn     = module.kms.arn

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    thresholds    = { authentication_failures = 20, active_connections = 200 }
  }
}

module "hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/hub?ref=<version>"

  application  = "platform"
  environment  = "prod"
  name         = "hub"
  cidr_blocks  = ["10.255.0.0/24"]
  route_tables = ["shared"]

  attachments = {
    main = {
      id           = module.vpc_attachment.id
      route_table  = "shared"
      propagate_to = ["shared"]
    }
    remote-access = {
      id           = module.client_vpn_hub.transit_gateway_attachment_id
      type         = "client-vpn"
      route_table  = "shared"
      propagate_to = ["shared"]
    }
  }
}

module "vpc_attachment" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"

  application        = "platform"
  environment        = "prod"
  name               = "main"
  transit_gateway_id = module.hub.id
  vpc_id             = module.vpc.id
  subnet_ids         = module.vpc.subnet_ids_by_zone["hub"]

  routes = {
    route_table_ids         = { app = module.vpc.route_table_ids["app"], vpn = module.vpc.route_table_ids["vpn"] }
    destination_cidr_blocks = ["172.17.0.0/22", "10.30.0.0/16"]
  }
}

module "client_vpn_hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/client-vpn?ref=<version>"

  application            = "platform"
  environment            = "prod"
  name                   = "admin-access"
  server_certificate_arn = module.server_certificate.arn
  client_cidr            = "172.17.0.0/22"

  authentication = {
    certificate      = { root_certificate_chain_arn = var.client_certificate_chain_arn }
    active_directory = { directory_id = var.directory_id }
  }

  transit_gateway = {
    id                 = module.hub.id
    availability_zones = ["eu-central-1a", "eu-central-1b"]
  }

  authorization_rules = {
    admins = { cidr = "10.20.0.0/16", group_id = "S-1-5-21-1111111111-2222222222-3333333333-1104" }
  }

  routes = {
    main = { cidr = "10.20.0.0/16" }
  }

  connection_logs = { create = true }
  encryption      = "aws_key"

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = ["crl_expiry"]
    thresholds    = { authentication_failures = 5 }
  }
}

output "client_vpn_endpoint_id" {
  description = "ID of the endpoint, to export the client file."
  value       = module.client_vpn.id
}

output "self_service_portal_url" {
  description = "Web page where people download the client and their client file."
  value       = module.client_vpn.self_service_portal_url
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Last part of the name. | `string` | **Required** | Yes |
| `tags` | Additional tags, at most 46. | `map(string)` | `{}` | No |
| `server_certificate_arn` | ACM certificate of the endpoint, RSA 2048, same account and Region. | `string` | **Required** | Yes |
| `client_cidr` | IPv4 range of connected people, /12 to /22. | `string` | **Required** | Yes |
| `authentication` | `saml` (`provider_arn`, `self_service_provider_arn`), `certificate` (`root_certificate_chain_arn`), `active_directory` (`directory_id`). | `object({...})` | **Required** | Yes |
| `vpc` | `id`, `subnet_ids` (label to subnet, at least two), `security_group_ids` (1 to 5). This or `transit_gateway`. | `object({...})` | `null` | No |
| `transit_gateway` | `id`, `availability_zones` (2 to 5). This or `vpc`. | `object({...})` | `null` | No |
| `authorization_rules` | Key to `cidr`, `group_id` or `all_users`, `description`. | `map(object({...}))` | `{}` | No |
| `routes` | Key to `cidr`, `description`. | `map(object({...}))` | `{}` | No |
| `split_tunnel` | Only the routed networks use the VPN. | `bool` | `true` | No |
| `session_timeout_hours` | 8, 10, 12 or 24. | `number` | `12` | No |
| `disconnect_on_session_timeout` | End the connection after that time. | `bool` | `true` | No |
| `client_route_enforcement` | The AWS client keeps the routes of the VPN. | `bool` | `false` | No |
| `login_banner` | Text after connect, at most 1400 characters. | `string` | `null` | No |
| `dns_servers` | Up to two IPv4 DNS servers. Empty keeps the server of the device. | `list(string)` | `[]` | No |
| `transport_protocol` | `udp` or `tcp`. | `string` | `"udp"` | No |
| `vpn_port` | 443 or 1194. | `number` | `443` | No |
| `self_service_portal` | Web page for the client and the client file. | `bool` | `false` | No |
| `client_connect` | `lambda_arn` of a function that allows or refuses connections. Name starts with `AWSClientVPN-`. | `object({...})` | `null` | No |
| `connection_logs` | `create`, `retention_in_days` (3). | `object({...})` | `{}` | No |
| `encryption` | Log group: `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key, needed with logs and `customer_key`. | `string` | `null` | No |
| `alarms` | `create`, `sns_topic_arn`, `disabled`, `thresholds`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Endpoint ID, to export the client file. | No |
| `arn` | Endpoint ARN, for IAM policies. | No |
| `dns_name` | Name that clients connect to, for firewall rules and checks. | No |
| `self_service_portal_url` | Address for people. `null` without the portal. | No |
| `transit_gateway_attachment_id` | For `attachments[*].id` of `network/transit-gateway/hub`. `null` with `vpc`. | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm. | No |

## Lifecycle and Recreation

**These changes replace the endpoint. It gets a new address, so everybody needs a new client file:**

- `client_cidr`
- anything in `authentication`
- `transport_protocol`
- from `vpc` to `transit_gateway` or back
- `transit_gateway.id` or `transit_gateway.availability_zones`

A revocation list, an authorization policy and device posture that you set by hand are gone after a replacement.
**Import the revocation list again at once, or revoked certificates work again.**

A change of `vpc.id` keeps the endpoint in the code, but AWS does not move an endpoint while subnets of the old VPC are
associated. Whether one apply does it is not confirmed: plan it as a replacement.

Also send a new client file after a change of `vpn_port`, or of a server certificate from another certificate
authority: the file holds both.

Changes without a replacement can take some hours until they work
([AWS](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/cvpn-working-endpoint-modify.html)). With split tunnel,
a change of the route table resets all connections. Removing a subnet disconnects its people.

## Traps

- **The most specific rule wins.** A rule for `10.0.5.0/24` for one group takes that range away from every other group
  that has only `10.0.0.0/16`. Add a rule for each group that needs it. A rule for `0.0.0.0/0` counts last
  ([AWS](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/cvpn-working-rules.html)).
- A route without a rule gives no access, and a rule without a route leads nowhere.
- Do not put the range of the VPC in `routes`: AWS added that route already, and refuses a second one. A range that you
  add to the VPC later needs an entry in `routes`.
- Security groups: the **outbound** rules of the groups in `vpc` decide what people reach. The targets must allow
  inbound traffic from those groups.
- Full tunnel without a route and a rule for `0.0.0.0/0` leaves people without internet.
- Empty `dns_servers` means private names of the VPC do not resolve on the device.
- `disconnect_on_session_timeout = false` takes two applies: the provider does not send `false` on create, and AWS
  starts with `true`.
- A new key for a route or rule with the same content can fail once, because the old one still exists. Apply again.
- After a transit gateway endpoint is deleted, AWS removes the attachment hours later. The hub cannot be deleted before.
- Every endpoint of the account that uses the same SAML app accepts the same people. Only the rules separate them.
- `client_cidr` cannot grow later. Make it at least twice the number of addresses that you need.
- Quotas by default: 5 endpoints per Region, 200 rules per endpoint, 100 routes per subnet, and connections by number
  of subnets: 1 gives 7,000, 2 give 36,500 ([AWS](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/limits.html)).
  A person can be in 200 groups; more are ignored.
- Subnets must be /27 or larger with 20 free addresses, each in a zone of its own
  ([AWS](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/cvpn-working-target.html)).

## Sandbox test

`tests/sandbox` creates a VPC, a security group, a key and an endpoint with certificate authentication, routes, rules,
logs and alarms. A person runs it, in a sandbox account only. It costs money while it runs.

It needs one thing that it does not create, because the private key would be in a state: a server certificate from your
own certificate authority, imported into ACM by hand. It is also used as the certificate of the clients.

```bash
export TF_VAR_server_certificate_arn=<ARN of the imported certificate>
terraform init -test-directory=tests/sandbox
terraform test -test-directory=tests/sandbox
```

It uses the zones `a` and `b` of the Region of the certificate. It does not cover SAML, Active Directory, the portal,
client connect or a transit gateway: they need a login provider, a directory, or an attachment that AWS deletes hours
later. The service-linked role of Client VPN stays in the account, and the KMS key waits 7 days for its deletion.

## AWS References

- [Client authentication](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/client-authentication.html)
- [Authorization rules](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/cvpn-working-rules.html)
- [Routes](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/cvpn-working-routes.html)
- [Rules and best practices](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/what-is-best-practices.html)
- [Transit gateway](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/cvpn-tgw.html)
- [Client connect handler](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/connection-authorization.html)
- [Connection logs](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/connection-logging.html)

Checked on 2026-12-23 with provider 6.75.0: Client VPN is not on the AWS lists for maintenance, sunset or shutdown.
