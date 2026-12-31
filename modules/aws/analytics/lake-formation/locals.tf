locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  account_id    = terraform_data.location.output.account_id
  region        = terraform_data.location.output.region

  location_statements = merge(
    { for label, location in var.locations : "Files${replace(title(replace(label, "-", " ")), " ", "")}" => {
      actions    = concat(["s3:GetObject"], location.write ? ["s3:DeleteObject", "s3:PutObject"] : [])
      resources  = ["${location.bucket_arn}/${location.prefix}*"]
      conditions = []
    } },
    { for label, location in var.locations : "List${replace(title(replace(label, "-", " ")), " ", "")}" => {
      actions    = ["s3:ListBucket"]
      resources  = [location.bucket_arn]
      conditions = []
    } },
    { for label, location in var.locations : "Keys${replace(title(replace(label, "-", " ")), " ", "")}" => {
      actions    = concat(["kms:Decrypt"], location.write ? ["kms:GenerateDataKey"] : [])
      resources  = location.kms_key_arns
      conditions = [{ test = "StringEquals", variable = "kms:ViaService", values = ["s3.${local.region}.${data.aws_partition.current.dns_suffix}"] }]
    } if length(location.kms_key_arns) > 0 },
  )

  location_role_arn = var.location_role.role == null ? one(module.location_role[*].arn) : var.location_role.role.arn

  creators = merge([for label, location in var.locations : {
    for who, principal in location.creators : "${label}/${who}" => { location = label, principal = principal }
  }]...)

  database_permissions = {
    see           = ["DESCRIBE"]
    create_tables = ["CREATE_TABLE", "DESCRIBE"]
    manage        = ["ALTER", "CREATE_TABLE", "DESCRIBE", "DROP"]
  }

  table_permissions = {
    see    = ["DESCRIBE"]
    read   = ["DESCRIBE", "SELECT"]
    write  = ["ALTER", "DELETE", "DESCRIBE", "INSERT", "SELECT"]
    manage = ["ALTER", "DELETE", "DESCRIBE", "DROP", "INSERT", "SELECT"]
  }

  tag_permissions = {
    see           = { DATABASE = ["DESCRIBE"], TABLE = ["DESCRIBE"] }
    read          = { DATABASE = ["DESCRIBE"], TABLE = local.table_permissions.read }
    write         = { DATABASE = ["DESCRIBE"], TABLE = local.table_permissions.write }
    create_tables = { DATABASE = local.database_permissions.create_tables }
    manage        = { DATABASE = local.database_permissions.manage, TABLE = local.table_permissions.manage }
  }

  catalog_ids = {
    for label, entry in merge({ for label, grant in var.grants : "grants/${label}" => grant.table_bucket_arn }, { for label, entry in var.tagged : "tagged/${label}" => entry.table_bucket_arn }) :
    label => entry == null ? local.account_id : "${split(":", entry)[4]}:s3tablescatalog/${split("/", entry)[1]}"
  }

  grant_catalog_ids = { for label, grant in var.grants : label => grant.account_id == null ? local.catalog_ids["grants/${label}"] : grant.account_id }

  grant_kinds = {
    for label, grant in var.grants : label =>
    length(grant.data_tags) > 0 ? "tags" :
    grant.all_tables ? "all_tables" :
    length(grant.tables) == 0 ? "database" :
    grant.rows != null ? "rows" :
    length(grant.columns) + length(grant.without_columns) > 0 ? "columns" : "tables"
  }

  database_grants = merge([for label, grant in var.grants : {
    for who, principal in grant.to : "${label}/${who}" => { label = label, principal = principal, permissions = local.database_permissions[grant.access] }
  } if local.grant_kinds[label] == "database"]...)

  table_grants = merge(
    merge([for label, grant in var.grants : {
      for pair in setproduct(keys(grant.to), grant.tables) : "${label}/${pair[0]}/${pair[1]}" => { label = label, principal = grant.to[pair[0]], table = pair[1] }
    } if local.grant_kinds[label] == "tables"]...),
    merge([for label, grant in var.grants : {
      for who, principal in grant.to : "${label}/${who}" => { label = label, principal = principal, table = null }
    } if local.grant_kinds[label] == "all_tables"]...),
  )

  column_grants = merge([for label, grant in var.grants : {
    for pair in setproduct(keys(grant.to), grant.tables) : "${label}/${pair[0]}/${pair[1]}" => { label = label, principal = grant.to[pair[0]], table = pair[1] }
  } if local.grant_kinds[label] == "columns"]...)

  row_filters = merge([for label, grant in var.grants : {
    for table in grant.tables : "${label}/${table}" => { label = label, table = table }
  } if local.grant_kinds[label] == "rows"]...)

  row_grants = merge([for label, grant in var.grants : {
    for pair in setproduct(keys(grant.to), grant.tables) : "${label}/${pair[0]}/${pair[1]}" => { label = label, principal = grant.to[pair[0]], filter = "${label}/${pair[1]}" }
  } if local.grant_kinds[label] == "rows"]...)

  tag_grants = merge(flatten([for label, grant in var.grants : [
    for type, permissions in local.tag_permissions[grant.access] : {
      for who, principal in grant.to : "${label}/${who}/${lower(type)}" => { label = label, principal = principal, type = type, permissions = permissions }
    }
  ] if local.grant_kinds[label] == "tags"])...)

  opt_ins = merge([for label, grant in var.grants : merge(
    { for who, principal in grant.to : "${label}/${who}" => { label = label, principal = principal, table = null } if length(grant.tables) == 0 },
    { for pair in setproduct(keys(grant.to), grant.tables) : "${label}/${pair[0]}/${pair[1]}" => { label = label, principal = grant.to[pair[0]], table = pair[1] } },
  ) if grant.opt_in]...)

  grant_targets = flatten([for label, grant in var.grants : [
    for who, principal in grant.to : [
      for target in concat(
        length(grant.data_tags) > 0 ? [jsonencode({ for key, values in grant.data_tags : key => sort(values) })] : [],
        length(grant.data_tags) == 0 && length(grant.tables) == 0 ? [grant.all_tables ? "all" : "database"] : [],
        [for table in grant.tables : grant.rows == null ? "table/${table}" : "rows/${label}/${table}"],
        [for table in grant.tables : "opt-in/${table}" if grant.opt_in && grant.rows != null],
      ) : jsonencode([principal, grant.table_bucket_arn, grant.account_id, grant.database, target])
    ]
  ]])

  principals          = distinct(concat(flatten([for grant in values(var.grants) : values(grant.to)]), [for creator in values(local.creators) : creator.principal], values(var.database_creators)))
  admins              = setunion(data.aws_lakeformation_data_lake_settings.this.admins, data.aws_lakeformation_data_lake_settings.this.read_only_admins)
  named_admins        = [for principal in local.principals : principal if contains(local.admins, principal)]
  other_accounts      = [for principal in local.principals : principal if can(regex("^([0-9]{12}$|arn:aws[a-z-]*:organizations::)", principal)) || (can(regex("^arn:aws[a-z-]*:iam::", principal)) && try(split(":", principal)[4], "") != data.aws_caller_identity.current.account_id)]
  sharing_version     = try(tonumber(data.aws_lakeformation_data_lake_settings.this.parameters["CROSS_ACCOUNT_VERSION"]), 1)
  creators_outside    = [for principal in values(var.database_creators) : principal if contains(local.other_accounts, principal)]
  opt_in_from_outside = [for opt_in in values(local.opt_ins) : opt_in.principal if try(split(":", opt_in.principal)[4], "") != data.aws_caller_identity.current.account_id]
}
