# Credentials are read by Glue from the Secrets Manager secret named by SECRET_ID. No user name or
# password is written here, so no secret reaches state (standard 06).
resource "aws_glue_connection" "this" {
  for_each = var.connections

  name            = local.connection_names[each.key]
  description     = each.value.description
  connection_type = "JDBC"

  connection_properties = {
    JDBC_CONNECTION_URL = each.value.jdbc_url
    SECRET_ID           = each.value.secret_arn
    JDBC_ENFORCE_SSL    = tostring(each.value.enforce_ssl)
  }

  dynamic "physical_connection_requirements" {
    for_each = each.value.subnet_id == null ? [] : [each.value]

    content {
      subnet_id              = physical_connection_requirements.value.subnet_id
      security_group_id_list = physical_connection_requirements.value.security_group_ids
      availability_zone      = physical_connection_requirements.value.availability_zone
    }
  }

  tags = merge(local.tags, { Name = local.connection_names[each.key] })
}
