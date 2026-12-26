# AWS Global Accelerator Module

Creates a standard AWS Global Accelerator: two fixed IP addresses that take your users onto the AWS network close to
them and on to the closest healthy endpoint. Endpoints are Application or Network Load Balancers, EC2 instances and
Elastic IP addresses, in one Region or many, in one account or many.

With only the required inputs it creates an enabled IPv4 accelerator without listeners. It takes no traffic, and AWS
bills it by the hour.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | One for several apps on different ports. Only when users need two fixed addresses, or a switch between Regions within seconds |
| Price while idle | Each accelerator by the hour |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `listeners[*].endpoint_groups[*].endpoints[*].id` | `network/load-balancer` `arn`, `compute/ec2` `id` | Where the traffic goes |
| `listeners[*].endpoint_groups[*].endpoints[*].attachment_arn` | `network/load-balancer` `global_accelerator_attachment_arn` | The permission of the owner, when the load balancer is in another account |
| `flow_logs.s3_bucket` | `storage/s3/standard` `ready` | A log of the traffic. `ready` waits for the bucket policy |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |

## Used by

| Output | Goes to |
| --- | --- |
| `dns_name` | `network/route53/zone` `records[*].alias.name` |
| `hosted_zone_id` | `network/route53/zone` `records[*].alias.zone_id` |

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `alarms.create` | `false` | `true` | `true` | `true` |

Leave it out in dev and uat: the load balancer answers without it. For a website take `network/cloudfront`.

## Architecture & Managed Resources

```mermaid
flowchart LR
  in[listeners] --> listener["aws_globalaccelerator_listener.this[listener]"]
  in --> group["aws_globalaccelerator_endpoint_group.this[listener_group]"]
  acc[aws_globalaccelerator_accelerator.this] -->|accelerator_arn| listener
  listener -->|listener_arn| group
  group -->|endpoint_id| endpoints[ALB, NLB, EC2, Elastic IP]
  owner[Attachment of another account] -->|attachment_arn| group
  logs[flow_logs] --> acc
  acc -->|flow logs| bucket[Your S3 bucket]
  acc -->|flow_logs_bucket_policy_statements| bucket
  alarms[alarms] --> alarm["aws_cloudwatch_metric_alarm.this[key]"]
  group --> alarm
  alarm --> topic[Your SNS topic in us-west-2]
  acc -->|dns_name, hosted_zone_id| dns[Route 53 alias record]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_globalaccelerator_accelerator.this` | Always | `enabled`, `ip_address_type`, `ip_addresses`, `flow_logs` |
| `aws_globalaccelerator_listener.this["<listener>"]` | One per entry | `listeners` |
| `aws_globalaccelerator_endpoint_group.this["<listener>_<group>"]` | One per group | `listeners[*].endpoint_groups` |
| `aws_cloudwatch_metric_alarm.this["<key>"]` in `us-west-2` | Two for each group with endpoints | `alarms` |

The accelerator is named `<application>-<environment>-<name>`, at most 64 characters.

### Choosing inputs

| You need | Use |
| --- | --- |
| Fixed IP addresses in front of an application | `listeners` with one endpoint group |
| Failover to a second Region | A second entry in `endpoint_groups` |
| To move traffic slowly to a Region | `traffic_dial_percentage` of its group |
| To split traffic inside a Region | `weight` of the endpoints. 0 sends nothing |
| A user to stay on one endpoint | `client_affinity = "SOURCE_IP"` |
| Another port on the endpoints than the clients use | `port_overrides` |
| The address of the client at the endpoint | `client_ip_preservation = true` |
| IPv6 as well | `ip_address_type = "DUAL_STACK"` |
| A load balancer of another account | `attachment_arn`, see [Accounts and Regions](#accounts-and-regions) |
| Your own IP addresses | `ip_addresses` |

Fields of an endpoint:

| Field | Meaning |
| --- | --- |
| `id` | ARN of an ALB or NLB, EC2 instance ID, or Elastic IP allocation ID. For another account it must be an ARN |
| `weight` | 0 to 255, default 128 |
| `client_ip_preservation` | Default `false`, see below |
| `attachment_arn` | Cross-account attachment of the owner |

Rules that prevent mistakes. The module checks them at plan, except the two about load balancers:

- **One group for each Region in a listener.** An endpoint given by ARN must be in the Region of its group.
- **Client IP preservation** must be `true` for an EC2 instance, and `false` for an Elastic IP address.
- **Set it to `true` for an internal ALB too.** AWS always keeps the client address there. The module cannot see that a load
  balancer is internal.
- **For an internet-facing ALB the module default is `false`**, while the AWS console turns it on. An NLB needs a
  security group to keep the client address.
- **Dual stack** needs `client_ip_preservation = true` on every endpoint, takes no Elastic IP address, and the endpoints
  must be dual stack themselves.
- **Port overrides:** `listener_port` is a port of the listener. `endpoint_port` is in no listener range, and belongs to
  one listener port only. Health checks do not follow an override.

### Health checks

- For a **load balancer**, AWS uses the health checks of the load balancer. `health_check` of the group does not change them.
- For **EC2 and Elastic IP** endpoints, `health_check` counts. Allow the health check port from the Route 53 health checker
  ranges. A UDP listener is checked with TCP, so the endpoint needs a TCP server on that port.
- When no endpoint is healthy, Global Accelerator sends traffic anyway. Watch the alarms.

### Flow logs

Off by default. `flow_logs = { s3_bucket = <name> }` turns them on. The module creates no bucket. The bucket needs:

| Need | How with the modules of this repository |
| --- | --- |
| A bucket policy that lets `delivery.logs.amazonaws.com` write, limited to your account | `policy_statements = module.<this>.flow_logs_bucket_policy_statements` of `storage/s3/standard` |
| With a customer managed key: `kms:GenerateDataKey` for `delivery.logs.amazonaws.com` | `service_principals` of `security/kms`, as in the complete example |
| A lifecycle rule, or the files stay for ever | `lifecycle_configuration` of `storage/s3/standard`. The example keeps 3 days |

- The role that applies Terraform needs `logs:CreateLogDelivery`, `logs:DeleteLogDelivery`, `s3:GetBucketPolicy` and
  `s3:PutBucketPolicy`. With the last two, AWS may add its own statements to the bucket policy, and the next apply of the
  bucket removes them again.
- The module cannot wait for the bucket policy: a `depends_on` on the bucket module makes a cycle with the output. AWS
  turns the logs on only after the accelerator is deployed. If the first apply still fails on the bucket, apply again.
- The files arrive within about an hour. CloudWatch vended log charges apply.

### Alarms

Off by default. They are in `us-west-2`, where Global Accelerator publishes its metrics, so `sns_topic_arn` must be a
topic in `us-west-2`. Your provider can be in any Region. An encrypted topic needs a key that lets
`cloudwatch.amazonaws.com` use it.

| Key | Fires when | Default threshold |
| --- | --- | --- |
| `<listener>_<group>_no_healthy_endpoints` | The Region of the group has fewer healthy endpoints than the threshold, for 3 minutes | 1 |
| `<listener>_<group>_unhealthy_endpoints` | The group has at least that many unhealthy endpoints, for 3 minutes | 1 |

Groups without endpoints have no alarm. Missing data does not raise one: with no traffic AWS may send no data.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | Endpoints of another account: the **owner of the endpoint** sets your account in `global_accelerator_account_ids` of [`load-balancer`](../load-balancer/README.md), and you pass its output `global_accelerator_attachment_arn` as `attachment_arn` |
| Create it in another Region | Global: the provider calls `us-west-2` by itself. One call covers every Region |
| Copy it to other Regions | Not needed. Add endpoint groups for other Regions |

For a server or an Elastic IP of another account the owner makes the `aws_globalaccelerator_cross_account_attachment` with plain Terraform.

### Not covered

- **Custom routing accelerators:** AWS denies all traffic to them until `AllowCustomRoutingTraffic` is called, and the
  provider has no resource for that.

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-23.

| Setting | How to set it |
| --- | --- |
| An IP address from a BYOIP range that another account shares | Console or AWS CLI: `aws_globalaccelerator_accelerator` has no attachment argument |
| Bringing your own address range to AWS | AWS CLI, before `ip_addresses` |

### Cost

- A fixed price for each hour that the accelerator exists, **also while `enabled = false`**.
- A data transfer premium per GB, in the direction with more traffic, on top of normal data transfer.
- The public IPv4 addresses.
- Alarms, and with flow logs the vended log delivery and the S3 storage.

Prices: <https://aws.amazon.com/global-accelerator/pricing/>

## Security & Compliance Guardrails

- **The accelerator is public.** That is what it is for. Listeners open only the ports that you name.
- TCP and UDP pass through. TLS ends at the endpoint, so set the TLS policy there.
- With client IP preservation, traffic to the endpoint passes no Network Firewall, no Gateway Load Balancer and no
  network ACL rules as other traffic does. See
  [the AWS caveats](https://docs.aws.amazon.com/global-accelerator/latest/dg/about-endpoints.sipp.html).
- The flow log statements name only the log delivery service and your account.

The complete example skips the scanner rule `AWS-0089` on the flow log bucket: it is a log bucket itself, and access
logs of it would need one more bucket.

### Baseline features

| Point | Behaviour |
| --- | --- |
| Deletion protection | Not supported by Global Accelerator. See [Lifecycle](#lifecycle-and-recreation) |
| Backup and recovery | Nothing to back up: apply again. Deleted IP addresses do not come back |
| KMS encryption | No input: the accelerator stores no data. The flow log bucket has its own encryption |
| Encryption in transit | TCP and UDP pass through. Encrypt in your application or at the endpoint |
| Logs | Flow logs to your bucket, off by default. The bucket sets the retention |
| Alarms and alerts | Two for each endpoint group, off by default. No events to alert on |
| IAM | No role is created |
| Public access | Public by nature |
| High availability | Global, with addresses in separate network zones. Add endpoints in two zones or two Regions |
| Secrets | None |
| Cost | Hourly while it exists. Nothing grows, except flow logs without a lifecycle rule |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet. On 2026-12-23
Global Accelerator was on none of the AWS maintenance, sunset or shutdown lists.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

One accelerator with an internal load balancer in Ireland, a load balancer of another account in Virginia, an Elastic IP for UDP,
flow logs and alarms. It also creates the keys, the bucket, the topic, the VPC, the security group and the load balancer.
The load balancer is internal: users reach it only through the accelerator. The VPC needs an internet gateway, which the
`public` tier brings. All account IDs are placeholders.

Before you copy it:

- Remove `ip_addresses` unless you brought your own range to Global Accelerator.
- The load balancer of the partner must exist.
- Associate the Elastic IP with your server. AWS wants an endpoint to be a resource that is in use.

Not in one example together:

- `ip_address_type = "DUAL_STACK"`: it needs dual stack endpoints with client IP preservation and takes no Elastic IP.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. Letters, digits and hyphens. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name. Letters, digits and hyphens. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. `Application`, `Environment`, `Name` and `ManagedBy` always win. | `map(string)` | `{}` | No |
| `enabled` | `false` stops the traffic and keeps the addresses. Still billed. | `bool` | `true` | No |
| `ip_address_type` | `IPV4` or `DUAL_STACK`. | `string` | `"IPV4"` | No |
| `ip_addresses` | At most 2 IPv4 addresses of your own range (BYOIP). A change replaces the accelerator. | `list(string)` | `[]` | No |
| `listeners` | Listener key to `{ protocol = "TCP", port_ranges = [{ from_port, to_port }], client_affinity = "NONE", endpoint_groups = {} }`. Group key to `{ region, traffic_dial_percentage = 100, health_check = { protocol = "TCP", port, path, interval_seconds = 30, threshold_count = 3 }, port_overrides = [{ listener_port, endpoint_port }], endpoints = {} }`. Endpoint key to `{ id, weight = 128, client_ip_preservation = false, attachment_arn }`. Keys: a letter first, then lower case letters, digits and hyphens. | `map(object({...}))` | `{}` | No |
| `flow_logs` | `{ s3_bucket, s3_prefix = "flow-logs" }`. `null` is off. | `object({...})` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn = null, disabled = [], thresholds = {} }`. See [Alarms](#alarms). The topic is in `us-west-2`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the accelerator, which is its ARN. | No |
| `arn` | ARN of the accelerator. | No |
| `dns_name` | DNS name. For an alias record in `network/route53/zone`. | No |
| `dual_stack_dns_name` | DNS name for IPv4 and IPv6. Empty for `IPV4`. | No |
| `hosted_zone_id` | Hosted zone ID for the alias record. | No |
| `ip_addresses` | The fixed addresses. For allow lists. | No |
| `flow_logs_bucket_policy_statements` | For `policy_statements` of `storage/s3/standard`. Empty without `flow_logs`. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm in `us-west-2`. | No |

## Lifecycle and Recreation

**Deleting the accelerator loses its fixed IP addresses.** AWS refuses to delete an enabled accelerator, and the
provider disables it first by itself: `terraform destroy` is not stopped. Protect it with an IAM policy that denies
`globalaccelerator:DeleteAccelerator`.

| Change | Effect |
| --- | --- |
| `enabled = false` | No traffic. Addresses and bill stay |
| `ip_addresses` | **Replaces the accelerator.** New DNS name, and addresses that AWS gave are lost |
| `application`, `environment`, `name` | Renames in place |
| `ip_address_type` | In place. AWS cannot change an IPv4 accelerator with an NLB endpoint to dual stack: remove the endpoint first |
| Renaming a listener key | Replaces the listener. The same ports can clash while both exist: remove it first, then add it |
| Renaming a group key, or a new `region` | Replaces the endpoint group |
| Removing an endpoint | Traffic to it stops. The resource stays |

### Traps

- **Remove an endpoint before you delete its load balancer or instance.**
- Client IP preservation creates network interfaces and a security group named `GlobalAccelerator` in your VPC. While the
  group exists, the VPC cannot be deleted. Remove the endpoints first; you may have to delete the group by hand.
- Metrics, logs in the console and alarms are in `us-west-2`.

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| An endpoint stays unhealthy | Load balancer targets, security group or health check port | Look at the target health of the load balancer first |
| `AccessDenied` for a cross-account endpoint | Your account or accelerator is not a principal, or the resource is not listed | The owner changes the attachment |
| Flow logs fail to turn on | The bucket policy or the key policy is missing | See [Flow logs](#flow-logs) |
| A connection takes seconds to start | Collisions, when clients also reach the endpoint directly | Do not send direct traffic too, or use `port_overrides` |

Quotas per account and accelerator, such as 10 listeners, 42 endpoint groups and 10 endpoints in a group:
<https://docs.aws.amazon.com/global-accelerator/latest/dg/limits-global-accelerator.html>

### Sandbox test

`tests/sandbox` creates a VPC, an internet-facing NLB, a key, a bucket and an accelerator with flow logs and alarms, and
then turns the extras off. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Set `-var sandbox_region=<Region>`, the Region of your provider. The zones `a` and `b` are used.
- It costs money while it runs. The accelerator takes some minutes to create and to delete.
- The KMS key stays in "Pending deletion" for 7 days. The test does not cover another account, BYOIP or the topic.

## AWS References

- Endpoints and their requirements: <https://docs.aws.amazon.com/global-accelerator/latest/dg/about-endpoints.html>
- Cross-account access: <https://docs.aws.amazon.com/global-accelerator/latest/dg/cross-account-resources.html>
- Client IP preservation: <https://docs.aws.amazon.com/global-accelerator/latest/dg/preserve-client-ip-address.html>
- Flow logs: <https://docs.aws.amazon.com/global-accelerator/latest/dg/monitoring-global-accelerator.flow-logs.html>
- Metrics: <https://docs.aws.amazon.com/global-accelerator/latest/dg/cloudwatch-monitoring.html>
- Custom routing: <https://docs.aws.amazon.com/global-accelerator/latest/dg/about-custom-routing-how-it-works.html>
