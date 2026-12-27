resource "terraform_data" "entity_list" {
  for_each = local.entity_lists

  input = merge(each.value, { detector_id = local.detector_id })
}

resource "aws_cloudcontrolapi_resource" "entity_list" {
  for_each = local.entity_lists

  type_name = "AWS::GuardDuty::${each.value.kind}EntitySet"

  desired_state = jsonencode(merge(
    {
      DetectorId = local.detector_id
      Name       = each.value.name
      Format     = each.value.format
      Location   = each.value.location
      Activate   = each.value.enabled
      Tags       = [for key, value in merge(local.tags, { Name = each.value.name }) : { Key = key, Value = value }]
    },
    { for owner in each.value.bucket_owner[*] : "ExpectedBucketOwner" => owner },
  ))

  lifecycle {
    replace_triggered_by = [terraform_data.entity_list[each.key]]
  }
}
