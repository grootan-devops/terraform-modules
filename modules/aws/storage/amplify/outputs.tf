output "id" {
  description = "ID of the Amplify app."
  value       = aws_amplify_app.this.id
}

output "arn" {
  description = "ARN of the Amplify app."
  value       = aws_amplify_app.this.arn
}

output "name" {
  description = "Rendered name of the Amplify app."
  value       = aws_amplify_app.this.name
}

output "default_domain" {
  description = "Default Amplify domain of the app (<branch>.<app-id>.amplifyapp.com form)."
  value       = aws_amplify_app.this.default_domain
}

output "branch_arns" {
  description = "Map of branch name to branch ARN."
  value       = { for k, b in aws_amplify_branch.this : k => b.arn }
}

output "domain_association_arns" {
  description = "Map of domain name to domain association ARN. Empty when no domains are associated."
  value       = { for k, d in aws_amplify_domain_association.this : k => d.arn }
}
