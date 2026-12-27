resource "terraform_data" "descriptions" {
  count = length(local.descriptions) > 0 ? 1 : 0

  input = local.descriptions

  lifecycle {
    precondition {
      condition     = length(local.duplicate_records) == 0
      error_message = "records have the same name, type and set_identifier twice: ${join(", ", local.duplicate_records)}. Give records with the same name and type a routing."
    }

    precondition {
      condition     = length(local.mixed_routing) == 0
      error_message = "records with the same name and type must all use the same kind of routing: ${join(", ", local.mixed_routing)}."
    }

    precondition {
      condition     = length(local.mixed_protection) == 0
      error_message = "records with the same name and type must all have the same protected: ${join(", ", local.mixed_protection)}. AWS protects a name and type, and not one of its answers."
    }
  }
}

resource "aws_route53_record" "this" {
  for_each = local.records

  zone_id                          = local.zone_id
  name                             = each.value.fqdn
  type                             = each.value.type
  ttl                              = each.value.ttl
  records                          = each.value.alias == null ? each.value.values : null
  set_identifier                   = each.value.set_identifier
  health_check_id                  = each.value.health_check == null ? each.value.health_check_id : local.health_check_ids[each.value.health_check]
  allow_overwrite                  = each.value.allow_overwrite
  multivalue_answer_routing_policy = try(each.value.routing.multivalue, null) == true ? true : null

  dynamic "alias" {
    for_each = each.value.alias[*]

    content {
      name                   = alias.value.name
      zone_id                = coalesce(alias.value.zone_id, local.zone_id)
      evaluate_target_health = alias.value.evaluate_target_health
    }
  }

  dynamic "weighted_routing_policy" {
    for_each = try(each.value.routing.weight, null)[*]

    content {
      weight = weighted_routing_policy.value
    }
  }

  dynamic "latency_routing_policy" {
    for_each = try(each.value.routing.latency_region, null)[*]

    content {
      region = latency_routing_policy.value
    }
  }

  dynamic "failover_routing_policy" {
    for_each = try(each.value.routing.failover, null)[*]

    content {
      type = failover_routing_policy.value
    }
  }

  dynamic "geolocation_routing_policy" {
    for_each = try(each.value.routing.geolocation, null)[*]

    content {
      continent   = geolocation_routing_policy.value.continent
      country     = geolocation_routing_policy.value.country
      subdivision = geolocation_routing_policy.value.subdivision
    }
  }

  dynamic "geoproximity_routing_policy" {
    for_each = try(each.value.routing.geoproximity, null)[*]

    content {
      aws_region       = geoproximity_routing_policy.value.aws_region
      local_zone_group = geoproximity_routing_policy.value.local_zone_group
      bias             = geoproximity_routing_policy.value.bias

      dynamic "coordinates" {
        for_each = geoproximity_routing_policy.value.coordinates[*]

        content {
          latitude  = coordinates.value.latitude
          longitude = coordinates.value.longitude
        }
      }
    }
  }

  dynamic "cidr_routing_policy" {
    for_each = try(each.value.routing.ip_based, null)[*]

    content {
      collection_id = cidr_routing_policy.value.collection == null ? cidr_routing_policy.value.collection_id : aws_route53_cidr_collection.this[cidr_routing_policy.value.collection].id
      location_name = cidr_routing_policy.value.location
    }
  }

  depends_on = [aws_route53_cidr_location.this]
}

resource "aws_route53_records_exclusive" "this" {
  count = var.exclusive_records ? 1 : 0

  zone_id = local.zone_id

  dynamic "resource_record_set" {
    for_each = local.records

    content {
      name               = aws_route53_record.this[resource_record_set.key].name
      type               = resource_record_set.value.type
      ttl                = resource_record_set.value.ttl
      set_identifier     = resource_record_set.value.set_identifier
      health_check_id    = resource_record_set.value.health_check == null ? resource_record_set.value.health_check_id : local.health_check_ids[resource_record_set.value.health_check]
      failover           = try(resource_record_set.value.routing.failover, null)
      region             = try(resource_record_set.value.routing.latency_region, null)
      weight             = try(resource_record_set.value.routing.weight, null)
      multi_value_answer = try(resource_record_set.value.routing.multivalue, null) == true ? true : null

      dynamic "resource_records" {
        for_each = resource_record_set.value.alias == null ? resource_record_set.value.values : []

        content {
          value = resource_record_set.value.type == "TXT" ? "\"${replace(resource_records.value, "\"\"", "\" \"")}\"" : resource_records.value
        }
      }

      dynamic "alias_target" {
        for_each = resource_record_set.value.alias[*]

        content {
          dns_name               = alias_target.value.name
          hosted_zone_id         = coalesce(alias_target.value.zone_id, local.zone_id)
          evaluate_target_health = alias_target.value.evaluate_target_health
        }
      }

      dynamic "geolocation" {
        for_each = try(resource_record_set.value.routing.geolocation, null)[*]

        content {
          continent_code   = geolocation.value.continent
          country_code     = geolocation.value.country
          subdivision_code = geolocation.value.subdivision
        }
      }

      dynamic "geoproximity_location" {
        for_each = try(resource_record_set.value.routing.geoproximity, null)[*]

        content {
          aws_region       = geoproximity_location.value.aws_region
          local_zone_group = geoproximity_location.value.local_zone_group
          bias             = geoproximity_location.value.bias

          dynamic "coordinates" {
            for_each = geoproximity_location.value.coordinates[*]

            content {
              latitude  = coordinates.value.latitude
              longitude = coordinates.value.longitude
            }
          }
        }
      }

      dynamic "cidr_routing_config" {
        for_each = try(resource_record_set.value.routing.ip_based, null)[*]

        content {
          collection_id = cidr_routing_config.value.collection == null ? cidr_routing_config.value.collection_id : aws_route53_cidr_collection.this[cidr_routing_config.value.collection].id
          location_name = cidr_routing_config.value.location
        }
      }
    }
  }
}
