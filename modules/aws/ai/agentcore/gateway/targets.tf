resource "aws_bedrockagentcore_gateway_target" "this" {
  for_each = var.targets

  gateway_identifier = aws_bedrockagentcore_gateway.this.gateway_id
  name               = each.key
  description        = each.value.description

  dynamic "credential_provider_configuration" {
    for_each = each.value.login.type == "none" ? [] : [each.value.login]

    content {
      dynamic "gateway_iam_role" {
        for_each = credential_provider_configuration.value.type == "role" ? [true] : []

        content {
          service = credential_provider_configuration.value.service
          region  = credential_provider_configuration.value.region
        }
      }

      dynamic "caller_iam_credentials" {
        for_each = credential_provider_configuration.value.type == "caller" ? [true] : []

        content {
          service = "bedrock-agentcore"
        }
      }

      dynamic "jwt_passthrough" {
        for_each = credential_provider_configuration.value.type == "token" ? [true] : []

        content {}
      }

      dynamic "api_key" {
        for_each = credential_provider_configuration.value.type == "api_key" ? [aws_bedrockagentcore_api_key_credential_provider.this[credential_provider_configuration.value.label].credential_provider_arn] : []

        content {
          provider_arn              = api_key.value
          credential_location       = credential_provider_configuration.value.query == null ? "HEADER" : "QUERY_PARAMETER"
          credential_parameter_name = coalesce(credential_provider_configuration.value.query, credential_provider_configuration.value.header, "Authorization")
          credential_prefix         = local.key_prefixes[each.key]
        }
      }

      dynamic "oauth" {
        for_each = credential_provider_configuration.value.type == "oauth" ? [aws_bedrockagentcore_oauth2_credential_provider.this[credential_provider_configuration.value.label].credential_provider_arn] : []

        content {
          provider_arn       = oauth.value
          grant_type         = upper(credential_provider_configuration.value.grant)
          scopes             = credential_provider_configuration.value.scopes
          default_return_url = credential_provider_configuration.value.return_url
          custom_parameters  = length(credential_provider_configuration.value.parameters) > 0 ? credential_provider_configuration.value.parameters : null
        }
      }
    }
  }

  dynamic "metadata_configuration" {
    for_each = length(each.value.forward.request_headers) + length(each.value.forward.response_headers) + length(each.value.forward.query_parameters) > 0 ? [each.value.forward] : []

    content {
      allowed_request_headers  = length(metadata_configuration.value.request_headers) > 0 ? metadata_configuration.value.request_headers : null
      allowed_response_headers = length(metadata_configuration.value.response_headers) > 0 ? metadata_configuration.value.response_headers : null
      allowed_query_parameters = length(metadata_configuration.value.query_parameters) > 0 ? metadata_configuration.value.query_parameters : null
    }
  }

  dynamic "private_endpoint" {
    for_each = each.value.private_network == null ? [] : [each.value.private_network]

    content {
      dynamic "managed_vpc_resource" {
        for_each = private_endpoint.value.resource_configuration_arn == null ? [private_endpoint.value] : []

        content {
          vpc_identifier           = managed_vpc_resource.value.vpc_id
          subnet_ids               = managed_vpc_resource.value.subnet_ids
          security_group_ids       = managed_vpc_resource.value.security_group_ids
          endpoint_ip_address_type = managed_vpc_resource.value.ip_address_type
          routing_domain           = managed_vpc_resource.value.routing_domain
          tags                     = merge(local.tags, { Name = "${local.gateway_name}-${each.key}" })
        }
      }

      dynamic "self_managed_lattice_resource" {
        for_each = private_endpoint.value.resource_configuration_arn == null ? [] : [private_endpoint.value.resource_configuration_arn]

        content {
          resource_configuration_identifier = self_managed_lattice_resource.value
        }
      }
    }
  }

  target_configuration {
    dynamic "http" {
      for_each = each.value.runtime == null ? [] : [each.value.runtime]

      content {
        agentcore_runtime {
          arn       = http.value.arn
          qualifier = http.value.endpoint
        }
      }
    }

    dynamic "mcp" {
      for_each = each.value.runtime == null ? [each.value] : []

      content {
        dynamic "lambda" {
          for_each = mcp.value.lambda == null ? [] : [mcp.value.lambda]

          content {
            lambda_arn = lambda.value.arn

            tool_schema {
              dynamic "inline_payload" {
                for_each = local.tools[each.key]

                content {
                  name        = inline_payload.key
                  description = inline_payload.value.description

                  input_schema {
                    type        = "object"
                    description = try(inline_payload.value.input.description, null)

                    dynamic "property" {
                      for_each = try(inline_payload.value.input.properties, {})

                      content {
                        name        = property.key
                        type        = property.value.type
                        description = try(property.value.description, null)
                        required    = contains(try(inline_payload.value.input.required, []), property.key)

                        dynamic "property" {
                          for_each = try(property.value.properties, {})
                          iterator = child

                          content {
                            name            = child.key
                            type            = child.value.type
                            description     = try(child.value.description, null)
                            required        = contains(try(property.value.required, []), child.key)
                            items_json      = try(jsonencode(child.value.items), null)
                            properties_json = try(jsonencode(merge({ properties = child.value.properties }, try({ required = child.value.required }, {}))), null)
                          }
                        }

                        dynamic "items" {
                          for_each = try([property.value.items], [])

                          content {
                            type        = items.value.type
                            description = try(items.value.description, null)

                            dynamic "property" {
                              for_each = try(items.value.properties, {})
                              iterator = child

                              content {
                                name            = child.key
                                type            = child.value.type
                                description     = try(child.value.description, null)
                                required        = contains(try(items.value.required, []), child.key)
                                items_json      = try(jsonencode(child.value.items), null)
                                properties_json = try(jsonencode(merge({ properties = child.value.properties }, try({ required = child.value.required }, {}))), null)
                              }
                            }

                            dynamic "items" {
                              for_each = try([items.value.items], [])
                              iterator = child

                              content {
                                type            = child.value.type
                                description     = try(child.value.description, null)
                                items_json      = try(jsonencode(child.value.items), null)
                                properties_json = try(jsonencode(merge({ properties = child.value.properties }, try({ required = child.value.required }, {}))), null)
                              }
                            }
                          }
                        }
                      }
                    }
                  }

                  dynamic "output_schema" {
                    for_each = inline_payload.value.output

                    content {
                      type        = "object"
                      description = try(output_schema.value.description, null)

                      dynamic "property" {
                        for_each = try(output_schema.value.properties, {})

                        content {
                          name        = property.key
                          type        = property.value.type
                          description = try(property.value.description, null)
                          required    = contains(try(output_schema.value.required, []), property.key)

                          dynamic "property" {
                            for_each = try(property.value.properties, {})
                            iterator = child

                            content {
                              name            = child.key
                              type            = child.value.type
                              description     = try(child.value.description, null)
                              required        = contains(try(property.value.required, []), child.key)
                              items_json      = try(jsonencode(child.value.items), null)
                              properties_json = try(jsonencode(merge({ properties = child.value.properties }, try({ required = child.value.required }, {}))), null)
                            }
                          }

                          dynamic "items" {
                            for_each = try([property.value.items], [])

                            content {
                              type        = items.value.type
                              description = try(items.value.description, null)

                              dynamic "property" {
                                for_each = try(items.value.properties, {})
                                iterator = child

                                content {
                                  name            = child.key
                                  type            = child.value.type
                                  description     = try(child.value.description, null)
                                  required        = contains(try(items.value.required, []), child.key)
                                  items_json      = try(jsonencode(child.value.items), null)
                                  properties_json = try(jsonencode(merge({ properties = child.value.properties }, try({ required = child.value.required }, {}))), null)
                                }
                              }

                              dynamic "items" {
                                for_each = try([items.value.items], [])
                                iterator = child

                                content {
                                  type            = child.value.type
                                  description     = try(child.value.description, null)
                                  items_json      = try(jsonencode(child.value.items), null)
                                  properties_json = try(jsonencode(merge({ properties = child.value.properties }, try({ required = child.value.required }, {}))), null)
                                }
                              }
                            }
                          }
                        }
                      }
                    }
                  }
                }
              }

              dynamic "s3" {
                for_each = lambda.value.s3 == null ? [] : [lambda.value.s3]

                content {
                  uri                     = s3.value.uri
                  bucket_owner_account_id = s3.value.bucket_owner
                }
              }
            }
          }
        }

        dynamic "open_api_schema" {
          for_each = mcp.value.openapi == null ? [] : [mcp.value.openapi]

          content {
            dynamic "inline_payload" {
              for_each = open_api_schema.value.schema == null ? [] : [open_api_schema.value.schema]

              content {
                payload = inline_payload.value
              }
            }

            dynamic "s3" {
              for_each = open_api_schema.value.s3 == null ? [] : [open_api_schema.value.s3]

              content {
                uri                     = s3.value.uri
                bucket_owner_account_id = s3.value.bucket_owner
              }
            }
          }
        }

        dynamic "smithy_model" {
          for_each = mcp.value.smithy == null ? [] : [mcp.value.smithy]

          content {
            dynamic "inline_payload" {
              for_each = smithy_model.value.schema == null ? [] : [smithy_model.value.schema]

              content {
                payload = inline_payload.value
              }
            }

            dynamic "s3" {
              for_each = smithy_model.value.s3 == null ? [] : [smithy_model.value.s3]

              content {
                uri                     = s3.value.uri
                bucket_owner_account_id = s3.value.bucket_owner
              }
            }
          }
        }

        dynamic "api_gateway" {
          for_each = mcp.value.api_gateway == null ? [] : [mcp.value.api_gateway]

          content {
            rest_api_id = api_gateway.value.rest_api_id
            stage       = api_gateway.value.stage

            api_gateway_tool_configuration {
              dynamic "tool_filter" {
                for_each = api_gateway.value.methods

                content {
                  filter_path = tool_filter.key
                  methods     = tool_filter.value
                }
              }

              dynamic "tool_override" {
                for_each = api_gateway.value.tool_names

                content {
                  name        = tool_override.key
                  path        = tool_override.value.path
                  method      = tool_override.value.method
                  description = tool_override.value.description
                }
              }
            }
          }
        }

        dynamic "mcp_server" {
          for_each = mcp.value.mcp_server == null ? [] : [mcp.value.mcp_server]

          content {
            endpoint     = mcp_server.value.url
            listing_mode = mcp_server.value.live_list ? "DYNAMIC" : "DEFAULT"

            dynamic "mcp_tool_schema" {
              for_each = mcp_server.value.tool_schema == null && mcp_server.value.s3 == null ? [] : [true]

              content {
                dynamic "inline_payload" {
                  for_each = mcp_server.value.tool_schema == null ? [] : [mcp_server.value.tool_schema]

                  content {
                    payload = inline_payload.value
                  }
                }

                dynamic "s3" {
                  for_each = mcp_server.value.s3 == null ? [] : [mcp_server.value.s3]

                  content {
                    uri                     = s3.value.uri
                    bucket_owner_account_id = s3.value.bucket_owner
                  }
                }
              }
            }
          }
        }

        dynamic "connector" {
          for_each = contains(keys(local.connectors), each.key) ? [local.connectors[each.key]] : []

          content {
            enabled = connector.value.enabled

            source {
              connector_id = connector.value.id
            }

            dynamic "configuration" {
              for_each = connector.value.configurations

              content {
                name             = configuration.value.name
                description      = configuration.value.description
                parameter_values = configuration.value.values

                dynamic "parameter_override" {
                  for_each = configuration.value.visible

                  content {
                    path    = parameter_override.value
                    visible = true
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  depends_on = [time_sleep.role_rights]

  lifecycle {
    precondition {
      condition     = each.value.web_search == null || contains(local.web_search_regions, data.aws_region.current.region)
      error_message = "targets[\"${each.key}\"].web_search does not exist in ${data.aws_region.current.region}. AWS has it in ${join(", ", local.web_search_regions)}."
    }

    precondition {
      condition     = each.value.knowledge_base == null ? true : split(":", each.value.knowledge_base.arn)[3] == data.aws_region.current.region && split(":", each.value.knowledge_base.arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "targets[\"${each.key}\"].knowledge_base.arn must be a knowledge base in the account and Region of the gateway (${data.aws_caller_identity.current.account_id}, ${data.aws_region.current.region})."
    }
  }
}
