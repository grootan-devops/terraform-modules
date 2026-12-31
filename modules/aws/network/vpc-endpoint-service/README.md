# AWS VPC Endpoint Service Module

Offers your service behind a Network or Gateway Load Balancer to other VPCs and accounts through AWS PrivateLink. The
consumers create an endpoint with `network/vpc-endpoint`. No VPC peering, no routes and no overlapping address problems.

With only the required inputs and a load balancer, **nobody can use it**: no principal is allowed, and each connection
waits until you accept it.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | One for each service that you offer to other VPCs or accounts |
| Price while idle | None for you, only the load balancer, and by the hour each other Region of `supported_regions` from which an endpoint is connected. Who connects pays for the endpoint |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `network_load_balancer_arns[*]` | `network/load-balancer` `arn` | Your service, behind a load balancer of the type `network`. It can belong to only one endpoint service |
| `gateway_load_balancer_arns[*]` | `network/load-balancer` `arn` | A firewall or another tool that sees all traffic |
| `accept_connections[*]` | `network/vpc-endpoint` `ids` | Connections that you allow |
| `notifications.sns_topic_arn` | `integration/sns` `arn` | Who hears of a new request |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

| Output | Goes to |
| --- | --- |
| `service_name` | `network/vpc-endpoint` `endpoints[*].service_name` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `alarms.create` | `false` | `true` | `true` | `true` |

`acceptance_required` stays `true` in every environment. Allow only the accounts of the same environment in `allowed_principals`.

## Architecture & Managed Resources

```mermaid
flowchart LR
  lb[network_load_balancer_arns or gateway_load_balancer_arns] --> svc[aws_vpc_endpoint_service.this]
  pr[allowed_principals] --> ap["aws_vpc_endpoint_service_allowed_principal.this[key]"]
  svc --> ap
  acc[accept_connections] --> ac["aws_vpc_endpoint_connection_accepter.this[key]"]
  svc --> ac
  pdns[private_dns] --> svc
  pdns --> ver[aws_vpc_endpoint_service_private_dns_verification.this]
  note[notifications] --> n[aws_vpc_endpoint_connection_notification.this]
  al[alarms] --> alm[module.alarms]
  svc --> out[service_name]
  out -->|endpoints.service_name| consumer[network/vpc-endpoint]
  consumer -->|ids| acc
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_vpc_endpoint_service.this` | Always | The load balancers, `acceptance_required`, `private_dns`, `supported_regions`, `supported_ip_address_types` |
| `aws_vpc_endpoint_service_allowed_principal.this["<key>"]` | One per principal | `allowed_principals`, `allow_all_principals` (key `everyone`) |
| `aws_vpc_endpoint_connection_accepter.this["<key>"]` | One per entry | `accept_connections` |
| `aws_vpc_endpoint_service_private_dns_verification.this[0]` | With `private_dns.verify` | `private_dns` |
| `aws_vpc_endpoint_connection_notification.this[0]` | When asked | `notifications` |
| `module.alarms` (`observability/cloudwatch/alarm`) | When asked | `alarms` |

The service has no name of its own in AWS. Its `Name` tag is `<application>-<environment>-<name>`.

### Both sides

1. **Provider:** create the load balancer (`network/load-balancer`) and this module. Allow the consumer in `allowed_principals`.
2. **Consumer:** create an endpoint with `network/vpc-endpoint`, `service_name` = the output `service_name`. Use subnets
   in zones of the service (output `availability_zones`; across accounts compare zone IDs, not names).
3. **Provider:** accept the connection with `accept_connections = { <label> = "vpce-..." }`. The consumer tells you the
   ID (output `ids`).

The [complete example](examples/main.tf) does all of it in one account. Across accounts, each side is its
own stack, and the values go by hand or through remote state.

### Acceptance

| `acceptance_required` | Result |
| --- | --- |
| `true` (default) | Each new connection waits. Accept it in `accept_connections`, the console or the CLI |
| `false` | AWS accepts every allowed principal by itself |

- Removing an entry of `accept_connections` **rejects that connection**: the consumer loses access.
- Removing a principal does not close connections that are accepted.

### Private DNS name

Consumers can then use your own name, such as `orders.example.com`. Only for Network Load Balancers.

1. Apply with `private_dns = { name = "orders.example.com" }`.
2. Create the record from the output `private_dns_name_configuration` in the **public** zone of the domain, by hand or with
   `records` of [`network/route53/zone`](../route53/zone/README.md), as `proof` in the [example](examples/main.tf).

3. AWS finds the record by itself. To start the check now, set `verify = true` in a second apply.
   `wait_for_verification = true` waits up to 30 minutes.
4. When the state is verified, consumers turn private DNS on: `private_dns = { enabled = true }`.

- Setting `private_dns` back to `null` does **not** remove the name from the service. Remove it in the console
  ("Modify private DNS name") or with the CLI.
- Destroying the verification stops nothing.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call in the account that owns the load balancer: `providers = { aws = aws.<alias> }` |
| Use it from another account | `allowed_principals`, then `accept_connections`. The other account uses `network/vpc-endpoint` |
| Create it in another Region | `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not copied. `supported_regions` lets consumers of other Regions connect to this one (Network Load Balancer only) |

To take the last other Region away, write only your own Region: `supported_regions = ["<own Region>"]`. With an empty list the
module leaves the setting alone.

Cross-Region access needs the permission `vpce:AllowMultiRegion` on both sides, opt-in Regions enabled, and two zones for
high availability. It does not work in some zones (`use1-az3`, `usw1-az2`, `apne1-az3`, `apne2-az2`, `apne2-az4`), with a
custom TCP idle timeout of the load balancer, or with fragmented UDP. It does not fail over between Regions.

### Argument coverage

Every argument of the resources in `hashicorp/aws` v6.75.0.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_vpc_endpoint_service` | `network_load_balancer_arns`, `gateway_load_balancer_arns` | Same names, as maps |
| | `acceptance_required`, `private_dns_name`, `supported_regions`, `supported_ip_address_types` | `acceptance_required`, `private_dns.name`, the other two |
| | `allowed_principals` | Not used: the separate resource, one per principal |
| | `tags`, `region` | `tags`; pass a provider |
| `..._allowed_principal` | `principal_arn` | `allowed_principals` |
| `..._connection_accepter` | `vpc_endpoint_id` | `accept_connections` |
| `..._private_dns_verification` | `wait_for_verification` | `private_dns` |
| `..._connection_notification` | `connection_events`, `connection_notification_arn` | `notifications` |

**Not covered:** the permission type for transit gateway network function attachments.

## Security & Compliance Guardrails

- **Nobody by default.** `*` is refused in `allowed_principals`; only `allow_all_principals` opens it to everyone.
- **Everyone plus automatic acceptance makes the load balancer public** for anyone who knows the service name.
- **Acceptance by hand by default.**
- The load balancer sees its own addresses, not those of the consumers. Use proxy protocol v2 for the source and the
  endpoint ID.
- A load balancer with a security group must allow the consumers, or turn the rules off for PrivateLink traffic
  (`network_options.check_private_link_traffic = false` in `network/load-balancer`).

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS refuses to delete a service while endpoints are connected or waiting. |
| Backup and recovery | Not applicable: no data. A new service has a new name, and every consumer must create a new endpoint. |
| KMS encryption | Not applicable: nothing is stored, so there is no key input. |
| Encryption in transit | The traffic stays on the AWS network. TLS is set on the load balancer listener. |
| Logs | Not supported for the service. Use the access logs of `network/load-balancer`. CloudTrail records the API calls. |
| Alarms and alerts | Off by default: `alarms`, and `notifications` for connection events. |
| IAM | No role. `allowed_principals` names who may connect. |
| Public access | Off. Only with `allow_all_principals`. |
| High availability | The zones of the load balancer. Use two or more. |
| Secrets | None. |
| Cost | The service is free of charge; see [Cost](#cost). |

### Alarms

Off by default. No alarm has a default, because only you know what is normal: an alarm exists only with a threshold.

| Key | Metric (`AWS/PrivateLinkServices`) | Fires when |
| --- | --- | --- |
| `rst_packets_sent` | `RstPacketsSent` | More than the threshold in 3 periods of 5 minutes |
| `endpoints_count` | `EndpointsCount` | Fewer connected endpoints than the threshold for 15 minutes, also when AWS reports none |

### Notifications

`notifications = { sns_topic_arn = ... }` sends `Connect`, `Accept`, `Reject` and `Delete`. The topic must allow
`vpce.amazonaws.com` to publish. A topic with your own key also needs `kms:GenerateDataKey` and `kms:Decrypt` for
`vpce.amazonaws.com` in the key policy. The complete example shows both
([AWS](https://docs.aws.amazon.com/vpc/latest/privatelink/create-notification-endpoint-service.html)).

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23 PrivateLink was on none of the AWS maintenance, sunset or shutdown lists.

### Cost

The service and the connections cost the provider nothing by the hour. You pay for the load balancer, the alarms, and each
other Region from which at least one endpoint is connected, per hour. Consumers pay their endpoints.
[Prices](https://aws.amazon.com/privatelink/pricing/).

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

Provider and consumer in one account: two VPCs, an internal Network Load Balancer, an encrypted topic, the service with
every input that fits a Network Load Balancer, and the consumer endpoint that it accepts. `firewall_service` is a second
service, for the Gateway Load Balancer of a firewall.

**Replace** `Z0123456789ABCDEFGHIJ` with the ID of your public zone, `orders.example.com` with your domain and
`444455556666` with the consumer account.

These cannot be combined: `network_load_balancer_arns` with `gateway_load_balancer_arns`; `private_dns` and
`supported_regions` with Gateway Load Balancers; `accept_connections` with `acceptance_required = false`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Letters, digits and `_ . -`. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. The governance tags always win. | `map(string)` | `{}` | No |
| `network_load_balancer_arns` | Label to NLB ARN. One of the two load balancer inputs is needed. | `map(string)` | `{}` | No |
| `gateway_load_balancer_arns` | Label to GWLB ARN. | `map(string)` | `{}` | No |
| `allowed_principals` | Label to the ARN of an account (`:root`), role or user. | `map(string)` | `{}` | No |
| `allow_all_principals` | Lets every AWS account ask for a connection. | `bool` | `false` | No |
| `acceptance_required` | Connections wait until accepted. | `bool` | `true` | No |
| `accept_connections` | Label to endpoint ID. | `map(string)` | `{}` | No |
| `private_dns` | `{ name, verify = false, wait_for_verification = false }`. | `object({...})` | `null` | No |
| `supported_regions` | More Regions of consumers. NLB only. | `set(string)` | `[]` | No |
| `supported_ip_address_types` | `ipv4`, `ipv6` or both. `ipv6` needs dualstack load balancers. | `set(string)` | `["ipv4"]` | No |
| `notifications` | `{ sns_topic_arn, events = ["Connect", "Accept", "Reject", "Delete"] }`. | `object({...})` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`, see [Alarms](#alarms). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Service ID. | No |
| `arn` | Service ARN, for IAM policies of who manages the service. | No |
| `service_name` | Used by `endpoints[*].service_name` of `network/vpc-endpoint`. | No |
| `availability_zones` | Zones of the service, for the subnets of the consumer. | No |
| `private_dns_name_configuration` | `{ name, type, value, state }` of the record that proves the domain, or null. For `records` of `network/route53/zone`. | No |
| `alarm_arns` | Alarm key to ARN, for a composite alarm. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| Switching between Network and Gateway Load Balancers | Likely a new service with a new name (not tested) |
| Adding or removing a load balancer | In place. AWS refuses to remove one while endpoints are connected |
| Destroy | Fails while consumers have endpoints. Reject them first (`accept_connections` entries are rejected on destroy) |
| A new Availability Zone on the load balancer | The service may not take it by itself; enable it in the console |
| A label of `allowed_principals` or `accept_connections` | Removes and adds it again; for a connection that means reject, which the consumer cannot undo |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| Consumer: service not found | The consumer is not an allowed principal | `allowed_principals` |
| Consumer endpoint stays `pendingAcceptance` | Not accepted | `accept_connections` |
| Destroy fails | Endpoints are still connected | Reject them or ask the consumers to delete |
| Connections time out | Security group or target health of the load balancer | Check the target group |
| Verification stays pending | The TXT record is missing or in the wrong zone | Check with `nslookup -type=TXT` |

### Sandbox test

`tests/sandbox` creates a VPC, a Network Load Balancer, a key and a topic, the service, a consumer endpoint, and then
accepts it with every option. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Run it with `-var sandbox_zone=<zone> -var sandbox_other_region=<Region>`.
- The KMS key stays in "Pending deletion" for 7 days. The load balancer and the endpoint cost money while it runs.
- It does not verify a domain, and does not cover a Gateway Load Balancer or a second account.

## AWS References

- Create a service: <https://docs.aws.amazon.com/vpc/latest/privatelink/create-endpoint-service.html>
- Principals, acceptance, Regions: <https://docs.aws.amazon.com/vpc/latest/privatelink/configure-endpoint-service.html>
- Cross-Region access: <https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-share-your-services.html>
- Domain verification: <https://docs.aws.amazon.com/vpc/latest/privatelink/manage-dns-names.html>
- Metrics: <https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-cloudwatch-metrics.html>
