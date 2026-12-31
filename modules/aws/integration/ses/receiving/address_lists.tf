resource "terraform_data" "address_list" {
  for_each = var.address_lists

  input = "${local.rendered_name}-${each.key}"

  lifecycle {
    ignore_changes = [input]
  }
}

resource "aws_cloudcontrolapi_resource" "address_list" {
  for_each = var.address_lists

  type_name = "AWS::SES::MailManagerAddressList"

  desired_state = jsonencode({
    AddressListName = "${local.rendered_name}-${each.key}"
    Tags            = [for key, value in merge(local.tags, { Name = "${local.rendered_name}-${each.key}" }) : { Key = key, Value = value }]
  })

  lifecycle {
    create_before_destroy = true

    precondition {
      condition     = terraform_data.address_list[each.key].output == "${local.rendered_name}-${each.key}"
      error_message = "address_lists[\"${each.key}\"] was made with another application, environment or name. AWS cannot rename a list, and a new one would be empty. Set the names back, or take the entry away and add it with a new label."
    }
  }
}
