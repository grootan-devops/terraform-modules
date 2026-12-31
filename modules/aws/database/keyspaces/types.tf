resource "aws_cloudcontrolapi_resource" "type" {
  for_each = { for name, fields in var.types : name => fields if !contains(local.outer_types, name) }

  type_name = "AWS::Cassandra::Type"

  desired_state = jsonencode({
    KeyspaceName = var.create_keyspace ? aws_keyspaces_keyspace.this[0].name : local.keyspace_name
    TypeName     = each.key
    Fields       = [for field, type in each.value : { FieldName = field, FieldType = replace(type, "/, */", ", ") }]
  })
}

resource "aws_cloudcontrolapi_resource" "outer_type" {
  for_each = { for name, fields in var.types : name => fields if contains(local.outer_types, name) }

  type_name = "AWS::Cassandra::Type"

  desired_state = jsonencode({
    KeyspaceName = var.create_keyspace ? aws_keyspaces_keyspace.this[0].name : local.keyspace_name
    TypeName     = each.key
    Fields       = [for field, type in each.value : { FieldName = field, FieldType = replace(type, "/, */", ", ") }]
  })

  depends_on = [aws_cloudcontrolapi_resource.type]
}
