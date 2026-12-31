output "id" {
  description = "ID of the app. For deployments with aws amplify start-deployment."
  type        = string
  value       = aws_amplify_app.this.id
}

output "arn" {
  description = "ARN of the app, for association_arns of network/waf."
  type        = string
  value       = aws_amplify_app.this.arn
}

output "branch_urls" {
  description = "Branch to its address at Amplify."
  type        = map(string)
  value       = { for name, branch in aws_amplify_branch.this : name => "https://${branch.display_name}.${aws_amplify_app.this.default_domain}" }
}

output "dns_records" {
  description = "Domain to the DNS records that you must create when its zone is not in Route 53 of this account: certificate, and one for each prefix."
  type = map(object({
    certificate = string
    subdomains  = map(string)
  }))
  value = {
    for name, domain in aws_amplify_domain_association.this : name => {
      certificate = domain.certificate_verification_dns_record
      subdomains  = { for item in domain.sub_domain : item.prefix => trimspace(item.dns_record) }
    }
  }
}

output "deploy_statements" {
  description = "IAM statements for the role of your CI/CD: it may upload and start deployments of this app, and nothing else. Pass them to inline_policies of security/iam/role."
  type        = map(object({ actions = list(string), resources = list(string) }))
  value = {
    DeployWebsite = {
      actions   = ["amplify:CreateDeployment", "amplify:StartDeployment"]
      resources = ["${aws_amplify_app.this.arn}/branches/*"]
    }
    WatchDeployment = {
      actions   = ["amplify:GetJob", "amplify:StopJob"]
      resources = ["${aws_amplify_app.this.arn}/branches/*/jobs/*"]
    }
  }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN. Empty when alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
