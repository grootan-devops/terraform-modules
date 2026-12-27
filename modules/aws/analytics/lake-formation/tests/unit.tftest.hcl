variables {
  application = "shop"
  environment = "dev"
  name        = "lake"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_lakeformation_data_lake_settings" {
    defaults = { admins = ["arn:aws:iam::111122223333:role/terraform"], read_only_admins = ["arn:aws:iam::111122223333:role/auditor"], parameters = { CROSS_ACCOUNT_VERSION = "4" } }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = length(aws_lakeformation_resource.this) + length(aws_lakeformation_lf_tag.this) + length(aws_lakeformation_resource_lf_tags.this) + length(aws_lakeformation_opt_in.this) + length(aws_lakeformation_data_cells_filter.this) + length(aws_lakeformation_permissions.creators) + length(aws_lakeformation_permissions.database) + length(aws_lakeformation_permissions.tables) + length(aws_lakeformation_permissions.columns) + length(aws_lakeformation_permissions.rows) + length(aws_lakeformation_permissions.data_tags) + length(module.location_role) == 0 && length(output.location_arns) == 0 && output.location_role_arn == null
    error_message = "Nothing is guarded and nobody gets rights by default."
  }

  assert {
    condition     = jsondecode(output.user_policy_json).Statement[0].Action[0] == "lakeformation:GetDataAccess" && length(jsondecode(output.user_policy_json).Statement[0].Action) == 1
    error_message = "A role may only ask Lake Formation."
  }
}

run "locations" {
  command   = apply
  state_key = "all"

  variables {
    locations = {
      whole = { bucket_arn = "arn:aws:s3:::shop-files" }
      gold  = { bucket_arn = "arn:aws:s3:::shop-lake", prefix = "data/gold/", hybrid = false, write = false, kms_key_arns = ["arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"], creators = { etl = "arn:aws:iam::111122223333:role/etl", partner = "444455556666" } }
    }
    location_role = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }
  }

  assert {
    condition     = jsonencode({ for label, location in aws_lakeformation_resource.this : label => [location.arn, location.hybrid_access_enabled, location.role_arn] }) == jsonencode({ gold = ["arn:aws:s3:::shop-lake/data/gold", false, "arn:aws:iam::111122223333:role/mocked"], whole = ["arn:aws:s3:::shop-files", true, "arn:aws:iam::111122223333:role/mocked"] })
    error_message = "Hybrid is the default, and the folder has no / at the end."
  }

  assert {
    condition     = jsonencode({ for sid, statement in local.location_statements : sid => [statement.actions, statement.resources] }) == jsonencode({ FilesGold = [["s3:GetObject"], ["arn:aws:s3:::shop-lake/data/gold/*"]], FilesWhole = [["s3:GetObject", "s3:DeleteObject", "s3:PutObject"], ["arn:aws:s3:::shop-files/*"]], KeysGold = [["kms:Decrypt"], ["arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"]], ListGold = [["s3:ListBucket"], ["arn:aws:s3:::shop-lake"]], ListWhole = [["s3:ListBucket"], ["arn:aws:s3:::shop-files"]] }) && local.location_statements.KeysGold.conditions[0].values[0] == "s3.eu-west-1.amazonaws.com"
    error_message = "The role may use only these folders and keys."
  }

  assert {
    condition     = jsonencode({ for key, grant in aws_lakeformation_permissions.creators : key => [grant.principal, one(grant.permissions), grant.data_location[0].arn, grant.data_location[0].catalog_id] }) == jsonencode({ "gold/etl" = ["arn:aws:iam::111122223333:role/etl", "DATA_LOCATION_ACCESS", "arn:aws:s3:::shop-lake/data/gold", "111122223333"], "gold/partner" = ["444455556666", "DATA_LOCATION_ACCESS", "arn:aws:s3:::shop-lake/data/gold", "111122223333"] })
    error_message = "Only creators may make tables there."
  }

  assert {
    condition     = jsonencode(output.location_arns) == jsonencode({ gold = "arn:aws:s3:::shop-lake/data/gold", whole = "arn:aws:s3:::shop-files" }) && output.location_role_arn == "arn:aws:iam::111122223333:role/mocked" && length(module.location_role) == 1
    error_message = "The outputs must be there."
  }
}

run "own_role" {
  command   = apply
  state_key = "all"

  variables {
    locations     = { whole = { bucket_arn = "arn:aws:s3:::shop-files" } }
    location_role = { role = { arn = "arn:aws:iam::111122223333:role/own" } }
  }

  assert {
    condition     = aws_lakeformation_resource.this["whole"].role_arn == "arn:aws:iam::111122223333:role/own" && length(module.location_role) == 0 && output.location_role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "An own role must be used."
  }
}

run "back_to_nothing" {
  command   = apply
  state_key = "all"

  assert {
    condition     = length(aws_lakeformation_resource.this) + length(aws_lakeformation_lf_tag.this) + length(aws_lakeformation_resource_lf_tags.this) + length(aws_lakeformation_opt_in.this) + length(aws_lakeformation_data_cells_filter.this) + length(aws_lakeformation_permissions.creators) + length(aws_lakeformation_permissions.database) + length(aws_lakeformation_permissions.tables) + length(aws_lakeformation_permissions.columns) + length(aws_lakeformation_permissions.rows) + length(aws_lakeformation_permissions.data_tags) + length(module.location_role) == 0 && length(output.location_arns) == 0 && output.location_role_arn == null
    error_message = "Nothing is guarded and nobody gets rights by default."
  }
}

run "data_tags" {
  command   = apply
  state_key = "tags"

  variables {
    data_tags = { layer = ["bronze", "gold"], privacy = ["open", "personal"] }
    tagged = {
      database = { database = "gold", tags = { layer = "gold", privacy = "open" } }
      table    = { database = "gold", table = "customers", tags = { other = "x" } }
      columns  = { database = "gold", table = "customers", columns = ["email"], tags = { privacy = "personal" } }
      lake     = { database = "silver", table_bucket_arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake", tags = { layer = "bronze" } }
    }
  }

  assert {
    condition     = jsonencode({ for key, tag in aws_lakeformation_lf_tag.this : key => sort(tag.values) }) == jsonencode({ layer = ["bronze", "gold"], privacy = ["open", "personal"] })
    error_message = "Each tag has its values."
  }

  assert {
    condition     = aws_lakeformation_resource_lf_tags.this["database"].database[0].name == "gold" && aws_lakeformation_resource_lf_tags.this["database"].database[0].catalog_id == "111122223333" && jsonencode({ for tag in aws_lakeformation_resource_lf_tags.this["database"].lf_tag : tag.key => tag.value }) == jsonencode({ layer = "gold", privacy = "open" })
    error_message = "A database has its tags."
  }

  assert {
    condition     = aws_lakeformation_resource_lf_tags.this["table"].table[0].name == "customers" && aws_lakeformation_resource_lf_tags.this["columns"].table_with_columns[0].name == "customers" && jsonencode(aws_lakeformation_resource_lf_tags.this["columns"].table_with_columns[0].column_names) == jsonencode(["email"]) && length(aws_lakeformation_resource_lf_tags.this["columns"].table) == 0
    error_message = "Tables and columns have their own tags."
  }

  assert {
    condition     = aws_lakeformation_resource_lf_tags.this["lake"].database[0].catalog_id == "111122223333:s3tablescatalog/lake" && one(aws_lakeformation_resource_lf_tags.this["lake"].lf_tag).catalog_id == "111122223333"
    error_message = "S3 Tables have their own catalog, and the tag is of the account."
  }
}

run "grants_on_databases_and_tables" {
  command   = apply
  state_key = "grants"

  variables {
    grants = {
      look    = { to = { analysts = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", access = "see" }
      make    = { to = { etl = "arn:aws:iam::111122223333:role/etl" }, database = "bronze", access = "create_tables", can_grant = true, opt_in = true }
      own     = { to = { owner = "arn:aws:iam::111122223333:role/owner" }, database = "gold", access = "manage" }
      read    = { to = { analysts = "arn:aws:iam::111122223333:role/analysts", people = "arn:aws:identitystore:::group/abc" }, database = "gold", tables = ["orders", "items"] }
      write   = { to = { etl = "arn:aws:iam::111122223333:role/etl" }, database = "bronze", all_tables = true, access = "write", opt_in = true }
      drop    = { to = { owner = "arn:aws:iam::111122223333:role/owner" }, database = "gold", tables = ["orders"], access = "manage" }
      lake    = { to = { analysts = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["sales"], table_bucket_arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake", opt_in = true }
      shared  = { to = { analysts = "arn:aws:iam::111122223333:role/analysts" }, database = "finance", tables = ["budget"], account_id = "777788889999", access = "see" }
      partner = { to = { partner = "444455556666", all = "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5" }, database = "partner", all_tables = true, can_grant = true }
    }
  }

  assert {
    condition     = jsonencode({ for key, grant in aws_lakeformation_permissions.database : key => [grant.principal, sort(grant.permissions), sort(grant.permissions_with_grant_option), grant.database[0].catalog_id, grant.database[0].name] }) == jsonencode({ "look/analysts" = ["arn:aws:iam::111122223333:role/analysts", ["DESCRIBE"], [], "111122223333", "gold"], "make/etl" = ["arn:aws:iam::111122223333:role/etl", ["CREATE_TABLE", "DESCRIBE"], ["CREATE_TABLE", "DESCRIBE"], "111122223333", "bronze"], "own/owner" = ["arn:aws:iam::111122223333:role/owner", ["ALTER", "CREATE_TABLE", "DESCRIBE", "DROP"], [], "111122223333", "gold"] })
    error_message = "Rights on a database must be exact."
  }

  assert {
    condition     = jsonencode({ for key, grant in aws_lakeformation_permissions.tables : key => sort(grant.permissions) }) == jsonencode({ "drop/owner/orders" = ["ALTER", "DELETE", "DESCRIBE", "DROP", "INSERT", "SELECT"], "lake/analysts/sales" = ["DESCRIBE", "SELECT"], "partner/all" = ["DESCRIBE", "SELECT"], "partner/partner" = ["DESCRIBE", "SELECT"], "read/analysts/items" = ["DESCRIBE", "SELECT"], "read/analysts/orders" = ["DESCRIBE", "SELECT"], "read/people/items" = ["DESCRIBE", "SELECT"], "read/people/orders" = ["DESCRIBE", "SELECT"], "shared/analysts/budget" = ["DESCRIBE"], "write/etl" = ["ALTER", "DELETE", "DESCRIBE", "INSERT", "SELECT"] })
    error_message = "Rights on tables must be exact, and never ALL."
  }

  assert {
    condition     = aws_lakeformation_permissions.tables["write/etl"].table[0].wildcard && aws_lakeformation_permissions.tables["read/analysts/items"].table[0].name == "items" && !coalesce(aws_lakeformation_permissions.tables["read/analysts/items"].table[0].wildcard, false) && aws_lakeformation_permissions.tables["read/people/items"].principal == "arn:aws:identitystore:::group/abc"
    error_message = "All tables or one."
  }

  assert {
    condition     = aws_lakeformation_permissions.tables["lake/analysts/sales"].table[0].catalog_id == "111122223333:s3tablescatalog/lake" && aws_lakeformation_permissions.tables["shared/analysts/budget"].table[0].catalog_id == "777788889999" && jsonencode(sort(aws_lakeformation_permissions.tables["partner/partner"].permissions_with_grant_option)) == jsonencode(["DESCRIBE", "SELECT"]) && length(aws_lakeformation_permissions.tables["write/etl"].permissions_with_grant_option) == 0
    error_message = "S3 Tables, other owners and passing on."
  }

  assert {
    condition     = jsonencode({ for key, opt_in in aws_lakeformation_opt_in.this : key => [opt_in.principal[0].data_lake_principal_identifier, try(opt_in.resource_data[0].database[0].name, null), try(opt_in.resource_data[0].table[0].database_name, null), try(opt_in.resource_data[0].table[0].name, null), try(opt_in.resource_data[0].table[0].wildcard, null)] }) == jsonencode({ "lake/analysts/sales" = ["arn:aws:iam::111122223333:role/analysts", null, "gold", "sales", null], "make/etl" = ["arn:aws:iam::111122223333:role/etl", "bronze", null, null, null], "write/etl" = ["arn:aws:iam::111122223333:role/etl", null, "bronze", null, true] }) && aws_lakeformation_opt_in.this["make/etl"].resource_data[0].database[0].catalog_id == "111122223333" && aws_lakeformation_opt_in.this["lake/analysts/sales"].resource_data[0].table[0].catalog_id == "111122223333:s3tablescatalog/lake"
    error_message = "Only the asked roles are guarded in hybrid locations."
  }
}

run "grants_on_columns_and_rows" {
  command   = apply
  state_key = "grants"

  variables {
    grants = {
      some    = { to = { analysts = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["orders"], columns = ["id", "total"], can_grant = true }
      without = { to = { analysts = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["customers"], without_columns = ["email"], opt_in = true }
      rows    = { to = { analysts = "arn:aws:iam::111122223333:role/analysts", etl = "arn:aws:iam::111122223333:role/etl" }, database = "gold", tables = ["orders"], rows = "country = 'DE'" }
      cells   = { to = { analysts = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["orders"], rows = "country = 'FR'", columns = ["id"], opt_in = true }
      hidden  = { to = { analysts = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["orders"], rows = "total > 5", without_columns = ["email"], table_bucket_arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }
    }
  }

  assert {
    condition     = jsonencode(sort(aws_lakeformation_permissions.columns["some/analysts/orders"].table_with_columns[0].column_names)) == jsonencode(["id", "total"]) && jsonencode(aws_lakeformation_permissions.columns["some/analysts/orders"].permissions_with_grant_option) == jsonencode(["SELECT"]) && jsonencode(aws_lakeformation_permissions.columns["without/analysts/customers"].table_with_columns[0].excluded_column_names) == jsonencode(["email"]) && aws_lakeformation_permissions.columns["without/analysts/customers"].table_with_columns[0].wildcard && jsonencode(aws_lakeformation_permissions.columns["without/analysts/customers"].permissions) == jsonencode(["SELECT"])
    error_message = "Only reading, and only these columns."
  }

  assert {
    condition     = jsonencode(sort(keys(aws_lakeformation_data_cells_filter.this))) == jsonencode(["cells/orders", "hidden/orders", "rows/orders"]) && aws_lakeformation_data_cells_filter.this["rows/orders"].table_data[0].name == "shop-dev-lake-rows" && aws_lakeformation_data_cells_filter.this["rows/orders"].table_data[0].row_filter[0].filter_expression == "country = 'DE'" && length(aws_lakeformation_data_cells_filter.this["rows/orders"].table_data[0].column_wildcard) == 1
    error_message = "One filter serves all principals of a grant."
  }

  assert {
    condition     = jsonencode(aws_lakeformation_data_cells_filter.this["cells/orders"].table_data[0].column_names) == jsonencode(["id"]) && length(aws_lakeformation_data_cells_filter.this["cells/orders"].table_data[0].column_wildcard) == 0 && jsonencode(aws_lakeformation_data_cells_filter.this["hidden/orders"].table_data[0].column_wildcard[0].excluded_column_names) == jsonencode(["email"]) && aws_lakeformation_data_cells_filter.this["hidden/orders"].table_data[0].table_catalog_id == "111122223333:s3tablescatalog/lake"
    error_message = "Rows and columns together."
  }

  assert {
    condition     = jsonencode({ for key, grant in aws_lakeformation_permissions.rows : key => [grant.principal, grant.data_cells_filter[0].name, one(grant.permissions)] }) == jsonencode({ "cells/analysts/orders" = ["arn:aws:iam::111122223333:role/analysts", "shop-dev-lake-cells", "SELECT"], "hidden/analysts/orders" = ["arn:aws:iam::111122223333:role/analysts", "shop-dev-lake-hidden", "SELECT"], "rows/analysts/orders" = ["arn:aws:iam::111122223333:role/analysts", "shop-dev-lake-rows", "SELECT"], "rows/etl/orders" = ["arn:aws:iam::111122223333:role/etl", "shop-dev-lake-rows", "SELECT"] }) && length(aws_lakeformation_permissions.tables) == 0 && jsonencode(sort(keys(aws_lakeformation_opt_in.this))) == jsonencode(["cells/analysts/orders", "without/analysts/customers"])
    error_message = "The filter is the only way to the table."
  }
}

run "grants_by_data_tags" {
  command   = apply
  state_key = "grants"

  variables {
    data_tags = { layer = ["silver", "gold"] }
    grants = {
      read   = { to = { people = "arn:aws:identitystore:::group/abc" }, data_tags = { layer = ["gold"], other = ["x", "y"] } }
      make   = { to = { etl = "arn:aws:iam::111122223333:role/etl" }, data_tags = { layer = ["silver"] }, access = "create_tables" }
      manage = { to = { owner = "arn:aws:iam::111122223333:role/owner" }, data_tags = { layer = ["gold", "silver"] }, access = "manage", can_grant = true }
    }
  }

  assert {
    condition     = jsonencode({ for key, grant in aws_lakeformation_permissions.data_tags : key => [grant.lf_tag_policy[0].resource_type, sort(grant.permissions), length(grant.permissions_with_grant_option)] }) == jsonencode({ "make/etl/database" = ["DATABASE", ["CREATE_TABLE", "DESCRIBE"], 0], "manage/owner/database" = ["DATABASE", ["ALTER", "CREATE_TABLE", "DESCRIBE", "DROP"], 4], "manage/owner/table" = ["TABLE", ["ALTER", "DELETE", "DESCRIBE", "DROP", "INSERT", "SELECT"], 6], "read/people/database" = ["DATABASE", ["DESCRIBE"], 0], "read/people/table" = ["TABLE", ["DESCRIBE", "SELECT"], 0] })
    error_message = "A tag gives rights on databases and on tables."
  }

  assert {
    condition     = jsonencode({ for expression in aws_lakeformation_permissions.data_tags["read/people/table"].lf_tag_policy[0].expression : expression.key => sort(expression.values) }) == jsonencode({ layer = ["gold"], other = ["x", "y"] }) && aws_lakeformation_permissions.data_tags["read/people/table"].lf_tag_policy[0].catalog_id == "111122223333"
    error_message = "All tags of a grant must fit."
  }
}

run "grants_removed" {
  command   = apply
  state_key = "grants"

  assert {
    condition     = length(aws_lakeformation_opt_in.this) + length(aws_lakeformation_data_cells_filter.this) + length(aws_lakeformation_permissions.tables) + length(aws_lakeformation_permissions.data_tags) == 0
    error_message = "All rights must go."
  }
}

run "nulls_are_defaults" {
  command   = apply
  state_key = "nulls"

  variables {
    locations     = { a = { bucket_arn = "arn:aws:s3:::shop-files", prefix = null, hybrid = null, write = null, kms_key_arns = null, creators = null } }
    location_role = { role = null, managed_policy_arns = null, permissions_boundary_arn = null }
    tagged        = { a = { database = "gold", table = null, columns = null, table_bucket_arn = null, tags = { layer = "gold" } } }
    grants        = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["orders"], all_tables = null, data_tags = null, table_bucket_arn = null, account_id = null, access = null, columns = null, without_columns = null, rows = null, can_grant = null, opt_in = null } }
  }

  assert {
    condition     = aws_lakeformation_resource.this["a"].hybrid_access_enabled && jsonencode(sort(aws_lakeformation_permissions.tables["a/x/orders"].permissions)) == jsonencode(["DESCRIBE", "SELECT"]) && length(aws_lakeformation_opt_in.this) == 0
    error_message = "Null must be the same as not set."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  variables {
    locations     = { a = { bucket_arn = "arn:aws-cn:s3:::shop-files", kms_key_arns = ["arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"] } }
    location_role = { role = { arn = "arn:aws-cn:iam::111122223333:role/own" } }
  }

  assert {
    condition     = local.location_statements.KeysA.conditions[0].values[0] == "s3.cn-north-1.amazonaws.com.cn" && aws_lakeformation_resource.this["a"].arn == "arn:aws-cn:s3:::shop-files"
    error_message = "Names must fit the partition."
  }
}

run "other_region_fails" {
  command   = plan
  state_key = "all"

  override_data {
    target = data.aws_region.current
    values = { region = "eu-central-1" }
  }

  expect_failures = [terraform_data.location]
}

run "admin_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/terraform" }, database = "gold", tables = ["orders"] } }
  }

  expect_failures = [terraform_data.principals]
}

run "read_only_admin_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/auditor" }, database = "gold", tables = ["orders"] } }
  }

  expect_failures = [terraform_data.principals]
}

run "old_sharing_version_fails" {
  command = plan

  override_data {
    target = data.aws_lakeformation_data_lake_settings.this
    values = { admins = [], read_only_admins = [], parameters = { CROSS_ACCOUNT_VERSION = "1" } }
  }

  variables {
    grants = { a = { to = { x = "444455556666" }, database = "gold", tables = ["orders"] } }
  }

  expect_failures = [terraform_data.principals]
}

run "unknown_sharing_version_fails" {
  command = plan

  override_data {
    target = data.aws_lakeformation_data_lake_settings.this
    values = { admins = [], read_only_admins = [], parameters = { SET_CONTEXT = "TRUE" } }
  }

  variables {
    grants = { a = { to = { x = "arn:aws:iam::444455556666:role/x" }, database = "gold", tables = ["orders"] } }
  }

  expect_failures = [terraform_data.principals]
}

run "old_sharing_version_is_fine_inside" {
  command = plan

  override_data {
    target = data.aws_lakeformation_data_lake_settings.this
    values = { admins = [], read_only_admins = [], parameters = { SET_CONTEXT = "TRUE" } }
  }

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["orders"] } }
  }

  assert {
    condition     = length(aws_lakeformation_permissions.tables) == 1
    error_message = "Rights inside the account need no version."
  }
}

run "opt_in_from_outside_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::444455556666:role/x" }, database = "gold", tables = ["orders"], opt_in = true } }
  }

  expect_failures = [terraform_data.principals]
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(200) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "location_bucket_fails" {
  command = plan

  variables {
    locations = { a = { bucket_arn = "x" } }
  }

  expect_failures = [var.locations]
}

run "location_prefix_end_fails" {
  command = plan

  variables {
    locations = { a = { bucket_arn = "arn:aws:s3:::shop-files", prefix = "gold" } }
  }

  expect_failures = [var.locations]
}

run "location_prefix_star_fails" {
  command = plan

  variables {
    locations = { a = { bucket_arn = "arn:aws:s3:::shop-files", prefix = "gold*/" } }
  }

  expect_failures = [var.locations]
}

run "location_key_fails" {
  command = plan

  variables {
    locations = { a = { bucket_arn = "arn:aws:s3:::shop-files", kms_key_arns = ["alias/x"] } }
  }

  expect_failures = [var.locations]
}

run "location_creator_fails" {
  command = plan

  variables {
    locations = { a = { bucket_arn = "arn:aws:s3:::shop-files", creators = { x = "etl" } } }
  }

  expect_failures = [var.locations]
}

run "location_role_fails" {
  command = plan

  variables {
    location_role = { role = { arn = "x" } }
  }

  expect_failures = [var.location_role]
}

run "location_role_two_fails" {
  command = plan

  variables {
    location_role = { role = { arn = "arn:aws:iam::111122223333:role/analysts" }, permissions_boundary_arn = "arn:aws:iam::111122223333:policy/b" }
  }

  expect_failures = [var.location_role]
}

run "location_role_policy_fails" {
  command = plan

  variables {
    location_role = { managed_policy_arns = ["x"] }
  }

  expect_failures = [var.location_role]
}

run "data_tags_capital_fails" {
  command = plan

  variables {
    data_tags = { Layer = ["gold"] }
  }

  expect_failures = [var.data_tags]
}

run "data_tags_value_capital_fails" {
  command = plan

  variables {
    data_tags = { layer = ["Gold"] }
  }

  expect_failures = [var.data_tags]
}

run "data_tags_empty_fails" {
  command = plan

  variables {
    data_tags = { layer = [] }
  }

  expect_failures = [var.data_tags]
}

run "tagged_columns_fails" {
  command = plan

  variables {
    tagged = { a = { database = "gold", columns = ["x"], tags = { layer = "gold" } } }
  }

  expect_failures = [var.tagged]
}

run "tagged_nothing_fails" {
  command = plan

  variables {
    tagged = { a = { database = "gold", tags = {} } }
  }

  expect_failures = [var.tagged]
}

run "tagged_unknown_value_fails" {
  command = plan

  variables {
    data_tags = { layer = ["gold"] }
    tagged    = { a = { database = "gold", tags = { layer = "silver" } } }
  }

  expect_failures = [var.tagged]
}

run "tagged_capital_fails" {
  command = plan

  variables {
    tagged = { a = { database = "gold", tags = { layer = "Gold" } } }
  }

  expect_failures = [var.tagged]
}

run "tagged_bucket_fails" {
  command = plan

  variables {
    tagged = { a = { database = "gold", table_bucket_arn = "x", tags = { layer = "gold" } } }
  }

  expect_failures = [var.tagged]
}

run "tagged_twice_fails" {
  command = plan

  variables {
    tagged = { a = { database = "gold", tags = { layer = "gold" } }, b = { database = "gold", tags = { privacy = "open" } } }
  }

  expect_failures = [var.tagged]
}

run "grant_nobody_fails" {
  command = plan

  variables {
    grants = { a = { to = {}, database = "gold", access = "see" } }
  }

  expect_failures = [var.grants]
}

run "grant_label_fails" {
  command = plan

  variables {
    grants = { A = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", access = "see" } }
  }

  expect_failures = [var.grants]
}

run "grant_principal_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "analysts" }, database = "gold", access = "see" } }
  }

  expect_failures = [var.grants]
}

run "grant_single_person_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:identitystore:::user/abc" }, database = "gold", access = "see" } }
  }

  expect_failures = [var.grants]
}

run "grant_no_target_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, access = "see" } }
  }

  expect_failures = [var.grants]
}

run "grant_two_targets_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", data_tags = { layer = ["gold"] } } }
  }

  expect_failures = [var.grants]
}

run "grant_tables_and_all_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["a"], all_tables = true } }
  }

  expect_failures = [var.grants]
}

run "grant_two_catalogs_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", access = "see", account_id = "777788889999", table_bucket_arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" } }
  }

  expect_failures = [var.grants]
}

run "grant_read_database_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold" } }
  }

  expect_failures = [var.grants]
}

run "grant_create_on_table_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["a"], access = "create_tables" } }
  }

  expect_failures = [var.grants]
}

run "grant_unknown_access_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, data_tags = { layer = ["gold"] }, access = "all" } }
  }

  expect_failures = [var.grants]
}

run "grant_columns_write_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["a"], columns = ["x"], access = "write" } }
  }

  expect_failures = [var.grants]
}

run "grant_columns_all_tables_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", all_tables = true, columns = ["x"] } }
  }

  expect_failures = [var.grants]
}

run "grant_columns_both_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["a"], columns = ["x"], without_columns = ["y"] } }
  }

  expect_failures = [var.grants]
}

run "grant_rows_write_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["a"], rows = "x = 1", access = "write" } }
  }

  expect_failures = [var.grants]
}

run "grant_rows_empty_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["a"], rows = " " } }
  }

  expect_failures = [var.grants]
}

run "grant_pass_on_without_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["a"], without_columns = ["x"], can_grant = true } }
  }

  expect_failures = [var.grants]
}

run "grant_tag_unknown_fails" {
  command = plan

  variables {
    data_tags = { layer = ["gold"] }
    grants    = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, data_tags = { layer = ["silver"] } } }
  }

  expect_failures = [var.grants]
}

run "grant_tag_capital_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, data_tags = { layer = ["Gold"] } } }
  }

  expect_failures = [var.grants]
}

run "grant_tag_empty_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, data_tags = { layer = [] } } }
  }

  expect_failures = [var.grants]
}

run "grant_bucket_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["a"], table_bucket_arn = "x" } }
  }

  expect_failures = [var.grants]
}

run "grant_account_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["a"], account_id = "1" } }
  }

  expect_failures = [var.grants]
}

run "grant_manage_outside_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "444455556666" }, database = "gold", access = "manage" } }
  }

  expect_failures = [var.grants]
}

run "grant_opt_in_tags_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, data_tags = { layer = ["gold"] }, opt_in = true } }
  }

  expect_failures = [var.grants]
}

run "grant_opt_in_group_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:identitystore:::group/abc" }, database = "gold", tables = ["a"], opt_in = true } }
  }

  expect_failures = [var.grants]
}

run "grant_twice_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["a"] }, b = { to = { y = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["a"], access = "write" } }
  }

  expect_failures = [terraform_data.principals]
}

run "grant_twice_columns_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["a"] }, b = { to = { y = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["a"], columns = ["c"] } }
  }

  expect_failures = [terraform_data.principals]
}

run "grant_twice_opt_in_fails" {
  command = plan

  variables {
    grants = { a = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["a"], rows = "c = 1", opt_in = true }, b = { to = { x = "arn:aws:iam::111122223333:role/analysts" }, database = "gold", tables = ["a"], rows = "c = 2", opt_in = true } }
  }

  expect_failures = [terraform_data.principals]
}

run "database_creators" {
  command   = apply
  state_key = "database_creators"

  variables {
    database_creators = { etl = "arn:aws:iam::111122223333:role/etl", people = "arn:aws:identitystore:::group/a1b2c3d4-5678-90ab-cdef-1234567890ab" }
  }

  assert {
    condition     = jsonencode({ for label, grant in aws_lakeformation_permissions.database_creators : label => [grant.principal, one(grant.permissions), grant.catalog_resource] }) == jsonencode({ etl = ["arn:aws:iam::111122223333:role/etl", "CREATE_DATABASE", true], people = ["arn:aws:identitystore:::group/a1b2c3d4-5678-90ab-cdef-1234567890ab", "CREATE_DATABASE", true] })
    error_message = "They may make databases, and nothing else."
  }
}

run "database_creators_removed" {
  command   = apply
  state_key = "database_creators"

  assert {
    condition     = length(aws_lakeformation_permissions.database_creators) == 0
    error_message = "Without the input nobody gets the right."
  }
}

run "database_creators_of_another_account_fail" {
  command = plan

  variables {
    database_creators = { etl = "arn:aws:iam::444455556666:role/etl" }
  }

  expect_failures = [terraform_data.principals]
}

run "database_creators_admin_fails" {
  command = plan

  variables {
    database_creators = { etl = "arn:aws:iam::111122223333:role/terraform" }
  }

  expect_failures = [terraform_data.principals]
}

run "database_creators_account_fails" {
  command = plan

  variables {
    database_creators = { partner = "444455556666" }
  }

  expect_failures = [var.database_creators]
}

run "database_creators_twice_fails" {
  command = plan

  variables {
    database_creators = { a = "arn:aws:iam::111122223333:role/etl", b = "arn:aws:iam::111122223333:role/etl" }
  }

  expect_failures = [var.database_creators]
}
