# AWS ACM Certificate Module

One TLS certificate for one or more domains. The module proves in Route 53 that the domains are yours, and waits until AWS has issued the certificate. AWS renews it by itself.

You only need `domain_name` and `zone_id`. The certificate is free.

It can also make an [ACME endpoint](#acme-endpoints), where servers outside AWS get their own certificates, with or without a certificate in the same call.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | One for each load balancer, website or API. In `us-east-1` for CloudFront. An ACME endpoint once for each environment |
| Price while idle | None. With `acme` you pay only for calls of the clients above a free number in a month |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `zone_id` | `network/route53/zone` `id` | Proves that the name is yours, and renews by itself |
| `other_zone_ids[*]` | `network/route53/zone` `id` | The same for names in other zones |
| `acme.domains[*].zone_id` | `network/route53/zone` `id` | AWS writes the proof for ACME there |
| `alarms.sns_topic_arn` | `integration/sns` `arn` | Who gets the alarms |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears of a certificate that expires |

## Used by

| Output | Goes to |
| --- | --- |
| `arn` | 17 inputs of other modules, such as `analytics/opensearch/domain` `custom_domain.certificate_arn`, `analytics/redshift` `serverless.custom_domain.certificate_arn`, `hosting/amplify` `domains[*].certificate_arn`, `integration/api-gateway/http` `domain.certificate_arn`, `integration/api-gateway/http` `domain.ownership_certificate_arn`, `integration/api-gateway/rest` `domain.certificate_arn`, `integration/api-gateway/rest` `domain.ownership_certificate_arn`, `integration/appsync/events` `domain.certificate_arn`. All are in `catalog.json` |

## Values by environment

The same in every environment. Each has its own names, such as `app.dev.example.com`, and its own certificate.

## Architecture & Managed Resources

```mermaid
flowchart LR
  zone[network/route53/zone] -->|zone_id| record["aws_route53_record.validation[name]"]
  names[domain_name, other_names] --> cert["aws_acm_certificate.this"]
  cert --> record
  record --> valid["aws_acm_certificate_validation.this"]
  valid -->|arn| use[network/load-balancer, network/cloudfront, integration/api-gateway]
  cert -->|validation_records| other[Another DNS service]
  cert --> alarm["module.alarms"]
  cert --> alert["aws_cloudwatch_event_rule.alert[label]"]
  acmein[acme] --> endpoint["aws_cloudcontrolapi_resource.acme_endpoint"]
  zone -->|zone_id| domain["aws_cloudcontrolapi_resource.acme_domain[domain]"] --> endpoint
  clientrole["aws_iam_role.acme_client[label]"] --> client["aws_cloudcontrolapi_resource.acme_client[label]"] --> endpoint
  endpoint -->|acme_directory_url| program[Certbot, cert-manager]
  endpoint --> alarm
  endpoint --> alert
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_acm_certificate.this` | Once | `domain_name`, `other_names`, `key_algorithm`, `exportable`, `private_ca` |
| `aws_route53_record.validation["<name>"]` | One per name. A wildcard shares the record of its domain | `validation = "dns"` |
| `aws_acm_certificate_validation.this` | On | `wait_minutes` |
| `aws_cloudcontrolapi_resource.acme_endpoint[0]`, `.acme_domain["<domain>"]`, `.acme_client["<label>"]` | Off. One endpoint, one per domain and one per client | `acme` |
| `aws_iam_role.acme_client["<label>"]` with its policy | One per client without `role` | `acme.clients`, `permissions_boundary_arn` |
| `terraform_data.region`, `.acme_endpoint`, `.acme_domain`, `.acme_client` | Nothing in AWS. They keep the names of roles, and replace what AWS cannot change | - |
| Alarm, by [`alarm`](../../observability/cloudwatch/alarm/README.md) | Off | `alarms` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | One per entry | `alerts` |

### Choosing inputs

| You need | Use |
| --- | --- |
| A certificate for a domain in Route 53 | `domain_name`, `zone_id` |
| Several names | `other_names`, and `other_zone_ids` for names in another zone |
| All names one level below | `other_names = ["*.example.com"]`. It does not cover `example.com` itself |
| A domain at another DNS service | `validation = "dns_elsewhere"`, see below |
| **CloudFront** | A second call with a provider in **us-east-1** |
| A server outside AWS, once | `exportable = true`. You copy the certificate at each renewal |
| Servers outside AWS or Kubernetes, that renew by themselves | `acme` |
| Names that exist only inside your networks | `private_ca`. The authority itself has a high fixed price |

### A domain at another DNS service

1. Apply with `validation = "dns_elsewhere"` and `wait_minutes = 0`.
2. Make the records of `validation_records` at your DNS service. **Leave them there for ever:** AWS needs them for each renewal.
3. Remove `wait_minutes` and apply again. Now the module waits until the certificate is issued.

### ACME endpoints

ACME is the protocol of Certbot, cert-manager and others: the program asks for a certificate, and renews it by itself. The endpoint is your own server for it, run by AWS.
The certificates are public and end after 45 days. **They do not work with load balancers, CloudFront and API Gateway:** AWS never has their private key. For those use `domain_name`.

1. **Apply** with `acme.domains` and `acme.clients`. With `zone_id` AWS writes the validation record by itself. Without it, read the record with `aws acm describe-acme-domain-validation` or in the console
   and make it at your DNS service within 72 hours. **Leave it there for ever.** The provider does not return the record.
2. **Read the credentials** of each client, a key ID and a secret, outside of Terraform, and give them only to this client:

   ```bash
   aws acm get-acme-external-account-binding-credentials --acme-external-account-binding-arn <ARN from acme_client_arns>
   ```

3. **Register** the client with the address in `acme_directory_url` and the credentials, before they end (`expires_after_days`). Let it wait 120 seconds for a certificate, and ask for keys of `RSA_2048` or `EC_secp384r1`.

- **The secret is never in the Terraform state, the plan or an output.** AWS gives it only through the call above, and the module does not make this call. Whoever has the right
  `acm:GetAcmeExternalAccountBindingCredentials` can read it at any time. To keep a copy, a person writes it into a secret of `security/secrets-manager`.
- **Taking a client away does not stop it.** A program that registered already keeps its account. **With the role of the module it can issue nothing more, because the role goes too.** A client with the same label later gives the old program its rights back, so take a new label. With your own `role`, revoke its account with `aws acm revoke-acme-account`.
- **What a client may do** is in its role: only certificates for `names`, or for all domains of the endpoint without it. A wildcard such as `*.example.com` in `names` also allows `a.b.example.com`. `can_revoke` allows revoking, and IAM cannot limit that to its own certificates.
- `EC_prime256v1` is not offered: [AWS refuses it from January 6, 2027](https://docs.aws.amazon.com/acm/latest/userguide/acm-acme.html). Certbot before 5.11 asks for it by default.
- Nobody renews for a client that is broken. Use `alerts` with `expiring`: it comes each day from 30 days before the end, so with 45 days it can come also when everything is fine.
- Clients in a VPC without internet need the endpoint `com.amazonaws.<region>.acm-acme-enroll` with private DNS.
- AWS allows 50 endpoints in a Region, 1,500 domains and 1,000 clients for each, and 100 names for each certificate.

The provider has no resource for it, so the module uses Cloud Control. The role that runs Terraform needs `acm:` `Create`, `Describe`, `Update` and `Delete` of `AcmeEndpoint` and `AcmeDomainValidation`,
`Create`, `Describe` and `Delete` of `AcmeExternalAccountBinding`, `TagResource`, `UntagResource` and `ListTagsForResource`; `route53:ChangeResourceRecordSets`, `GetHostedZone` and `GetChange` for `zone_id`;
`iam:PassRole` for the roles of the clients; and `cloudformation:` `CreateResource`, `GetResource`, `UpdateResource`, `DeleteResource`, `GetResourceRequestStatus` and `DescribeType`.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }`. The zone must be in the same account, or use `dns_elsewhere` |
| Use it from another account | Not supported by AWS: make one there |
| Create it in another Region | `providers = { aws = aws.<alias> }` |
| Copy it to other Regions | Not supported by AWS. Call the module once for each Region: the validation record is the same |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-27.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Validation through CloudFront (HTTP) | CloudFront does it itself | |
| Validation record of an ACME domain without `zone_id` | Console, or `aws acm describe-acme-domain-validation` | Use `zone_id` |
| Accounts of ACME clients | They register themselves. `aws acm revoke-acme-account` stops one | |

### Not covered

| Left out | Reason |
| --- | --- |
| Your own imported certificate: `certificate_body`, `certificate_chain`, `private_key`, `private_key_wo`, `private_key_wo_version` | Its private key would have to pass through Terraform, and [AWS does not renew it](https://docs.aws.amazon.com/acm/latest/userguide/import-certificate.html) |
| `role_arn`, `schema` and `type_version_id` of the Cloud Control resources | The role that runs Terraform makes them, with the current version of the type |
| Routing of the validation records: `set_identifier`, `health_check_id` and `weighted_routing_policy`, `failover_routing_policy`, `latency_routing_policy`, `geolocation_routing_policy`, `geoproximity_routing_policy`, `cidr_routing_policy`, `multivalue_answer_routing_policy` | AWS must always see the same answer. For your own records use [`network/route53/zone`](../../network/route53/zone/README.md) |

## Security & Compliance Guardrails

- The private key never leaves AWS, unless you set `exportable`.
- A new certificate is ready before the old one goes, so a change causes no gap.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered. AWS refuses to delete a certificate that is in use. |
| Backup | Not needed: AWS can issue a new one. |
| Encryption | AWS protects the private key. There is no KMS setting. |
| Encryption in transit | This is what the certificate is for. The TLS version is a setting of the load balancer or CloudFront. |
| Logging | Not offered. Changes are in CloudTrail. |
| Alarms | Off. `alarms` for the days that are left, `alerts` for events. |
| IAM | One role for each ACME client, or yours. It may only issue certificates for its names, and only through ACME. |
| Public access | The names are in a public list, unless `transparency_log = false`. An ACME endpoint can be reached from the internet, and nobody can register without credentials. |
| High availability | Regional, run by AWS. |
| Secrets | None in the state, also not the credentials of ACME clients. |
| Cost | Free, also with `exportable`. ACME costs only above a free number of calls in a month. The authority of `private_ca` is paid: [prices](https://aws.amazon.com/certificate-manager/pricing/). |

### Alarms and alerts

| Kind | Key | When |
| --- | --- | --- |
| Alarm | `days_to_expiry` | Fewer than 30 days are left. AWS renews a public certificate 45 days before the end, and a private one 60 days |
| Alarm | `issuance_failed` | The ACME endpoint refused 1 certificate or more in 5 minutes. Wrong credentials and domains that are not allowed do not count: only the client sees them. [Metrics](https://docs.aws.amazon.com/acm/latest/userguide/cloudwatch-metrics.html) |
| Alert | `expiring`, `expired` | The certificate ends soon, or has ended |
| Alert | `action_required` | AWS cannot renew it, mostly because the validation record is gone. Not for certificates of ACME |
| Alert | `available` | It was issued or renewed |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-24: no resource is deprecated in provider 6.75.0, and ACM is on none of the AWS maintenance, sunset or shutdown lists. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

- `certificate` is for names in two zones, with an alarm and alerts, and `cloudfront_certificate` is for CloudFront in us-east-1.
- `partner_certificate` is for a domain at another DNS service.
- `mail_certificate` is proved by a mail to the owner of `example.org`. **Only for a domain whose DNS you cannot change:** AWS ends this during 2027.
- `internal_certificate` comes from your own AWS Private CA, for a name that exists only inside your networks.

- `acme` is an endpoint for servers outside AWS, with three clients: one with few names, one with new credentials, and one with your own role. The record for `shop.example.org` must be made by hand.

These cannot be combined: `role` of an ACME client with `names`, `can_revoke` or `managed_policy_arns`; `zone_id` with `dns_elsewhere`, `email` or `private_ca`; `exportable` and `private_ca`; `email_domain` without `email`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `domain_name` | Main name, at most 64 characters. **Needed without `acme`.** | `string` | `null` | No |
| `other_names` | More names. | `list(string)` | `[]` | No |
| `validation` | `dns`, `dns_elsewhere` or `email`. **AWS ends `email` during 2027, also for renewals.** | `string` | `"dns"` | No |
| `zone_id` | Zone for the validation records. **Needed with `dns`.** | `string` | `null` | No |
| `other_zone_ids` | Name to zone, for names in another zone. | `map(string)` | `{}` | No |
| `email_domain` | Domain that gets the mail. | `string` | `null` | No |
| `wait_minutes` | How long an apply waits. 0: not at all. | `number` | `75` | No |
| `key_algorithm` | `RSA_2048`, `EC_prime256v1` or `EC_secp384r1`. | `string` | `"RSA_2048"` | No |
| `exportable` | Allow the download with the private key. Free. | `bool` | `false` | No |
| `transparency_log` | Write it into the public list. | `bool` | `true` | No |
| `private_ca` | `{ arn, renew_days_before }` of your own authority. | `object({...})` | `null` | No |
| `acme` | `{ domains, clients = {}, key_algorithms = ["RSA_2048", "EC_secp384r1"], contact_required = false, certificate_tags = {} }`. Domain to `{ zone_id, exact = true, subdomains = false, wildcards = false }`, client to `{ names, can_revoke = false, expires_after_days = 7, credential_version = 1, role, managed_policy_arns = [] }`. See [ACME endpoints](#acme-endpoints). | `object({...})` | `null` | No |
| `permissions_boundary_arn` | Limits the roles of the ACME clients. | `string` | `null` | No |
| `alarms` | `{ create = false, sns_topic_arn, disabled = [], thresholds = {} }`. | `object({...})` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events = ["expiring", "expired", "action_required"], enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | The same as `arn`: ACM has no other ID. | No |
| `arn` | ARN, ready when the certificate is issued. For `certificate_arn` of other modules. | No |
| `validation_records` | Name to `{ name, type, ttl, values }`. For another DNS service. | No |
| `acme_endpoint_arn` | ARN of the ACME endpoint, or null. | No |
| `acme_directory_url` | Address for the ACME clients, or null. | No |
| `acme_client_arns` | Label of each ACME client to the ARN of its binding. Not the credentials. | No |
| `alarm_arns` | Alarm key to ARN. For a composite alarm. | No |
| `alert_rule_arns` | Label to the ARN of its rule. For the policy of the SNS topic. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| A name, `validation`, `key_algorithm`, `exportable`, `private_ca` | A new certificate. The old one goes after everything uses the new one |
| `transparency_log`, `renew_days_before` | In place |
| `acme.certificate_tags` | **A new endpoint with a new address, new domains and new clients.** Every program must register again |
| `acme.domains[*].zone_id`, or a domain | The proof is made again. Until AWS has seen the record, no certificate is issued for it |
| `credential_version`, `expires_after_days` or `role` of a client | New credentials. Programs that registered already keep working |
| Other fields of `acme`, `tags` | In place |
| Something of `acme` changed by hand | The plan does not show it. Cloud Control does not compare it with your code |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| The apply waits and then stops | The zone is not the one that the internet sees | Compare `name_servers` of the zone with your registrar |
| `CAA` error | A `CAA` record does not allow `amazon.com` | Add `0 issue "amazon.com"` |
| The certificate is not renewed | The record is gone, or nothing uses the certificate | See the alarm |
| An ACME client gets `unauthorized` | Its role does not allow the name, or a policy of the organization forbids it | Look at `names` |
| An ACME client gets `badCSR` | It asks for a key type that the endpoint does not take | Ask for `EC_secp384r1` or `RSA_2048` |
| The first apply of an ACME client says that the role cannot be used | IAM needs some seconds until a new role works everywhere | Apply again |
| After a change of `key_algorithms` the endpoint has the wrong ones | Cloud Control changes lists by position, and AWS may keep another order | Look at the endpoint in the console, and set it there |
| Another certificate cannot be renewed after a destroy | Two certificates for the same name share one record | Apply the other one again: it writes the record |

AWS starts with 10 names for each certificate, and 2,500 certificates. Both can be raised.

### Sandbox test

`tests/sandbox` asks for a real certificate in a zone of yours. Then it makes an ACME endpoint with a domain and a client, and changes it. It registers no ACME client and issues no certificate through it. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).
Pass `-var sandbox_domain=<domain>` and `-var sandbox_zone_id=<ID of its public zone>`. The names stay in the public list of certificates.

## AWS References

- ACME: <https://docs.aws.amazon.com/acm/latest/userguide/acm-acme.html>
- DNS validation: <https://docs.aws.amazon.com/acm/latest/userguide/dns-validation.html>
- Renewal: <https://docs.aws.amazon.com/acm/latest/userguide/managed-renewal.html>
- Export: <https://docs.aws.amazon.com/acm/latest/userguide/acm-exportable-certificates.html>
- Events: <https://docs.aws.amazon.com/acm/latest/userguide/supported-events.html>
