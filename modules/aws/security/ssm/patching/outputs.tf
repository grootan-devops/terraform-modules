output "association_ids" {
  description = "scan and install to the ID of the State Manager association. Empty without patching."
  type        = map(string)
  value       = { for operation, association in aws_ssm_association.this : operation => association.association_id }
}

output "patch_baseline_ids" {
  description = "Key of each patch baseline to its ID."
  type        = map(string)
  value       = { for key, baseline in aws_ssm_patch_baseline.this : key => baseline.id }
}

output "patch_baselines_json" {
  description = "All patch baselines of this module as one JSON list. Store it in S3 and name the file in patching.baseline_override, for nodes that need other rules than the default."
  type        = string
  value       = "[${join(",", [for baseline in values(aws_ssm_patch_baseline.this) : baseline.json])}]"
}

output "node_policy_json" {
  description = "What the role of the nodes needs for patching besides AmazonSSMManagedInstanceCore: the bucket of the output, the file with the rules, and the keys of these buckets. For inline_policies of security/iam/role. Null when nothing is needed."
  type        = string
  value       = local.output == null && local.override == null ? null : jsonencode({ Version = "2012-10-17", Statement = local.node_statements })
}
