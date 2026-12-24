resource "aws_ecrpublic_repository" "this" {
  for_each = local.public_repositories

  region          = "us-east-1"
  repository_name = each.value.name
  force_destroy   = each.value.force_delete
  tags            = merge(each.value.tags, local.tags, { Name = each.value.name })

  catalog_data {
    description       = each.value.description
    about_text        = each.value.about
    usage_text        = each.value.usage
    architectures     = each.value.architectures
    operating_systems = each.value.operating_systems
    logo_image_blob   = each.value.logo_base64
  }
}

resource "aws_ecrpublic_repository_policy" "this" {
  for_each = { for key, repository in local.public_repositories : key => repository if length(repository.push_from) > 0 }

  region          = "us-east-1"
  repository_name = aws_ecrpublic_repository.this[each.key].repository_name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "Push"
      Effect    = "Allow"
      Principal = { AWS = [for principal in each.value.push_from : startswith(principal, "arn:") ? principal : "arn:${data.aws_partition.current.partition}:iam::${principal}:root"] }
      Action    = [for action in local.push_actions : replace(action, "ecr:", "ecr-public:")]
    }]
  })
}
