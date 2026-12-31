resource "aws_cloudcontrolapi_resource" "protection" {
  for_each = local.protections

  type_name = "AWS::Route53::RecordSetProtection"

  desired_state = jsonencode({
    HostedZoneId = local.zone_id
    RecordName   = each.value.name
    RecordType   = each.value.type
    Comment      = each.value.comment
  })

  depends_on = [aws_route53_record.this, aws_route53_records_exclusive.this]
}
