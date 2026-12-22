data "aws_region" "current" {}

# Read only when the module writes the validation records. The checks run before any record is
# written: ACM never sees a record in a private zone and times out after 72 hours.
data "aws_route53_zone" "this" {
  for_each = var.validation.create_dns_records ? { zone = var.validation.zone_id } : {}

  zone_id = each.value

  lifecycle {
    postcondition {
      condition     = self.private_zone != true
      error_message = "validation.zone_id ${self.zone_id} (${self.name}) is a private hosted zone. ACM validates through public DNS only. Allowed: a public hosted zone, or create_dns_records = false with the records created in public DNS."
    }

    postcondition {
      condition = alltrue([
        for domain in local.domains :
        trimprefix(domain, "*.") == trimsuffix(lower(self.name), ".") || endswith(trimprefix(domain, "*."), ".${trimsuffix(lower(self.name), ".")}")
      ])
      error_message = "Certificate names outside hosted zone ${trimsuffix(lower(self.name), ".")} (${self.zone_id}): ${jsonencode([
        for domain in local.domains : domain
        if !(trimprefix(domain, "*.") == trimsuffix(lower(self.name), ".") || endswith(trimprefix(domain, "*."), ".${trimsuffix(lower(self.name), ".")}"))
      ])}. Allowed: names equal to the zone name or ending in .<zone name>. Use one zone that holds every name, or create_dns_records = false and create the records yourself."
    }
  }
}
