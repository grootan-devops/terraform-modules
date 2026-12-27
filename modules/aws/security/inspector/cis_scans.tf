resource "terraform_data" "cis_scan" {
  for_each = var.cis_scans

  input = {
    accounts      = each.value.accounts
    instance_tags = each.value.instance_tags
    on_weekdays   = each.value.on_weekdays
  }
}

resource "aws_cloudcontrolapi_resource" "cis_scan" {
  for_each = var.cis_scans

  type_name = "AWS::InspectorV2::CisScanConfiguration"

  desired_state = jsonencode(merge(
    {
      ScanName      = "${local.rendered_name}-${each.key}"
      SecurityLevel = "LEVEL_${each.value.level}"
      Schedule      = local.cis_schedules[each.key]
      Targets       = { AccountIds = sort(each.value.accounts), TargetResourceTags = { for key, values in each.value.instance_tags : key => sort(values) } }
    },
    { for tags in [merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })] : "Tags" => tags if contains(each.value.accounts, "SELF") },
  ))

  depends_on = [aws_inspector2_enabler.this, aws_inspector2_enabler.member]

  lifecycle {
    replace_triggered_by = [terraform_data.cis_scan[each.key]]
  }
}
