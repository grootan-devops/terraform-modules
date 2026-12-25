output "id" {
  description = "Name of the image."
  type        = string
  value       = aws_lambdamicrovms_image.this.name
}

output "arn" {
  description = "ARN of the image. For policies."
  type        = string
  value       = aws_lambdamicrovms_image.this.arn
}

output "image_version" {
  description = "Newest version of the image that works, for an app that pins the version."
  type        = string
  value       = aws_lambdamicrovms_image.this.latest_active_image_version
}

output "run_parameters" {
  description = "JSON with what your app passes to RunMicrovm: imageIdentifier, executionRoleArn, ingressNetworkConnectors, egressNetworkConnectors and logging. For an environment variable of compute/lambda or compute/ecs. The app adds the time limits and the payload."
  type        = string
  value       = jsonencode(local.run_parameters)
}

output "runner_policy_json" {
  description = "IAM policy that starts, stops and opens MicroVMs of this image only. For inline_policies of security/iam/role, for the role of your app."
  type        = string
  value       = local.runner_policy
}

output "execution_role_arn" {
  description = "ARN of the role of the MicroVMs. For policies of buckets, keys and other resources that they use."
  type        = string
  value       = local.execution_role_arn
}

output "connector_arn" {
  description = "ARN of the network connector. For network.connector of another call. Null without network."
  type        = string
  value       = local.connector_arn
}

output "log_group_name" {
  description = "Name of the log group of the builds and the MicroVMs, for subscriptions and metric filters. Null without logs."
  type        = string
  value       = var.logs.create ? local.log_group_name : null
}
