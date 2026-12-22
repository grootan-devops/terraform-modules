# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

New module `compute/eks/node_group`: one EKS managed node group with its own launch template and node
IAM role, CloudWatch alarms (off by default), and the AWS references in the README.

### Breaking changes

None (new module).

### Recreation notes

- Changing `name`, `cluster_name`, `network.subnet_ids`, `compute.ami_type`, `compute.capacity_type`,
  `compute.instance_types` replaces the node group (the provider forces replacement). Recreation drains
  the nodes. No `moved` blocks are provided (standard 05).
- Changing `kms_key_arn` replaces the launch template. The node group takes the new template version
  and rolls its nodes.
