# AWS Global Accelerator Module

Creates one AWS Global Accelerator standard accelerator with its listeners and one endpoint group
per listener and Region. The accelerator gives clients two static anycast IP addresses (four with
dual-stack) on the AWS edge network and routes TCP and UDP traffic to the closest healthy endpoint
group: Application Load Balancers, Network Load Balancers, EC2 instances or Elastic IP addresses
that the caller owns. Flow logs go to an S3 bucket the caller owns. CloudWatch alarms are optional.

**Region.** Global Accelerator's control plane and its CloudWatch metrics are in US West (Oregon),
`us-west-2`. The `aws` provider passed to this module must be configured with
`region = "us-west-2"` in the `aws` partition; a precondition on the accelerator fails the plan
otherwise. Endpoints can be in any Region. The provider (6.75.0) already sends Global Accelerator
API calls to `us-west-2` whatever its Region, but the alarms this module creates must live where
the metrics are. Pass an aliased provider when your stack's default provider is elsewhere (see the
complete example).

![Architecture](docs/architecture.svg)

### Architecture & Managed Resources

| Resource | Owned or referenced | Created when |
| --- | --- | --- |
| `aws_globalaccelerator_accelerator.this` | Owned | Always |
| `aws_globalaccelerator_listener.this[<listener>]` | Owned | One per `listeners` key |
| `aws_globalaccelerator_endpoint_group.this["<listener>/<region>"]` | Owned | One per `listeners[*].endpoint_groups` key (a Region) |
| `module.alarms` (`observability/cloudwatch/alarm`) | Owned | Alarms only when `alarms.create = true` |
| ALB, NLB, EC2 instance, Elastic IP endpoints | Referenced by ARN | Caller-owned, in any Region |
| Cross-account attachment (`attachment_arn`) | Referenced by ARN | Created in the endpoint owner's account |
| S3 bucket for flow logs | Referenced by name | Caller-owned; the module never creates or changes it |
| SNS topic for alarm actions | Referenced by ARN | Caller-owned, in `us-west-2` |
| Route 53 alias record | Not managed | The caller points a record at `dns_name` and `hosted_zone_id` |

Out of scope: custom routing accelerators (`aws_globalaccelerator_custom_routing_*`, a different
resource family with VPC subnet endpoints and port mappings), cross-account attachments
(`aws_globalaccelerator_cross_account_attachment`, owned by the endpoint account), BYOIP address
pool provisioning, the endpoints themselves, and Route 53 records.

Design notes (standard 08 sections 8.1 to 8.6):

- **Endpoints are ARNs** (standard 08 section 8.2). The module validates each ARN, derives the type
  from it and sends the `EndpointId` the API expects: the ARN for a load balancer, the instance ID
  (`i-...`) for an EC2 instance, and the allocation ID (`eipalloc-...`) for an Elastic IP. The ARN's
  Region must match the endpoint group key, and an endpoint in another account needs
  `attachment_arn` (checked by a precondition against the caller identity).
- **High availability.** Global Accelerator is a global service with no AZ setting, so the module
  has no `ha` object (standard 03 section 3.5). The two static IPs are served from independent
  network zones by AWS. The HA controls are multiple endpoint groups in different Regions, several
  endpoints per group, health checks, endpoint weights and `traffic_dial_percentage`. If no endpoint
  in a group is healthy, Global Accelerator fails open and sends traffic to all endpoints in that
  group.
- **Health checks** (`health_check`) apply to EC2 instance and Elastic IP endpoints only. Load
  balancer endpoints use their own target group health checks. UDP listeners are health checked
  over TCP. The defaults match the API: TCP, interval 30 s, threshold 3, port = the listener's first
  port.
- **Backup and recovery** (standard 03 section 3.2). AWS Backup does not support Global Accelerator,
  and the accelerator keeps no data. Exempt: recovery is re-applying this configuration. Caveat: the
  static IPs belong to the accelerator. Deleting or replacing it (for example by changing
  `accelerator.ip_addresses`) releases them for good, unless they come from your own BYOIP pool.
  Disable the accelerator (`accelerator.enabled = false`) instead of destroying it when you need to
  stop traffic but keep the IPs.
- **Recreation.** Changing a listener key, an endpoint group key (Region) or
  `accelerator.ip_addresses` replaces those resources. The accelerator name is updated in place.

### Security & Compliance Guardrails

- **KMS (standard 03 section 3.3): exception.** Global Accelerator has no encryption-at-rest
  setting and the module creates no resource that stores data at rest, so it takes no
  `kms_key_arn`, runs no inline key check and exports no `kms_key_arn` output. Flow log objects are
  encrypted by the caller's bucket. If that bucket uses SSE-KMS with a customer managed key, the
  key policy must contain this statement (from the Global Accelerator flow logs guide; the exact
  action replaces AWS's `kms:GenerateDataKey*` so it fits `security/kms` `service_principals`):

  ```json
  {
    "Sid": "AllowGlobalAcceleratorFlowLogs",
    "Effect": "Allow",
    "Principal": { "Service": "delivery.logs.amazonaws.com" },
    "Action": "kms:GenerateDataKey",
    "Resource": "*",
    "Condition": { "StringEquals": { "aws:SourceAccount": "<accelerator account id>" } }
  }
  ```

- **Flow logs are on by default** (standard 08 section 8.3). The caller sets `flow_logs.s3_bucket`
  or opts out with `flow_logs.enabled = false`; leaving both unset fails at plan time. Merge the
  `flow_logs_bucket_policy_json` output into the bucket policy. If the identity that runs Terraform
  owns the bucket and has `s3:GetBucketPolicy` and `s3:PutBucketPolicy`, Global Accelerator adds an
  equivalent policy itself; if the bucket policy is managed by Terraform elsewhere, add the
  statements there to avoid drift. Enabling flow logs also needs `logs:CreateLogDelivery` and
  `logs:DeleteLogDelivery` (resource `*`, required by the API) on the identity that applies.
- **Public exposure.** An accelerator is internet-facing by design: its static IPs accept traffic
  on every listener port. Expose only the ports you need, and restrict endpoint security groups to
  the listener (or port override) ports. For EC2 instance and Elastic IP endpoints, allow the
  Route 53 health checker ranges on the health check port only.
- **Client IP preservation** (`client_ip_preservation_enabled`) is supported for ALB, EC2 instance
  and NLB-with-security-group endpoints, not for Elastic IPs (validated). When it is on, Global
  Accelerator creates a security group named `GlobalAccelerator` in the endpoint VPC that must be
  deleted before that VPC can be deleted.
- **IAM (standard 03 section 3.4).** The module creates no role or policy, so it takes no
  `permissions_boundary_arn`. No guardrails, SCPs or deny policies.
- **Secrets (standard 06).** No input is a secret.
- **Tags (standard 12).** The accelerator carries `Application`, `Environment`, `Name`,
  `ManagedBy` and the caller's `tags`. Listeners and endpoint groups have no `tags` argument.
- AWS security guidance: <https://docs.aws.amazon.com/global-accelerator/latest/dg/security.html>.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws (`hashicorp/aws`) | >= 6.75.0 |

Validated against Terraform 1.17.3 and `hashicorp/aws` 6.75.0. The provider passed to the module
must be in `us-west-2`. Child module: `observability/cloudwatch/alarm` (same repository).

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "us-west-2"
}

module "global_accelerator" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/global-accelerator?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "edge"

  listeners = {
    https = {
      protocol    = "TCP"
      port_ranges = [{ from_port = 443, to_port = 443 }]
      endpoint_groups = {
        "us-east-1" = {
          endpoints = {
            web = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop-dev-web/0123456789abcdef" }
          }
        }
      }
    }
  }

  flow_logs = {
    s3_bucket = "shop-dev-ga-flow-logs"
  }
}
```

### Complete Production Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

provider "aws" {
  alias  = "global_accelerator"
  region = "us-west-2"
}

module "global_accelerator" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/global-accelerator?ref=<version>"

  providers = {
    aws = aws.global_accelerator
  }

  application = "shop"
  environment = "prod"
  name        = "edge"

  listeners = {
    https = {
      protocol        = "TCP"
      client_affinity = "SOURCE_IP"
      port_ranges     = [{ from_port = 443, to_port = 443 }]
      endpoint_groups = {
        "us-east-1" = {
          endpoints = {
            web    = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop-prod-web/0123456789abcdef", weight = 200, client_ip_preservation_enabled = true }
            canary = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop-prod-canary/fedcba9876543210", weight = 10 }
          }
        }
        "eu-west-1" = {
          traffic_dial_percentage = 50
          endpoints = {
            web = { arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-prod-web/0123456789abcdef", client_ip_preservation_enabled = true }
          }
        }
      }
    }
    game = {
      protocol    = "UDP"
      port_ranges = [{ from_port = 7000, to_port = 7010 }]
      endpoint_groups = {
        "ap-southeast-2" = {
          endpoints = {
            a = { arn = "arn:aws:ec2:ap-southeast-2:111122223333:elastic-ip/eipalloc-0123456789abcdef0" }
            b = { arn = "arn:aws:ec2:ap-southeast-2:111122223333:elastic-ip/eipalloc-0123456789abcdef1" }
          }
          health_check = { port = 7100, interval_seconds = 10, threshold_count = 3 }
        }
      }
    }
  }

  flow_logs = {
    s3_bucket = "shop-prod-ga-flow-logs"
    s3_prefix = "global-accelerator/edge"
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:us-west-2:111122223333:shop-prod-ops"
  }

  tags = {
    Team = "platform"
  }
}
```

Both examples are in `examples/minimal` and `examples/complete`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| `application` | Application name; first part of the rendered name and the `Application` tag. `^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$`. | `string` | **Required** | Yes |
| `environment` | Environment label: `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Accelerator name within the application. Same pattern as `application`; the rendered `<application>-<environment>-<name>` is at most 64 characters. | `string` | **Required** | Yes |
| `listeners` | Listeners keyed by a stable key, with their endpoint groups keyed by Region. See [Listener fields](#listener-fields). | `map(object({...}))` | **Required** | Yes |
| `flow_logs` | `enabled` (default `true`), `s3_bucket` (bucket name, required while enabled), `s3_prefix` (default: the rendered name; no leading or trailing `/`). | `object({...})` | `{}` | No |
| `accelerator` | `enabled` (default `true`), `ip_address_type` (`IPV4` default, or `DUAL_STACK`), `ip_addresses` (zero to two BYOIP IPv4 addresses; changing them replaces the accelerator). | `object({...})` | `{}` | No |
| `alarms` | `create` (default `false`), `sns_topic_arn` (in `us-west-2`), `disabled` (alarm keys to skip), `thresholds` (map of alarm key to threshold). See [Alarms](#alarms). | `object({...})` | `{}` | No |
| `tags` | Caller tags merged under the mandatory tags. At most 46 distinct keys counting the 4 mandatory tags; keys 1 to 128 characters, not `aws:`; values up to 256 characters. | `map(string)` | `{}` | No |

### Listener fields

| Field | Type | Default | Notes |
| --- | --- | --- | --- |
| `listeners` key | string | | `^[a-z0-9][a-z0-9_-]{0,62}$`; 1 to 10 listeners |
| `protocol` | string | **Required** | `TCP` or `UDP` |
| `client_affinity` | string | `NONE` | `NONE` (5-tuple hash) or `SOURCE_IP` (2-tuple hash) |
| `port_ranges` | `list(object({ from_port, to_port }))` | **Required** | 1 to 10 ranges, ports 1 to 65535, `from_port <= to_port`, no overlap with another range of the same protocol |
| `endpoint_groups` key | string | | AWS Region name, for example `us-east-1`; at least one per listener, at most 42 per accelerator |
| `endpoint_groups[*].endpoints` | `map(object({...}))` | `{}` | At most 10 per group, each ARN once |
| `endpoints[*].arn` | string | **Required** | ALB (`loadbalancer/app/`), NLB (`loadbalancer/net/`), EC2 instance (`instance/i-...`) or Elastic IP (`elastic-ip/eipalloc-...`) ARN in the group's Region |
| `endpoints[*].weight` | number | `128` | 0 to 255; 0 stops traffic to the endpoint |
| `endpoints[*].client_ip_preservation_enabled` | bool | `null` (AWS default) | Not allowed `true` on Elastic IP endpoints |
| `endpoints[*].attachment_arn` | string | `null` | Cross-account attachment ARN; required when the endpoint is in another account |
| `health_check.protocol` | string | `TCP` | `TCP`, `HTTP` or `HTTPS` |
| `health_check.port` | number | `null` (listener's first port) | 1 to 65535 |
| `health_check.path` | string | `null` (`/` for HTTP and HTTPS) | Only with HTTP or HTTPS; up to 255 characters matching `^/[-a-zA-Z0-9@:%_\+.~#?&/=]*$` |
| `health_check.interval_seconds` | number | `30` | `10` or `30` |
| `health_check.threshold_count` | number | `3` | 1 to 10 |
| `traffic_dial_percentage` | number | `100` | 0 to 100 |
| `port_overrides` | `list(object({ listener_port, endpoint_port }))` | `[]` | At most 10 per group; `listener_port` inside the listener's ranges and once per group; `endpoint_port` 1 to 65535, outside every listener range, and reached from one listener port across the accelerator |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | :---: |
| `id` | Accelerator ID (final part of the ARN; the `Accelerator` metric dimension) | No |
| `arn` | Accelerator ARN | No |
| `name` | Accelerator name | No |
| `endpoint` | Accelerator DNS name (same as `dns_name`; standard 04 baseline) | No |
| `dns_name` | Accelerator DNS name (IPv4 static IPs) | No |
| `dual_stack_dns_name` | Dual-stack DNS name; empty unless `DUAL_STACK` | No |
| `hosted_zone_id` | Route 53 zone ID for alias records (`Z2BJ6XQ5FK7U4H`) | No |
| `ip_sets` | List of `{ ip_family, ip_addresses }` | No |
| `listener_arns` | Map of listener key to listener ARN | No |
| `endpoint_group_arns` | Map of `<listener>/<region>` to endpoint group ARN | No |
| `alarm_arns` | Map of alarm key to alarm ARN; empty when alarms are off | No |
| `flow_logs_bucket_policy_json` | Bucket policy for `delivery.logs.amazonaws.com` on the flow log bucket and prefix; `null` when flow logs are off | No |

Module-specific outputs beyond standard 04: `dns_name`, `dual_stack_dns_name`, `hosted_zone_id`,
`ip_sets`, `listener_arns`, `endpoint_group_arns`, `flow_logs_bucket_policy_json`. There is no
`kms_key_arn` output because the module takes no key (see the KMS exception above).

## Names and Tags

- Accelerator name: `<application>-<environment>-<name>`, at most 64 characters (CreateAccelerator
  limit), letters, digits and hyphens. There is no truncation; a longer name fails at plan time.
- Alarm names: `<application>-<environment>-<name>-<alarm key>` (alarm module).
- Tags: caller `tags` first, then the four mandatory tags, which always win. The 46-key cap
  counts the mandatory tags, leaving 4 of AWS's 50 for the stack's `default_tags`.

## Alarms

Off by default. `alarms.create = true` creates these through `observability/cloudwatch/alarm`, in
the provider's Region (`us-west-2`, the only Region with Global Accelerator metrics). Namespace
`AWS/GlobalAccelerator`, dimension `Accelerator = <id>`, missing data not breaching (Global
Accelerator reports traffic metrics only while traffic flows).

| Key | Metric, statistic | Condition (default threshold) | Period x periods | Created when |
| --- | --- | --- | --- | --- |
| `unhealthy_endpoints` | `UnhealthyEndpointCount`, Maximum | >= 1 | 60 s x 3 | Always |
| `no_healthy_endpoints` | `HealthyEndpointCount`, Minimum | < 1 | 60 s x 3 | Always |
| `tcp_aga_resets` | `TCP_AGA_Reset_Count`, Sum | >= 100 | 300 s x 1 | Always |
| `flows_dropped_no_endpoint` | `Flows_Dropped_No_Endpoint_Found`, Sum | >= 1 | 300 s x 1 | `ip_address_type = "DUAL_STACK"` |

Thresholds are module defaults, not AWS guidance; override one with `alarms.thresholds` and skip
one with `alarms.disabled`. Unknown keys fail validation. Each alarm's description says what to do.

## Plan-time Validation

Each rule has a negative run in `tests/unit.tftest.hcl` (standard 08 section 8.9).

| Input | Rule |
| --- | --- |
| `application`, `name` | Pattern; rendered name at most 64 characters |
| `environment` | `dev`, `staging` or `prod` |
| `tags` | At most 46 keys with the mandatory tags; no `aws:` prefix; key 1 to 128, value up to 256 characters |
| `accelerator` | `ip_address_type` `IPV4` or `DUAL_STACK`; zero to two IPv4 `ip_addresses` |
| `flow_logs` | Bucket required while enabled; valid bucket name (not an ARN); prefix 1 to 255 characters without leading or trailing `/` |
| `listeners` | 1 to 10 listeners; key pattern; protocol; client affinity; 1 to 10 port ranges; ports 1 to 65535; `from_port <= to_port`; no overlapping ranges per protocol; at least one endpoint group per listener; at most 42 endpoint groups per accelerator; group keys are Region names; at most 10 endpoints per group; endpoint ARN format; endpoint Region matches the group; no duplicate endpoint ARN in a group; weight 0 to 255; no client IP preservation on Elastic IPs; no Elastic IPs on a dual-stack accelerator; `attachment_arn` format; health check protocol, port (1 to 65535), interval (10 or 30), threshold (1 to 10), path (HTTP or HTTPS only, pattern); traffic dial 0 to 100; port override count, listener port, endpoint port and reuse rules |
| `alarms` | `sns_topic_arn` in `us-west-2`; known `disabled` and `thresholds` keys; thresholds >= 0 |
| Precondition, accelerator | Provider partition `aws` and Region `us-west-2` |
| Precondition, endpoint group | Endpoint in another account needs `attachment_arn` |

## Quotas and Limits

From <https://docs.aws.amazon.com/global-accelerator/latest/dg/limits-global-accelerator.html>.
Quotas are managed in the Service Quotas console in `us-east-1`.

| Quota | Value | Adjustable | Module behaviour |
| --- | --- | --- | --- |
| Standard accelerators per account | 20 | Yes | Not checked (account quota) |
| Listeners per accelerator | 10 | Yes | Checked at plan time (see Deviations) |
| Port ranges per listener | 10 | No | Checked |
| Endpoint groups per accelerator (all listeners) | 42 | No | Checked |
| Endpoints per endpoint group | 10 | Some types | Checked (the CreateEndpointGroup array maximum is 10) |
| Port overrides per endpoint group | 10 | Yes | Checked (the provider also limits it to 10) |

## Operations and Caveats

- Creating, updating and deleting accelerators can take several minutes; the provider waits for
  the accelerator to be deployed (timeouts 30 minutes). Deletion disables the accelerator first.
- Flow logs reach the bucket about every 5 minutes and reliably about four hours after enabling.
  CloudWatch vended-log charges apply.
- When `client_ip_preservation_enabled` is on, delete the `GlobalAccelerator` security group in the
  endpoint VPC before deleting that VPC.
- A port override does not move the health check: health checks keep the original port.
- Failure modes: an endpoint fails its health check (alarm `unhealthy_endpoints`; fix the endpoint
  or its security group); all endpoints in a group are unhealthy (alarm `no_healthy_endpoints`;
  traffic fails open to every endpoint; dial the Region down); TCP resets from the accelerator
  (alarm `tcp_aga_resets`); IPv6 flows with no dual-stack endpoint (alarm
  `flows_dropped_no_endpoint`).

## Deviations from the Spec and the Standard

- **Listener count (standard 08 section 8.9).** The standard does not check adjustable quotas at
  plan time. The request asked for "at most 10 listeners per accelerator", so the module checks the
  default quota of 10. An account with a raised quota must change this check.
- **KMS (standard 03 section 3.3).** Not applicable; documented above.
- **`ha` object (standard 03 section 3.5).** Not applicable; the HA controls are the endpoint groups.
- **Overlapping port ranges** are rejected only for the same protocol. A TCP and a UDP listener may
  share a port (for example 53). The API rejects ports that are "not unique for this accelerator";
  the AWS pages read for this module do not say whether that spans protocols. Confirm in the
  sandbox.

## Testing

- `tests/unit.tftest.hcl`: mock provider, `command = plan`, no AWS access. Positive runs for the
  defaults, a complete two-listener configuration (ALB, NLB, EC2 instance and Elastic IP endpoint
  IDs, port overrides, HTTP health checks, alarms), alarm thresholds and dimensions, dual-stack
  alarms, the flow log opt-out, a cross-account endpoint with an attachment, a TCP and a UDP
  listener on one port and the tag cap. Both preconditions and every validation block have a
  negative run.
- No sandbox integration test ships yet (see Open Items).

## Open Items

- `tests/sandbox/integration.tftest.hcl` (standard 07 step 7) is not written.
- The `aws:SourceAccount` condition in `flow_logs_bucket_policy_json` follows the CloudWatch Logs
  vended-log guidance; the Global Accelerator page shows the policy without conditions. Confirm
  delivery in the sandbox.

## References

- Provider: `website/docs/r/globalaccelerator_accelerator.html.markdown`,
  `globalaccelerator_listener.html.markdown`, `globalaccelerator_endpoint_group.html.markdown`
  (hashicorp/terraform-provider-aws v6.75.0) and `internal/service/globalaccelerator` (schema and
  the `us-west-2` client override).
- Quotas: <https://docs.aws.amazon.com/global-accelerator/latest/dg/limits-global-accelerator.html>
- Flow logs: <https://docs.aws.amazon.com/global-accelerator/latest/dg/monitoring-global-accelerator.flow-logs.html>
- CloudWatch metrics: <https://docs.aws.amazon.com/global-accelerator/latest/dg/cloudwatch-monitoring.html>
- Health checks: <https://docs.aws.amazon.com/global-accelerator/latest/dg/about-endpoint-groups-health-check-options.html>
- Endpoint weights: <https://docs.aws.amazon.com/global-accelerator/latest/dg/about-endpoints-endpoint-weights.html>
- Port overrides: <https://docs.aws.amazon.com/global-accelerator/latest/dg/about-endpoint-groups-port-override.html>
- Client IP preservation: <https://docs.aws.amazon.com/global-accelerator/latest/dg/preserve-client-ip-address.html>
- Endpoints: <https://docs.aws.amazon.com/global-accelerator/latest/dg/about-endpoints.html>
- API: <https://docs.aws.amazon.com/global-accelerator/latest/api/API_CreateAccelerator.html>,
  `API_CreateListener.html`, `API_CreateEndpointGroup.html`, `API_EndpointConfiguration.html`
- Security: <https://docs.aws.amazon.com/global-accelerator/latest/dg/security.html>
- Well-Architected reliability pillar: <https://docs.aws.amazon.com/wellarchitected/latest/reliability-pillar/welcome.html>
