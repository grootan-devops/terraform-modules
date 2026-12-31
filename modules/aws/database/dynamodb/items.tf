locals {
  item_values = { for label, text in var.items : label => jsondecode(text) }

  item_leaves = { for label, item in local.item_values : label => {
    for text in distinct(flatten([for value in values(item) : try([for part in value : jsonencode(part)], [jsonencode(value)])])) : text => (
      startswith(text, "\"") ? "{\"S\":${text}}" :
      contains(["true", "false"], text) ? "{\"BOOL\":${text}}" :
      text == "null" ? "{\"NULL\":true}" : "{\"N\":\"${text}\"}"
    )
  } }

  item_json = { for label, item in local.item_values : label => "{${join(",", [
    for name, value in item : "${jsonencode(name)}:${
      startswith(jsonencode(value), "[") ? "{\"L\":[${join(",", try([for part in value : local.item_leaves[label][jsonencode(part)]], []))}]}" :
      startswith(jsonencode(value), "{") ? "{\"M\":{${join(",", try([for key, part in value : "${jsonencode(key)}:${local.item_leaves[label][jsonencode(part)]}"], []))}}}" :
      local.item_leaves[label][jsonencode(value)]
    }"
  ])}}" }
}

resource "aws_dynamodb_table_item" "this" {
  for_each = var.items

  table_name = aws_dynamodb_table.this.name
  hash_key   = var.partition_key.name
  range_key  = try(var.sort_key.name, null)
  item       = local.item_json[each.key]
}
