resource "aws_iam_role" "capability" {
  for_each = local.capabilities

  name                 = "${local.short_name}-${each.key}-${substr(sha256(terraform_data.region.output), 0, 6)}"
  description          = "Capability ${each.key} of the cluster ${local.rendered_name}."
  permissions_boundary = var.permissions_boundary_arn
  tags                 = local.tags

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "capabilities.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })
}

resource "aws_iam_role_policy_attachment" "capability" {
  for_each = local.capability_managed

  role       = aws_iam_role.capability[each.value.key].name
  policy_arn = each.value.arn
}

resource "aws_iam_role_policy" "capability" {
  for_each = local.capability_inline

  name   = each.value.name
  role   = aws_iam_role.capability[each.value.key].name
  policy = each.value.json
}

resource "aws_eks_capability" "this" {
  for_each = local.capabilities

  cluster_name              = aws_eks_cluster.this.name
  capability_name           = each.key
  type                      = each.value.type
  role_arn                  = aws_iam_role.capability[each.key].arn
  delete_propagation_policy = "RETAIN"
  tags                      = local.tags

  dynamic "configuration" {
    for_each = each.key == "argocd" ? [var.capabilities.argocd] : []

    content {
      argo_cd {
        namespace = configuration.value.namespace

        aws_idc {
          idc_instance_arn = configuration.value.identity_center_arn
          idc_region       = configuration.value.identity_center_region
        }

        dynamic "network_access" {
          for_each = length(configuration.value.vpc_endpoint_ids) > 0 ? [configuration.value.vpc_endpoint_ids] : []

          content {
            vpce_ids = network_access.value
          }
        }

        dynamic "rbac_role_mapping" {
          for_each = local.argocd_people

          content {
            role = rbac_role_mapping.key

            dynamic "identity" {
              for_each = rbac_role_mapping.value

              content {
                id   = identity.value.id
                type = identity.value.type
              }
            }
          }
        }
      }
    }
  }

  depends_on = [aws_iam_role_policy_attachment.capability, aws_iam_role_policy.capability, aws_eks_node_group.this]
}
