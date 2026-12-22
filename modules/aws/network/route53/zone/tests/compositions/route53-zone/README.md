# Composition test: route53-zone

A test root, not a module for callers. It wires the modules the way a stack does:

- `security/kms` creates two keys in us-east-1 (through the `aws.us_east_1` provider): a symmetric
  log key with statement K1 (the logs service principal, scoped by encryption context to
  `/aws/route53/example.com`) and an `ECC_NIST_P256` / `SIGN_VERIFY` signing key with statements
  D1 and D2 (`dnssec-route53.amazonaws.com`).
- `network/vpc` creates a VPC (DNS support and hostnames on by default) whose `id` goes into the
  private zone's `zone.vpc_ids`.
- `network/route53/zone` is called twice: a public zone with DNSSEC and query logging, and a
  private zone for the VPC. Both take the log key as `kms_key_arn`.
- `security/acm` requests a regional certificate for `example.com` and `*.example.com` with
  `validation.zone_id` set to the public zone's `id`, and writes its validation CNAME into that
  zone. The public zone's `name_servers` are exported as `delegation` for the parent zone or
  registrar, so the validation records resolve publicly.

`tests/route53_zone.tftest.hcl` runs `plan` only, with mock providers (no AWS calls, account
`111122223333`). It checks that:

- the signing key is a separate key from the log key;
- the log key's encryption context names the public zone's query log group;
- the public zone signs with one KSK and exposes its DS record; the private zone has no query log;
- the VPC ID from `network/vpc` is the one the private zone associates;
- the certificate's domain is the public zone's name, and `security/acm` writes one validation
  record into the zone (the wildcard shares the apex record);
- `delegation` carries the public zone's name servers.

The zones read the log key back (`kms_key_arn` output) in a data source that depends on the key
created in the same plan, so Terraform defers that read to apply; the module's unit tests cover the
read-back and every inline key check.

The CloudWatch Logs resource policy for `route53.amazonaws.com` is out of scope here (the caller's
account baseline owns it); the sandbox test covers query log delivery.

Run it in a scratch copy that keeps the repository layout (the module sources are relative
paths), never in the working tree:

```bash
cd <scratch>/modules/aws/network/route53/zone/tests/compositions/route53-zone
terraform init -backend=false -input=false
terraform test
```
