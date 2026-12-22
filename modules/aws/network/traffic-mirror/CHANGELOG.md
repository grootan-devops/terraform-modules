# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module `network/traffic-mirror` (plan row 6.16). Keyed targets (NLB, ENI or GWLB endpoint), filters with keyed ingress and egress rules (reject by default, at least one rule per filter), and keyed sessions from source ENIs.
- No allow-all filter default. Mirrored traffic is VXLAN and is not encrypted by the module; the target design is stated in the README.
- No `kms_key_arn`: traffic mirroring has no encryption-at-rest key.
