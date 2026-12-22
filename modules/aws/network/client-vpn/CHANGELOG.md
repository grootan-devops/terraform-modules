# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module `network/client-vpn` (plan row 6.17). Endpoint with ACM server certificate, federated (SAML) or mutual-certificate authentication (no unauthenticated mode), split tunnel on by default, keyed authorization rules and routes, and always-on connection logs to a log group encrypted with `kms_key_arn`.
- No self-service portal; no alarms in v1 (deferred).
