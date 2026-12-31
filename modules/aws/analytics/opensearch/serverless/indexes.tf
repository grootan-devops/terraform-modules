resource "terraform_data" "index" {
  for_each = local.index_parts

  input = each.value

  lifecycle {
    ignore_changes = [input]

    postcondition {
      condition     = self.output == each.value
      error_message = "indexes: ${each.key} exists with ${self.output}, and the inputs now ask for ${each.value}. AWS cannot change a field, or an index with vectors. Take the old values back, or add an index with another name, fill it, and then remove this one."
    }
  }

  depends_on = [terraform_data.fixed]
}

resource "aws_opensearchserverless_access_policy" "indexes" {
  count = length(var.indexes) > 0 ? 1 : 0

  name        = local.index_policy_name
  type        = "data"
  description = "Lets Terraform manage the indexes of ${local.rendered_name}, without their documents."
  policy = jsonencode([{
    Description = "Make, change and delete indexes, without reading or writing documents"
    Rules = [
      { ResourceType = "collection", Resource = ["collection/${aws_opensearchserverless_collection.this.name}"], Permission = ["aoss:DescribeCollectionItems"] },
      { ResourceType = "index", Resource = [for name in keys(var.indexes) : "index/${aws_opensearchserverless_collection.this.name}/${name}"], Permission = ["aoss:CreateIndex", "aoss:DeleteIndex", "aoss:DescribeIndex", "aoss:UpdateIndex"] },
    ]
    Principal = sort(distinct(values(var.terraform_role_arns)))
  }])

  lifecycle {
    ignore_changes = [name]

    precondition {
      condition     = alltrue([for arn in values(var.terraform_role_arns) : split(":", arn)[4] == local.account_id])
      error_message = "terraform_role_arns must be roles of the account of the collection, ${local.account_id}. Wrong: ${join(", ", [for label, arn in var.terraform_role_arns : label if split(":", arn)[4] != local.account_id])}."
    }
  }
}

resource "aws_cloudcontrolapi_resource" "index" {
  for_each = var.indexes

  type_name = "AWS::OpenSearchServerless::CollectionIndex"

  desired_state = jsonencode({
    Id          = aws_opensearchserverless_collection.this.id
    IndexName   = each.key
    IndexSchema = local.index_schemas[each.key]
  })

  depends_on = [
    terraform_data.index,
    aws_opensearchserverless_access_policy.indexes,
    aws_opensearchserverless_security_policy.network,
  ]

  lifecycle {
    precondition {
      condition     = length(local.index_schemas[each.key]) <= 2480
      error_message = "indexes[\"${each.key}\"] has a description of ${length(local.index_schemas[each.key])} characters. AWS allows 2,480: take fewer fields. OpenSearch adds a field by itself when the first document has it."
    }
  }
}
