# Composition test: dns-hub

A test root, not a module for callers. It wires the modules the way a DNS hub stack does:

- `security/kms` creates the key with statement S1 (the logs service principal, scoped by the
  encryption context to the query log group `/aws/route53resolver/<rendered_name>/query-logs`)
  and a statement for CloudWatch alarms to publish to the encrypted topic.
- `network/vpc` creates a VPC with two private subnets in two AZs (no NAT, no flow logs).
- `integration/sns` creates the alarm topic.
- `network/route53/resolver` creates inbound and outbound endpoints in the private subnets, a
  FORWARD rule left unassociated (the hub shares it with spokes through `security/ram`), query
  logging and alarms.

`tests/dns_hub.tftest.hcl` runs `command = plan` with a mock provider only (no AWS calls, account
`111122223333`). It checks that:

- the log group ARN in the key policy's encryption context matches the group the resolver plans;
- `rule_arns` is a map keyed by rule key (the RAM wiring is checked on its shape only);
- both endpoints and their security groups are planned;
- the private subnets the endpoints use sit in two distinct AZs.

The alarms are wired to the topic but not asserted: their ARNs and the alarm map are unknown at
plan. The topic ARN is built from the SNS module's `name` output so the resolver's
`alarm_notifications` check can be evaluated in a plan-only run.

The key, the subnets and the topic are unknown at plan, so the resolver's key, subnet and AZ checks
are deferred to apply here; the module's unit test covers them with known values.

Run it in a scratch copy that keeps the repository layout (the module sources are relative
paths), never in the working tree:

```bash
cd <scratch>/modules/aws/network/route53/resolver/tests/compositions/dns-hub
terraform init -backend=false -input=false
terraform test
```
