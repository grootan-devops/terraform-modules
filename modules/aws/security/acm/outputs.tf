output "id" {
  description = "Certificate ARN, the same value as arn. ACM identifies a certificate by its ARN."
  value       = aws_acm_certificate_validation.this.certificate_arn
}

output "arn" {
  description = "ARN of the issued certificate. Read from the validation resource, so a consumer that uses it waits until the certificate is ISSUED. Never null."
  value       = aws_acm_certificate_validation.this.certificate_arn
}

output "name" {
  description = "Rendered name <application>-<environment>-<name> (the certificate's Name tag)."
  value       = local.rendered_name
}

output "domain_name" {
  description = "The certificate's domain name (common name), lowercased."
  value       = aws_acm_certificate.this.domain_name
}

output "subject_alternative_names" {
  description = "Names on the certificate as ACM returns them (DescribeCertificate SubjectAlternativeNames). ACM puts the common name in this list and provider 6.75.0 adds domain_name to the set at plan, so it holds domain_name as well as certificate.subject_alternative_names."
  value       = aws_acm_certificate.this.subject_alternative_names
}

output "domain_validation_options" {
  description = "Map of certificate name to its DNS validation record { name, type, value }. Use it to create the records in DNS when validation.create_dns_records = false."
  value = {
    for domain, option in local.domain_validation_options : domain => {
      name  = option.resource_record_name
      type  = option.resource_record_type
      value = option.resource_record_value
    }
  }
}

output "validation_record_fqdns" {
  description = "FQDNs of the validation records this module wrote. Empty when validation.create_dns_records = false."
  value       = [for record in aws_route53_record.validation : record.fqdn]
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms.create = false."
  value       = try(module.alarms["this"].alarm_arns, {})
}
