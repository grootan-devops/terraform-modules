module "access_grants_role" {
  source = "../../../security/iam/role"
  count  = var.access_grants != null && try(var.access_grants.role, null) == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-s3-access-grants-${terraform_data.region.output}"
  description              = "Lets S3 Access Grants give access to files of ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = [local.access_grants_service]
  trust_conditions         = { (local.access_grants_service) = { source_accounts = [local.account_id] } }
  managed_policy_arns      = var.access_grants.managed_policy_arns
  permissions_boundary_arn = var.access_grants.permissions_boundary_arn

  inline_policies = {
    use-files = { statements = local.access_grants_statements }
  }
}

resource "aws_s3control_access_grants_location" "this" {
  count = var.access_grants == null ? 0 : 1

  location_scope = "s3://${aws_s3_bucket.this.bucket}/"
  iam_role_arn   = var.access_grants.role == null ? module.access_grants_role[0].arn : var.access_grants.role.arn
  tags           = local.tags

  lifecycle {
    precondition {
      condition     = var.access_grants.instance_arn == "arn:${local.partition}:s3:${data.aws_region.current.region}:${local.account_id}:access-grants/default"
      error_message = "access_grants.instance_arn must be the instance of the account and Region of the bucket, ${local.account_id} and ${data.aws_region.current.region}. Got ${var.access_grants.instance_arn}."
    }
  }

  depends_on = [module.access_grants_role, aws_s3_bucket_policy.this]
}

resource "aws_s3control_access_grant" "this" {
  for_each = var.access_grants == null ? {} : var.access_grants.grants

  access_grants_location_id = aws_s3control_access_grants_location.this[0].access_grants_location_id
  permission                = { read = "READ", write = "WRITE", read_write = "READWRITE" }[each.value.access]
  s3_prefix_type            = each.value.one_file ? "Object" : null
  tags                      = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  access_grants_location_configuration {
    s3_sub_prefix = each.value.one_file ? each.value.path : "${each.value.path}*"
  }

  grantee {
    grantee_type       = each.value.principal_arn != null ? "IAM" : each.value.directory_user != null ? "DIRECTORY_USER" : "DIRECTORY_GROUP"
    grantee_identifier = try(coalesce(each.value.principal_arn, each.value.directory_user, each.value.directory_group), null)
  }
}
