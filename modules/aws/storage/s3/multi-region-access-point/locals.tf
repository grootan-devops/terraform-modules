locals {
  rendered_name = coalesce(var.access_point_name, "${var.application}-${var.environment}-${var.name}")

  partition  = data.aws_partition.current.partition
  account_id = data.aws_caller_identity.current.account_id
  arn        = aws_s3control_multi_region_access_point.this.arn

  access_actions = {
    read       = ["s3:GetObject", "s3:GetObjectVersion"]
    write      = ["s3:PutObject", "s3:DeleteObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"]
    read_write = ["s3:GetObject", "s3:GetObjectVersion", "s3:PutObject", "s3:DeleteObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"]
  }

  policy_statements = concat(
    [{
      Sid       = "HttpsOnly"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource  = [local.arn, "${local.arn}/object/*"]
      Condition = { Bool = { "aws:SecureTransport" = "false" } }
    }],
    [for restricted in [length(var.only_from_vpc_ids) > 0] : {
      Sid       = "OnlyFromVpcs"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource  = [local.arn, "${local.arn}/object/*"]
      Condition = { StringNotEquals = { "aws:SourceVpc" = var.only_from_vpc_ids } }
    } if restricted],
    [for label, allow in var.allow : {
      Sid       = "Files${replace(title(replace(label, "-", " ")), " ", "")}"
      Effect    = "Allow"
      Principal = { AWS = sort(allow.principal_arns) }
      Action    = local.access_actions[allow.access]
      Resource  = ["${local.arn}/object/${allow.prefix}*"]
    }],
    [for label, allow in var.allow : merge(
      {
        Sid       = "List${replace(title(replace(label, "-", " ")), " ", "")}"
        Effect    = "Allow"
        Principal = { AWS = sort(allow.principal_arns) }
        Action    = ["s3:ListBucket"]
        Resource  = [local.arn]
      },
      allow.prefix == "" ? {} : { Condition = { StringLike = { "s3:prefix" = "${allow.prefix}*" } } },
    ) if allow.access != "write"],
  )

  bucket_arns    = [for bucket in values(var.buckets) : "arn:${local.partition}:s3:::${bucket.name}"]
  keys_by_region = { for region, bucket in var.buckets : region => bucket.kms_key_arn if bucket.kms_key_arn != null }

  role_policy_json = {
    for level, setting in {
      reader = { access = "read", keys = ["kms:Decrypt"] }
      writer = { access = "read_write", keys = ["kms:Decrypt", "kms:GenerateDataKey"] }
      } : level => jsonencode({
        Version = "2012-10-17"
        Statement = concat(
          [
            { Sid = "Files", Effect = "Allow", Action = local.access_actions[setting.access], Resource = ["${local.arn}/object/*"] },
            { Sid = "List", Effect = "Allow", Action = ["s3:ListBucket"], Resource = [local.arn] },
            {
              Sid       = "FilesInBuckets"
              Effect    = "Allow"
              Action    = local.access_actions[setting.access]
              Resource  = [for arn in local.bucket_arns : "${arn}/*"]
              Condition = { StringEquals = { "s3:DataAccessPointArn" = local.arn } }
            },
            {
              Sid       = "ListBuckets"
              Effect    = "Allow"
              Action    = ["s3:ListBucket"]
              Resource  = local.bucket_arns
              Condition = { StringEquals = { "s3:DataAccessPointArn" = local.arn } }
            },
          ],
          [for used in [length(local.keys_by_region) > 0] : {
            Sid       = "Keys"
            Effect    = "Allow"
            Action    = setting.keys
            Resource  = values(local.keys_by_region)
            Condition = { StringEquals = { "kms:ViaService" = [for region in keys(local.keys_by_region) : "s3.${region}.amazonaws.com"] } }
          } if used],
        )
    })
  }
}
