# AWS Client VPN Module

Creates an AWS Client VPN endpoint for remote staff or contractors: a server certificate from ACM, federated (SAML) or mutual-certificate client authentication, subnet associations, keyed authorization rules and routes, and always-on connection logs to an encrypted CloudWatch log group. There is no unauthenticated mode.

### Architecture & Managed Resources

| Resource | Key | Notes |
| --- | --- | --- |
| `aws_ec2_client_vpn_endpoint` | singleton | Split tunnel, session timeout, transport, DNS, authentication, connection logs. Self-service portal disabled. |
| `aws_cloudwatch_log_group` | singleton | `/aws/clientvpn/<rendered name>`, encrypted with `kms_key_arn`, retention `logging.retention_in_days` (default 90). |
| `aws_ec2_client_vpn_network_association` | subnet ID | One per subnet. The endpoint's VPC comes from these associations. |
| `aws_ec2_client_vpn_authorization_rule` | `authorization_rules` key | One target CIDR, optionally one directory group. |
| `aws_ec2_client_vpn_route` | `routes` key | Through an associated subnet. |

Referenced, not owned: the VPC, subnets, security groups, the server certificate, the SAML provider or client root certificate, and the KMS key. The module creates no security group, certificate, identity provider or key.

Ownership boundary: the endpoint and its logs belong to the module. The VPC routes that return traffic to the client CIDR are a VPC stack concern.

### Security & Compliance Guardrails

- **No unauthenticated mode.** `authentication.type` is `federated` (IAM SAML provider ARN) or `certificate` (ACM client root chain for mutual TLS). Mixing the two fields fails at plan.
- **IAM Identity Center** is reached through its SAML application, so it uses the `federated` path.
- **Server certificate from ACM**, validated by ARN form.
- **Split tunnel is on by default.** Only traffic for the VPC and authorized routes goes through the VPN. Set `split_tunnel = false` to send all client traffic through AWS, and state that choice in the stack.
- **Session timeout** is 8, 10, 12 or 24 hours; default 12. Self-service portal is disabled.
- **Connection logs always on**, to an owned log group encrypted with `kms_key_arn`. The key check is the standard inline check (enabled, customer managed, symmetric, `ENCRYPT_DECRYPT`, same account, same partition and Region as the log group).
- **Authorization is explicit.** A client reaches a network only through an authorization rule; the module creates none by default.
- **Authorization rules by group.** `access_group_id` limits a rule to a directory group; `null` authorizes all groups. Use groups where the identity provider supplies them.
- **Plan-time checks.** CIDRs are canonical; the client CIDR prefix is /12 to /22; subnets and security groups are ID-validated; each route's subnet must be in `subnet_ids`.
- **No IAM roles.** The module creates none.

### Caller key policy statements

The log group uses `kms_key_arn`. The key policy (created by the caller with `security/kms`) must let the regional CloudWatch Logs service principal use the key for this log group:

- Principal `logs.<region>.amazonaws.com`.
- Actions `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncrypt*`, `kms:GenerateDataKey*`, `kms:Describe*`.
- Condition `ArnLike` on `kms:EncryptionContext:aws:logs:arn` = `arn:<partition>:logs:<region>:<account>:log-group:/aws/clientvpn/<application>-<environment>-<name>`.

The key must be in the same Region as the log group. The module checks that at plan.

Official sources: [Client VPN](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/what-is.html), [authentication](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/client-authentication.html), [connection logging](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/cloudwatch.html), [security best practices](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/security.html).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws | >= 6.75.0 |

## Usage Examples

The examples reference the module at `?ref=<version>`; replace it with the release tag the stack pins.

### Minimal Working Example

See [`examples/minimal`](examples/minimal/main.tf): SAML sign-in, split tunnel, one authorization rule.

### Complete Production Example

See [`examples/complete`](examples/complete/main.tf): mutual TLS, full tunnel, DNS servers, 365-day logs, two authorization rules with routes.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application name. Rendered name `<application>-<environment>-<name>`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Name within the application and environment. | `string` | **Required** | Yes |
| `tags` | Caller tags. Governance tags win on collision. | `map(string)` | `{}` | No |
| `kms_key_arn` | ARN or key ID of the customer managed key for the log group. | `string` | **Required** | Yes |
| `subnet_ids` | Subnets to associate, one per AZ. | `list(string)` | **Required** | Yes |
| `security_group_ids` | Security groups for client traffic. | `list(string)` | **Required** | Yes |
| `client_cidr_block` | Client address pool, /12 to /22. | `string` | **Required** | Yes |
| `server_certificate_arn` | ACM server certificate ARN. | `string` | **Required** | Yes |
| `authentication` | `type` (`federated` or `certificate`), `saml_provider_arn`, `root_certificate_chain_arn`. | `object({...})` | **Required** | Yes |
| `split_tunnel` | Split tunnel. | `bool` | `true` | No |
| `session_timeout_hours` | 8, 10, 12 or 24. | `number` | `12` | No |
| `transport_protocol` | `udp` or `tcp`. | `string` | `"udp"` | No |
| `vpn_port` | 443 or 1194. | `number` | `443` | No |
| `dns_servers` | DNS servers pushed to clients. | `list(string)` | `[]` | No |
| `logging` | `retention_in_days`. | `object({ retention_in_days = optional(number, 90) })` | `{}` | No |
| `authorization_rules` | Keyed: `target_cidr`, `access_group_id`, `description`. | `map(object({...}))` | `{}` | No |
| `routes` | Keyed: `destination_cidr`, `target_subnet_id` (in `subnet_ids`), `description`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Endpoint ID (`endpoint_id`). | No |
| `arn` | Endpoint ARN. | No |
| `name` | Rendered name. | No |
| `dns_name` | DNS name clients connect to. | No |
| `log_group_name` | Connection log group name. | No |
| `kms_key_arn` | The caller's key, read back by the inline check. Never null. | No |

## Known caveats and recreation risks

- **Changing `client_cidr_block` forces a new endpoint**, and clients then need a new configuration profile; plan the cutover. Subnet changes update the associations only.
- **Clients reach nothing until an authorization rule matches.** Adding a rule takes effect for new sessions.
- **Session timeout** ends active sessions when reached; clients must re-authenticate.
- **Log retention** of 90 days is the default; longer retention costs more.
- **No alarms in v1.** Client VPN publishes CloudWatch metrics (for example active connections); alarms are deferred.
- **Quotas.** Endpoints per Region, subnet associations per endpoint, authorization rules and routes per endpoint are AWS quotas; see the [Client VPN quotas](https://docs.aws.amazon.com/vpn/latest/clientvpn-admin/limits.html) page. Not checked at plan.
- **Client certificates and SAML metadata** are managed outside this module; expiry of the root chain or the SAML signing certificate stops sign-in.

## Cost

Each endpoint is billed per associated subnet-hour, and each active connection per hour. See the [Client VPN pricing](https://aws.amazon.com/vpn/pricing/) page.
