resource "terraform_data" "replace_connection" {
  for_each = var.connections

  input = {
    acceleration        = each.value.acceleration
    aws_cidr_block      = local.aws_cidr_blocks[each.key]
    cloud_wan           = var.target.type == "cloud_wan"
    direct_connect      = try(each.value.direct_connect.attachment_id, null)
    ip_version          = each.value.ip_version
    office_cidr_block   = local.office_cidr_blocks[each.key]
    preshared_key       = each.value.preshared_key_secret != null
    routing             = each.value.routing
    vpn_concentrator_id = one(aws_vpn_concentrator.this[*].vpn_concentrator_id)
  }
}

resource "aws_cloudformation_stack" "this" {
  for_each = var.connections

  name = local.stack_names[each.key]
  tags = local.connection_tags[each.key]

  template_body = jsonencode({
    AWSTemplateFormatVersion = "2010-09-09"
    Description              = "VPN connection ${local.connection_names[each.key]}. Terraform manages this stack."

    Resources = {
      Connection = {
        Type       = "AWS::EC2::VPNConnection"
        Properties = local.connection_properties[each.key]
      }
    }

    Outputs = {
      Id  = { Value = { Ref = "Connection" } }
      Arn = { Value = { "Fn::Sub" = "arn:$${AWS::Partition}:ec2:$${AWS::Region}:$${AWS::AccountId}:vpn-connection/$${Connection}" } }
    }
  })

  policy_body = jsonencode({
    Statement = [
      { Effect = "Allow", Principal = "*", Action = "Update:*", Resource = "*" },
      { Effect = "Deny", Principal = "*", Action = "Update:Replace", Resource = "*" },
    ]
  })

  timeouts {
    create = "60m"
    update = "60m"
    delete = "60m"
  }

  lifecycle {
    replace_triggered_by = [terraform_data.replace_connection[each.key]]
  }
}

resource "terraform_data" "connection" {
  for_each = var.connections

  input = aws_cloudformation_stack.this[each.key].outputs

  lifecycle {
    ignore_changes       = [input]
    replace_triggered_by = [aws_cloudformation_stack.this[each.key].id]
  }
}
