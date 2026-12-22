# Composition test: dns-cert

A test root, not a module for callers. It wires `security/acm` twice, the way a stack that serves
the same names from a regional load balancer and from CloudFront does:

- `module.regional` uses the default provider (`eu-west-1`), requests the certificate and owns the
  DNS validation records in the stack's public zone (`aws_route53_zone.public`).
- `module.cloudfront` is a second instance with `providers = { aws = aws.us_east_1 }` and
  `require_us_east_1 = true`. It sets `validation.create_dns_records = false`: ACM gives the same
  validation CNAME for a name in every Region of an account, so the regional instance's records
  validate it too. Exactly one instance owns the records.

`tests/dns_cert.tftest.hcl` runs `plan` only, with two mock providers (default and `us_east_1`, no
AWS calls, account `111122223333`). It checks that:

- both instances plan while the zone ID is still unknown (record keys come from the input names);
- the regional instance writes one record per name and the us-east-1 instance writes none;
- both instances report the same `domain_validation_options`;
- each `arn` belongs to its own Region (`eu-west-1` and `us-east-1`).

Run it in a scratch copy that keeps the repository layout (the module sources are relative
paths), never in the working tree:

```bash
cd <scratch>/modules/aws/security/acm/tests/compositions/dns-cert
terraform init -backend=false -input=false
terraform test
```
