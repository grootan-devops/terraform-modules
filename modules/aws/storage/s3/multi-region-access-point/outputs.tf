output "id" {
  description = "Account ID and name of the access point, with : between them."
  type        = string
  value       = aws_s3control_multi_region_access_point.this.id
}

output "arn" {
  description = "ARN of the access point. Apps use it in place of a bucket name, and policy_statements of storage/s3/standard name it as s3:DataAccessPointArn. It is ready before the policy and the routes."
  type        = string
  value       = aws_s3control_multi_region_access_point.this.arn
}

output "alias" {
  description = "Name that AWS picked, <letters>.mrap. It never comes back after the access point is deleted."
  type        = string
  value       = aws_s3control_multi_region_access_point.this.alias
}

output "domain_name" {
  description = "Address <alias>.accesspoint.s3-global.amazonaws.com, for a custom origin of network/cloudfront and for requests without an SDK. Requests need SigV4A."
  type        = string
  value       = aws_s3control_multi_region_access_point.this.domain_name
  depends_on  = [aws_s3control_multi_region_access_point_policy.this, aws_s3control_multi_region_access_point_routes.this]
}

output "reader_policy_json" {
  description = "IAM policy for a role that lists and reads files through the access point, with the keys of buckets. Attach it with inline_policies of security/iam/role."
  type        = string
  value       = local.role_policy_json.reader
}

output "writer_policy_json" {
  description = "IAM policy for a role that lists, reads, writes and deletes files through the access point, with the keys of buckets. It includes what reader_policy_json allows."
  type        = string
  value       = local.role_policy_json.writer
}
