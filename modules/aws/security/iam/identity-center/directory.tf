resource "aws_identitystore_group" "this" {
  for_each = var.groups

  identity_store_id = local.identity_store_id
  display_name      = each.key
  description       = each.value.description
}

resource "aws_identitystore_user" "this" {
  for_each = var.users

  identity_store_id  = local.identity_store_id
  user_name          = each.key
  display_name       = coalesce(each.value.display_name, "${each.value.given_name} ${each.value.family_name}")
  nickname           = each.value.nickname
  title              = each.value.title
  user_type          = each.value.user_type
  locale             = each.value.locale
  preferred_language = each.value.preferred_language
  timezone           = each.value.timezone
  profile_url        = each.value.profile_url

  name {
    given_name       = each.value.given_name
    middle_name      = each.value.middle_name
    family_name      = each.value.family_name
    honorific_prefix = each.value.honorific_prefix
    honorific_suffix = each.value.honorific_suffix
  }

  emails {
    value   = coalesce(each.value.email, each.key)
    primary = true
  }

  dynamic "phone_numbers" {
    for_each = each.value.phone_number != null ? [each.value.phone_number] : []

    content {
      value   = phone_numbers.value
      primary = true
    }
  }

  dynamic "addresses" {
    for_each = each.value.address != null ? [each.value.address] : []

    content {
      street_address = addresses.value.street_address
      locality       = addresses.value.locality
      region         = addresses.value.region
      postal_code    = addresses.value.postal_code
      country        = addresses.value.country
      primary        = true
    }
  }
}

resource "aws_identitystore_group_membership" "this" {
  for_each = local.memberships

  identity_store_id = local.identity_store_id
  group_id          = local.principal_ids.GROUP[each.value.group]
  member_id         = aws_identitystore_user.this[each.value.user].user_id
}
