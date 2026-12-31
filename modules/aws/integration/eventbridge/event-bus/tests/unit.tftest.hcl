variables {
  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}

mock_provider "aws" {
  mock_resource "aws_cloudwatch_log_delivery_source" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:delivery-source:mocked" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }

  mock_resource "aws_eventbridgev2_event_bus" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy" }
  }

  mock_resource "aws_cloudcontrolapi_resource" {
    defaults = { id = "arn:aws:events:us-east-1:111122223333:subscriber/shop-dev-orders-billing/subscriberid1234567890123" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:delivery-destination:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_eventbridgev2_event_bus.this[0].name == "shop-dev-orders" && aws_eventbridgev2_event_bus.this[0].encryption_configuration.kms_key_identifier == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_eventbridgev2_event_bus.this[0].storage_configuration.retention_period_in_days == 1 && aws_eventbridgev2_event_bus.this[0].description == null
    error_message = "The bus must have the name, your key and one day of events."
  }

  assert {
    condition     = aws_eventbridgev2_event_bus.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-orders", ManagedBy = "Terraform" })
    error_message = "The bus must have the governance tags."
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.subscriber) + length(aws_cloudcontrolapi_resource.event_source) + length(aws_cloudcontrolapi_resource.resource_policy) + length(module.delivery_role) + length(module.log_group) + length(module.log_export) + length(output.alarm_arns) == 0
    error_message = "Nothing else may exist, so no other account has access."
  }

  assert {
    condition     = output.id == "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy" && output.arn == "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy" && output.role_arn == null
    error_message = "The outputs must name the bus."
  }

  assert {
    condition     = jsondecode(output.publisher_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "Publish", Effect = "Allow", Action = ["events:DescribeEventBus", "events:PutEvents", "events:PutRawEvents"], Resource = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy" }, { Sid = "UseKey", Effect = "Allow", Action = "kms:Decrypt", Resource = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", Condition = { StringEquals = { "kms:ViaService" = "events.us-east-1.amazonaws.com", "kms:EncryptionContext:aws:events:event-busv2:arn" = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy" } } }] }
    error_message = "The publisher policy must name only this bus and its key."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                     = null
    description              = null
    existing_bus             = null
    retention_in_days        = null
    encryption               = null
    shared_with              = null
    policy_statements        = null
    event_sources            = null
    subscribers              = null
    target_kms_key_arns      = null
    role                     = null
    managed_policy_arns      = null
    permissions_boundary_arn = null
    subscriber_logs          = null
    alarms                   = null
  }

  assert {
    condition     = aws_eventbridgev2_event_bus.this[0].name == "shop-dev-orders" && aws_eventbridgev2_event_bus.this[0].storage_configuration.retention_period_in_days == 1
    error_message = "null must be the same as not set."
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.subscriber) + length(aws_cloudcontrolapi_resource.event_source) + length(aws_cloudcontrolapi_resource.resource_policy) + length(module.delivery_role) + length(module.log_group) + length(module.log_export) + length(output.alarm_arns) == 0
    error_message = "null must create nothing more."
  }
}

run "environment_staging" {
  command = plan

  variables {
    environment = "staging"
  }

  assert {
    condition     = aws_eventbridgev2_event_bus.this[0].name == "shop-staging-orders" && aws_eventbridgev2_event_bus.this[0].storage_configuration.retention_period_in_days == 1
    error_message = "The environment must only change the name."
  }
}

run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_eventbridgev2_event_bus.this[0].name == "shop-prod-orders" && aws_eventbridgev2_event_bus.this[0].storage_configuration.retention_period_in_days == 1
    error_message = "The environment must only change the name."
  }
}

run "settings" {
  command = apply

  variables {
    description       = "Events of orders."
    retention_in_days = 365
    tags              = { Team = "orders", Environment = "wrong" }
  }

  assert {
    condition     = aws_eventbridgev2_event_bus.this[0].description == "Events of orders." && aws_eventbridgev2_event_bus.this[0].storage_configuration.retention_period_in_days == 365 && aws_eventbridgev2_event_bus.this[0].tags["Team"] == "orders" && aws_eventbridgev2_event_bus.this[0].tags["Environment"] == "dev"
    error_message = "Description, retention and tags must reach the bus, and the governance tags must win."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = aws_eventbridgev2_event_bus.this[0].encryption_configuration == null && length(data.aws_kms_key.this) == 0
    error_message = "aws_key uses the key of AWS."
  }

  assert {
    condition     = jsondecode(output.publisher_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "Publish", Effect = "Allow", Action = ["events:DescribeEventBus", "events:PutEvents", "events:PutRawEvents"], Resource = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy" }] }
    error_message = "Without a key of yours there is no key statement."
  }
}

run "sharing" {
  command   = apply
  state_key = "sharing"

  variables {
    shared_with = {
      partner      = { principal = "444455556666", access = ["subscribe"] }
      organization = { principal = "o-a1b2c3d4e5", access = ["publish", "event_sources"] }
    }
    policy_statements = {
      OnlyOwnTenant = {
        effect     = "Deny"
        actions    = ["events:CreateSubscriber", "events:UpdateSubscriber"]
        principals = ["arn:aws:iam::444455556666:root"]
        conditions = [
          { test = "ForAnyValue:StringNotEquals", variable = "events:Metadata/tenant", values = ["acme"] },
          { test = "Null", variable = "events:Metadata/region", values = ["false"] },
          { test = "Null", variable = "events:Metadata/tenant", values = ["false"] },
        ]
      }
      Role = {
        actions    = ["events:PutEvents"]
        principals = ["arn:aws:iam::444455556666:role/app"]
      }
      Accounts = {
        actions    = ["events:PutEvents"]
        principals = ["*"]
        conditions = [{ test = "StringEquals", variable = "aws:PrincipalAccount", values = ["777788889999"] }]
      }
    }
  }

  assert {
    condition     = aws_cloudcontrolapi_resource.resource_policy[0].type_name == "AWS::EventsV2::ResourcePolicy" && jsondecode(aws_cloudcontrolapi_resource.resource_policy[0].desired_state).EventBusArn == "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy" && jsondecode(aws_cloudcontrolapi_resource.resource_policy[0].desired_state).PolicyDocument.Version == "2012-10-17" && length(jsondecode(aws_cloudcontrolapi_resource.resource_policy[0].desired_state).PolicyDocument.Statement) == 5
    error_message = "The policy must be for this bus."
  }

  assert {
    condition = { for statement in jsondecode(aws_cloudcontrolapi_resource.resource_policy[0].desired_state).PolicyDocument.Statement : statement.Sid => jsonencode(statement) } == {
      Sharepartner      = jsonencode({ Sid = "Sharepartner", Effect = "Allow", Principal = { AWS = "arn:aws:iam::444455556666:root" }, Action = ["events:DescribeEventBus", "events:CreateSubscriber", "events:UpdateSubscriber"], Resource = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy" })
      Shareorganization = jsonencode({ Sid = "Shareorganization", Effect = "Allow", Principal = { AWS = "*" }, Action = ["events:DescribeEventBus", "events:CreateEventSource", "events:UpdateEventSource", "events:PutEvents", "events:PutRawEvents"], Resource = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Condition = { StringEquals = { "aws:PrincipalOrgID" = "o-a1b2c3d4e5" } } })
      OnlyOwnTenant     = jsonencode({ Sid = "OnlyOwnTenant", Effect = "Deny", Principal = { AWS = ["arn:aws:iam::444455556666:root"] }, Action = ["events:CreateSubscriber", "events:UpdateSubscriber"], Resource = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Condition = { "ForAnyValue:StringNotEquals" = { "events:Metadata/tenant" = ["acme"] }, Null = { "events:Metadata/region" = ["false"], "events:Metadata/tenant" = ["false"] } } })
      Role              = jsonencode({ Sid = "Role", Effect = "Allow", Principal = { AWS = ["arn:aws:iam::444455556666:role/app"] }, Action = ["events:PutEvents"], Resource = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy" })
      Accounts          = jsonencode({ Sid = "Accounts", Effect = "Allow", Principal = { AWS = ["*"] }, Action = ["events:PutEvents"], Resource = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Condition = { StringEquals = { "aws:PrincipalAccount" = ["777788889999"] } } })
    }
    error_message = "The policy must name exactly the given accounts, rights and conditions."
  }
}

run "sharing_off" {
  command   = apply
  state_key = "sharing"

  assert {
    condition     = length(aws_cloudcontrolapi_resource.resource_policy) == 0 && length(aws_eventbridgev2_event_bus.this) == 1
    error_message = "Without shares the policy goes, and the bus stays."
  }
}

run "event_sources" {
  command   = apply
  state_key = "sources"

  variables {
    tags = { Team = "orders" }
    event_sources = {
      uploads = {
        service           = "aws.s3"
        pattern           = jsonencode({ detail-type = ["Object Created"] })
        description       = "New files."
        dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:failed" }
      }
      ec2 = { service = "aws.ec2" }
    }
  }

  assert {
    condition     = aws_cloudcontrolapi_resource.event_source["uploads"].type_name == "AWS::EventsV2::EventSource" && jsondecode(aws_cloudcontrolapi_resource.event_source["uploads"].desired_state) == { Name = "shop-dev-orders-uploads", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Description = "New files.", Configuration = { AwsServiceEventsConfiguration = { AwsService = "aws.s3", Pattern = "{\"detail-type\":[\"Object Created\"]}", OnFailureConfiguration = { Arn = "arn:aws:sqs:us-east-1:111122223333:failed" } } }, Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-uploads" }, { Key = "Team", Value = "orders" }] }
    error_message = "Every field of the event source must reach AWS."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.event_source["ec2"].desired_state) == { Name = "shop-dev-orders-ec2", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Configuration = { AwsServiceEventsConfiguration = { AwsService = "aws.ec2", OnFailureConfiguration = {} } }, Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-ec2" }, { Key = "Team", Value = "orders" }] }
    error_message = "Without a pattern all events of the service come in."
  }

  assert {
    condition     = length(module.delivery_role) == 0
    error_message = "An event source of an AWS service needs no role."
  }
}

run "event_sources_off" {
  command   = apply
  state_key = "sources"

  assert {
    condition     = length(aws_cloudcontrolapi_resource.event_source) == 0 && length(aws_eventbridgev2_event_bus.this) == 1
    error_message = "The event sources go, and the bus stays."
  }
}

run "subscriber" {
  command   = apply
  state_key = "subscriber"

  variables {
    subscribers = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" } }
  }

  assert {
    condition     = aws_cloudcontrolapi_resource.subscriber["billing"].type_name == "AWS::EventsV2::Subscriber" && jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state) == { Name = "shop-dev-orders-billing", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Type = "UNORDERED", State = "RUNNING", StartingPosition = "LATEST", Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-billing" }], InvokeConfiguration = { TargetArn = "arn:aws:sqs:us-east-1:111122223333:billing", RoleArn = "arn:aws:iam::111122223333:role/mocked" }, BatchConfiguration = { MaxBatchSize = 10, MaxBatchWindowInSeconds = 0 }, RetryPolicy = { MaxRetryAttempts = 5, MaxEventAgeInSeconds = 300, RetryStrategy = "ALL" }, OnFailureConfiguration = {}, LogConfiguration = { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }, Transformer = { Type = "RAW" } }
    error_message = "A subscriber with only a target must have the defaults of AWS."
  }

  assert {
    condition     = output.role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The module must make the role."
  }
}

run "subscriber_off" {
  command   = apply
  state_key = "subscriber"

  assert {
    condition     = length(aws_cloudcontrolapi_resource.subscriber) + length(module.delivery_role) == 0 && length(aws_eventbridgev2_event_bus.this) == 1
    error_message = "The subscriber and its role go, and the bus stays."
  }
}

run "subscriber_all_fields" {
  command = apply

  variables {
    subscribers = {
      billing = {
        target_arn  = "arn:aws:sqs:us-east-1:111122223333:billing.fifo"
        description = "Orders for billing."
        paused      = true
        filters = {
          data            = jsonencode({ detail = { total = [{ numeric = [">", 500] }] } })
          metadata        = jsonencode({ tenant = ["acme"] })
          system_metadata = jsonencode({ "aws:Source" = ["com.example.orders"] })
        }
        transform                = "{% $events.Data.detail %}"
        batch_size               = 5
        batch_window_seconds     = 300
        fifo                     = true
        replay                   = { from = 1790000000, until = 1790003600 }
        retry                    = { max_attempts = 185, max_age_seconds = 86400 }
        dead_letter_queue        = { arn = "arn:aws:sqs:us-east-1:111122223333:failed.fifo" }
        message_group_id         = "{% $events.SystemMetadata.EventGroupId %}"
        message_deduplication_id = "{% $events.SystemMetadata.\"aws:EventId\" %}"
        message_attributes       = { kind = "order" }
      }
    }
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state) == { Name = "shop-dev-orders-billing", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Type = "FIFO", State = "STOPPED", StartingPosition = "POINT_IN_TIME", Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-billing" }], InvokeConfiguration = { TargetArn = "arn:aws:sqs:us-east-1:111122223333:billing.fifo", RoleArn = "arn:aws:iam::111122223333:role/mocked", SqsParameters = { MessageGroupId = "{% $events.SystemMetadata.EventGroupId %}", MessageDeduplicationId = "{% $events.SystemMetadata.\"aws:EventId\" %}", MessageAttributes = { kind = { DataType = "String", StringValue = "order" } } } }, BatchConfiguration = { MaxBatchSize = 5, MaxBatchWindowInSeconds = 300 }, RetryPolicy = { MaxRetryAttempts = 185, MaxEventAgeInSeconds = 86400, RetryStrategy = "ALL" }, OnFailureConfiguration = { Arn = "arn:aws:sqs:us-east-1:111122223333:failed.fifo" }, LogConfiguration = { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }, Description = "Orders for billing.", FilterConfiguration = { Filters = [{ Scope = "DATA", Pattern = "{\"detail\":{\"total\":[{\"numeric\":[\"\\u003e\",500]}]}}" }, { Scope = "METADATA", Pattern = "{\"tenant\":[\"acme\"]}" }, { Scope = "SYSTEM_METADATA", Pattern = "{\"aws:Source\":[\"com.example.orders\"]}" }] }, Transformer = { Type = "JSONATA", JsonataConfiguration = { Expression = "{% $events.Data.detail %}" } }, PointInTimeConfiguration = { PointType = "TIMESTAMP", StartingPoint = 1790000000, EndPoint = 1790003600 } }
    error_message = "Every field must reach AWS."
  }
}

run "subscriber_null_fields" {
  command = apply

  variables {
    subscribers = {
      billing = {
        target_arn               = "arn:aws:sqs:us-east-1:111122223333:billing"
        description              = null
        paused                   = null
        filters                  = null
        transform                = null
        batch_size               = null
        batch_window_seconds     = null
        fifo                     = null
        replay                   = null
        retry                    = null
        dead_letter_queue        = null
        message_group_id         = null
        message_deduplication_id = null
        message_attributes       = null
        partition_key            = null
        wait_for_result          = null
        timeout_seconds          = null
        http                     = null
        api_call                 = null
      }
    }
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state) == { Name = "shop-dev-orders-billing", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Type = "UNORDERED", State = "RUNNING", StartingPosition = "LATEST", Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-billing" }], InvokeConfiguration = { TargetArn = "arn:aws:sqs:us-east-1:111122223333:billing", RoleArn = "arn:aws:iam::111122223333:role/mocked" }, BatchConfiguration = { MaxBatchSize = 10, MaxBatchWindowInSeconds = 0 }, RetryPolicy = { MaxRetryAttempts = 5, MaxEventAgeInSeconds = 300, RetryStrategy = "ALL" }, OnFailureConfiguration = {}, LogConfiguration = { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }, Transformer = { Type = "RAW" } }
    error_message = "null must be the same as not set."
  }
}

run "targets" {
  command = apply

  variables {
    subscribers = {
      topic = {
        target_arn         = "arn:aws:sns:us-east-1:111122223333:orders.fifo"
        message_group_id   = "all"
        message_attributes = { kind = "order" }
      }
      function = {
        target_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders:live"

      }
      function-sync = {
        target_arn      = "arn:aws:lambda:us-east-1:111122223333:function:orders"
        wait_for_result = true
        timeout_seconds = 30
        batch_size      = 100
      }
      workflow = {
        target_arn = "arn:aws:states:us-east-1:111122223333:stateMachine:orders"

      }
      workflow-sync = {
        target_arn      = "arn:aws:states:us-east-1:111122223333:stateMachine:orders-express"
        wait_for_result = true
      }
      stream = {
        target_arn    = "arn:aws:kinesis:us-east-1:111122223333:stream/orders"
        partition_key = "{% $events.SystemMetadata.EventGroupId %}"
        batch_size    = 500
      }
      archive = {
        target_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders"

      }
      classic = {
        target_arn = "arn:aws:events:us-east-1:111122223333:event-bus/default"

      }
      other-bus = {
        target_arn = "arn:aws:events:eu-west-1:111122223333:event-busv2/copy/abcdefghijklmnopqrstuvwxy"

      }
      api = {
        target_arn      = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/POST/orders"
        timeout_seconds = 1
        http            = { path_values = ["orders"], headers = { X-Kind = "order" }, query = { dry = "false" } }
      }
      partner-api = {
        target_arn = "arn:aws:events:us-east-1:111122223333:api-destination/partner/11111111-1111-4111-8111-111111111111"

      }

      task = {
        target_arn      = "arn:aws:events:::aws-sdk:ecs:runTask"
        timeout_seconds = 10
        api_call = {
          input = jsonencode({ Cluster = "shop", TaskDefinition = "orders" })
          permissions = {
            run  = { actions = ["ecs:RunTask"], resources = ["arn:aws:ecs:us-east-1:111122223333:task-definition/orders:*"] }
            pass = { actions = ["iam:PassRole"], resources = ["arn:aws:iam::111122223333:role/orders-task"] }
          }
        }
      }
      table = {
        target_arn        = "arn:aws:events:::aws-sdk:dynamodb:putItem"
        dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:failed" }
        api_call = {
          input       = "{% { \"TableName\": \"orders\" } %}"
          permissions = { write = { actions = ["dynamodb:PutItem"], resources = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders"] } }
        }
      }
    }
    target_kms_key_arns = { queues = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["topic"].desired_state) == { Name = "shop-dev-orders-topic", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Type = "UNORDERED", State = "RUNNING", StartingPosition = "LATEST", Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-topic" }], InvokeConfiguration = { TargetArn = "arn:aws:sns:us-east-1:111122223333:orders.fifo", RoleArn = "arn:aws:iam::111122223333:role/mocked", SnsParameters = { MessageGroupId = "all", MessageAttributes = { kind = { DataType = "String", StringValue = "order" } } } }, BatchConfiguration = { MaxBatchSize = 10, MaxBatchWindowInSeconds = 0 }, RetryPolicy = { MaxRetryAttempts = 5, MaxEventAgeInSeconds = 300, RetryStrategy = "ALL" }, OnFailureConfiguration = {}, LogConfiguration = { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }, Transformer = { Type = "RAW" } }
    error_message = "The sns target must get its own parameters."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["function"].desired_state) == { Name = "shop-dev-orders-function", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Type = "UNORDERED", State = "RUNNING", StartingPosition = "LATEST", Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-function" }], InvokeConfiguration = { TargetArn = "arn:aws:lambda:us-east-1:111122223333:function:orders:live", RoleArn = "arn:aws:iam::111122223333:role/mocked", LambdaParameters = { InvocationType = "EVENT" } }, BatchConfiguration = { MaxBatchSize = 10, MaxBatchWindowInSeconds = 0 }, RetryPolicy = { MaxRetryAttempts = 5, MaxEventAgeInSeconds = 300, RetryStrategy = "ALL" }, OnFailureConfiguration = {}, LogConfiguration = { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }, Transformer = { Type = "RAW" } }
    error_message = "The lambda target must get its own parameters."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["function-sync"].desired_state) == { Name = "shop-dev-orders-function-sync", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Type = "UNORDERED", State = "RUNNING", StartingPosition = "LATEST", Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-function-sync" }], InvokeConfiguration = { TargetArn = "arn:aws:lambda:us-east-1:111122223333:function:orders", RoleArn = "arn:aws:iam::111122223333:role/mocked", LambdaParameters = { InvocationType = "REQUEST_RESPONSE", InvocationTimeoutSeconds = "30" } }, BatchConfiguration = { MaxBatchSize = 100, MaxBatchWindowInSeconds = 0 }, RetryPolicy = { MaxRetryAttempts = 5, MaxEventAgeInSeconds = 300, RetryStrategy = "ALL" }, OnFailureConfiguration = {}, LogConfiguration = { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }, Transformer = { Type = "RAW" } }
    error_message = "The lambda target must get its own parameters."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["workflow"].desired_state) == { Name = "shop-dev-orders-workflow", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Type = "UNORDERED", State = "RUNNING", StartingPosition = "LATEST", Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-workflow" }], InvokeConfiguration = { TargetArn = "arn:aws:states:us-east-1:111122223333:stateMachine:orders", RoleArn = "arn:aws:iam::111122223333:role/mocked", StepFunctionsParameters = { InvocationType = "EVENT" } }, BatchConfiguration = { MaxBatchSize = 10, MaxBatchWindowInSeconds = 0 }, RetryPolicy = { MaxRetryAttempts = 5, MaxEventAgeInSeconds = 300, RetryStrategy = "ALL" }, OnFailureConfiguration = {}, LogConfiguration = { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }, Transformer = { Type = "RAW" } }
    error_message = "The states target must get its own parameters."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["workflow-sync"].desired_state) == { Name = "shop-dev-orders-workflow-sync", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Type = "UNORDERED", State = "RUNNING", StartingPosition = "LATEST", Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-workflow-sync" }], InvokeConfiguration = { TargetArn = "arn:aws:states:us-east-1:111122223333:stateMachine:orders-express", RoleArn = "arn:aws:iam::111122223333:role/mocked", StepFunctionsParameters = { InvocationType = "REQUEST_RESPONSE" } }, BatchConfiguration = { MaxBatchSize = 10, MaxBatchWindowInSeconds = 0 }, RetryPolicy = { MaxRetryAttempts = 5, MaxEventAgeInSeconds = 300, RetryStrategy = "ALL" }, OnFailureConfiguration = {}, LogConfiguration = { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }, Transformer = { Type = "RAW" } }
    error_message = "The states target must get its own parameters."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["stream"].desired_state) == { Name = "shop-dev-orders-stream", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Type = "UNORDERED", State = "RUNNING", StartingPosition = "LATEST", Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-stream" }], InvokeConfiguration = { TargetArn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders", RoleArn = "arn:aws:iam::111122223333:role/mocked", KinesisParameters = { PartitionKey = "{% $events.SystemMetadata.EventGroupId %}" } }, BatchConfiguration = { MaxBatchSize = 500, MaxBatchWindowInSeconds = 0 }, RetryPolicy = { MaxRetryAttempts = 5, MaxEventAgeInSeconds = 300, RetryStrategy = "ALL" }, OnFailureConfiguration = {}, LogConfiguration = { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }, Transformer = { Type = "RAW" } }
    error_message = "The kinesis target must get its own parameters."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["archive"].desired_state) == { Name = "shop-dev-orders-archive", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Type = "UNORDERED", State = "RUNNING", StartingPosition = "LATEST", Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-archive" }], InvokeConfiguration = { TargetArn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders", RoleArn = "arn:aws:iam::111122223333:role/mocked" }, BatchConfiguration = { MaxBatchSize = 500, MaxBatchWindowInSeconds = 0 }, RetryPolicy = { MaxRetryAttempts = 5, MaxEventAgeInSeconds = 300, RetryStrategy = "ALL" }, OnFailureConfiguration = {}, LogConfiguration = { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }, Transformer = { Type = "RAW" } }
    error_message = "The firehose target must get its own parameters."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["classic"].desired_state) == { Name = "shop-dev-orders-classic", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Type = "UNORDERED", State = "RUNNING", StartingPosition = "LATEST", Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-classic" }], InvokeConfiguration = { TargetArn = "arn:aws:events:us-east-1:111122223333:event-bus/default", RoleArn = "arn:aws:iam::111122223333:role/mocked" }, BatchConfiguration = { MaxBatchSize = 10, MaxBatchWindowInSeconds = 0 }, RetryPolicy = { MaxRetryAttempts = 5, MaxEventAgeInSeconds = 300, RetryStrategy = "ALL" }, OnFailureConfiguration = {}, LogConfiguration = { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }, Transformer = { Type = "RAW" } }
    error_message = "The event-bus target must get its own parameters."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["other-bus"].desired_state) == { Name = "shop-dev-orders-other-bus", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Type = "UNORDERED", State = "RUNNING", StartingPosition = "LATEST", Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-other-bus" }], InvokeConfiguration = { TargetArn = "arn:aws:events:eu-west-1:111122223333:event-busv2/copy/abcdefghijklmnopqrstuvwxy", RoleArn = "arn:aws:iam::111122223333:role/mocked" }, BatchConfiguration = { MaxBatchSize = 100, MaxBatchWindowInSeconds = 0 }, RetryPolicy = { MaxRetryAttempts = 5, MaxEventAgeInSeconds = 300, RetryStrategy = "ALL" }, OnFailureConfiguration = {}, LogConfiguration = { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }, Transformer = { Type = "RAW" } }
    error_message = "The event-busv2 target must get its own parameters."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["api"].desired_state) == { Name = "shop-dev-orders-api", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Type = "UNORDERED", State = "RUNNING", StartingPosition = "LATEST", Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-api" }], InvokeConfiguration = { TargetArn = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/POST/orders", RoleArn = "arn:aws:iam::111122223333:role/mocked", HttpParameters = { InvocationTimeoutSeconds = "1", PathParameterValues = ["orders"], HeaderParameters = { X-Kind = "order" }, QueryStringParameters = { dry = "false" } } }, BatchConfiguration = { MaxBatchSize = 1, MaxBatchWindowInSeconds = 0 }, RetryPolicy = { MaxRetryAttempts = 5, MaxEventAgeInSeconds = 300, RetryStrategy = "ALL" }, OnFailureConfiguration = {}, LogConfiguration = { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }, Transformer = { Type = "RAW" } }
    error_message = "The execute-api target must get its own parameters."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["partner-api"].desired_state) == { Name = "shop-dev-orders-partner-api", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Type = "UNORDERED", State = "RUNNING", StartingPosition = "LATEST", Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-partner-api" }], InvokeConfiguration = { TargetArn = "arn:aws:events:us-east-1:111122223333:api-destination/partner/11111111-1111-4111-8111-111111111111", RoleArn = "arn:aws:iam::111122223333:role/mocked" }, BatchConfiguration = { MaxBatchSize = 1, MaxBatchWindowInSeconds = 0 }, RetryPolicy = { MaxRetryAttempts = 5, MaxEventAgeInSeconds = 300, RetryStrategy = "ALL" }, OnFailureConfiguration = {}, LogConfiguration = { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }, Transformer = { Type = "RAW" } }
    error_message = "The api-destination target must get its own parameters."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["task"].desired_state) == { Name = "shop-dev-orders-task", EventBusArn = "arn:aws:events:us-east-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy", Type = "UNORDERED", State = "RUNNING", StartingPosition = "LATEST", Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-orders-task" }], InvokeConfiguration = { TargetArn = "arn:aws:events:::aws-sdk:ecs:runTask", RoleArn = "arn:aws:iam::111122223333:role/mocked", UniversalTargetParameters = { Input = "{\"Cluster\":\"shop\",\"TaskDefinition\":\"orders\"}", InvocationTimeoutSeconds = "10" } }, BatchConfiguration = { MaxBatchSize = 1, MaxBatchWindowInSeconds = 0 }, RetryPolicy = { MaxRetryAttempts = 5, MaxEventAgeInSeconds = 300, RetryStrategy = "ALL" }, OnFailureConfiguration = {}, LogConfiguration = { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" } }
    error_message = "An API call must have its request and no transformer."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["table"].desired_state).InvokeConfiguration.UniversalTargetParameters.Input == "{% { \"TableName\": \"orders\" } %}"
    error_message = "An expression must reach AWS unchanged."
  }

  assert {
    condition     = jsonencode(local.delivery_statements) == jsonencode([{ Effect = "Allow", Action = "events:InvokeApiDestination", Resource = ["arn:aws:events:us-east-1:111122223333:api-destination/partner/11111111-1111-4111-8111-111111111111"] }, { Effect = "Allow", Action = "events:PutEvents", Resource = ["arn:aws:events:us-east-1:111122223333:event-bus/default", "arn:aws:events:eu-west-1:111122223333:event-busv2/copy/abcdefghijklmnopqrstuvwxy"] }, { Effect = "Allow", Action = "events:PutRawEvents", Resource = ["arn:aws:events:eu-west-1:111122223333:event-busv2/copy/abcdefghijklmnopqrstuvwxy"] }, { Effect = "Allow", Action = "execute-api:Invoke", Resource = ["arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/POST/orders"] }, { Effect = "Allow", Action = "firehose:PutRecordBatch", Resource = ["arn:aws:firehose:us-east-1:111122223333:deliverystream/orders"] }, { Effect = "Allow", Action = "kinesis:PutRecords", Resource = ["arn:aws:kinesis:us-east-1:111122223333:stream/orders"] }, { Effect = "Allow", Action = "kms:Decrypt", Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"] }, { Effect = "Allow", Action = "kms:GenerateDataKey", Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"] }, { Effect = "Allow", Action = "lambda:InvokeFunction", Resource = ["arn:aws:lambda:us-east-1:111122223333:function:orders:live", "arn:aws:lambda:us-east-1:111122223333:function:orders"] }, { Effect = "Allow", Action = "sns:Publish", Resource = ["arn:aws:sns:us-east-1:111122223333:orders.fifo"] }, { Effect = "Allow", Action = "sqs:SendMessage", Resource = ["arn:aws:sqs:us-east-1:111122223333:failed"] }, { Effect = "Allow", Action = "states:StartExecution", Resource = ["arn:aws:states:us-east-1:111122223333:stateMachine:orders"] }, { Effect = "Allow", Action = "states:StartSyncExecution", Resource = ["arn:aws:states:us-east-1:111122223333:stateMachine:orders-express"] }, { Effect = "Allow", Action = ["dynamodb:PutItem"], Resource = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders"] }, { Effect = "Allow", Action = ["iam:PassRole"], Resource = ["arn:aws:iam::111122223333:role/orders-task"] }, { Effect = "Allow", Action = ["ecs:RunTask"], Resource = ["arn:aws:ecs:us-east-1:111122223333:task-definition/orders:*"] }])
    error_message = "The role may use only the targets, the dead-letter queue and the key."
  }
}

run "replay_from_oldest" {
  command   = apply
  state_key = "replay"

  variables {
    subscribers = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing", replay = {}, transform = "WITH_METADATA", filters = { metadata = jsonencode({ tenant = ["acme"] }) } } }
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state).StartingPosition == "POINT_IN_TIME" && jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state).PointInTimeConfiguration == { PointType = "HORIZON" } && jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state).Transformer == { Type = "WITH_METADATA" } && length(jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state).FilterConfiguration.Filters) == 1
    error_message = "replay = {} must start at the oldest event."
  }
}

run "replay_change" {
  command   = apply
  state_key = "replay"

  variables {
    subscribers = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing", replay = { from = 1790000000 } } }
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state).PointInTimeConfiguration == { PointType = "TIMESTAMP", StartingPoint = 1790000000 } && terraform_data.subscriber["billing"].input.replay.from == 1790000000
    error_message = "A new start must reach AWS."
  }
}

run "own_role" {
  command = apply

  variables {
    role        = { arn = "arn:aws:iam::111122223333:role/own/events" }
    subscribers = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" }, copy = { target_arn = "arn:aws:events:::aws-sdk:s3:copyObject", api_call = { input = "{}" } } }
  }

  assert {
    condition     = length(module.delivery_role) == 0 && output.role_arn == "arn:aws:iam::111122223333:role/own/events" && jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state).InvokeConfiguration.RoleArn == "arn:aws:iam::111122223333:role/own/events"
    error_message = "With your own role the module makes none."
  }
}

run "role_settings" {
  command = apply

  variables {
    managed_policy_arns      = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    subscribers              = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" } }
  }

  assert {
    condition     = module.delivery_role[0].name != "" && length(module.delivery_role) == 1
    error_message = "A boundary and more policies must be accepted."
  }
}

run "existing_bus" {
  command = apply

  variables {
    existing_bus  = { arn = "arn:aws:events:us-east-1:444455556666:event-busv2/platform-prod-orders/zyxwvutsrqponmlkjihgfedcb" }
    encryption    = "aws_key"
    kms_key_arn   = null
    event_sources = { ec2 = { service = "aws.ec2" } }
    subscribers   = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" } }
    alarms        = { create = true }
  }

  assert {
    condition     = length(aws_eventbridgev2_event_bus.this) == 0 && output.arn == "arn:aws:events:us-east-1:444455556666:event-busv2/platform-prod-orders/zyxwvutsrqponmlkjihgfedcb" && jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state).EventBusArn == "arn:aws:events:us-east-1:444455556666:event-busv2/platform-prod-orders/zyxwvutsrqponmlkjihgfedcb" && jsondecode(aws_cloudcontrolapi_resource.event_source["ec2"].desired_state).EventBusArn == "arn:aws:events:us-east-1:444455556666:event-busv2/platform-prod-orders/zyxwvutsrqponmlkjihgfedcb"
    error_message = "The module must use the bus of the other account and create none."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["billing_dead_letters", "billing_dead_letters_failed", "billing_dropped"]) && local.alarms["billing_dropped"].dimensions["EventBus"] == "platform-prod-orders/zyxwvutsrqponmlkjihgfedcb"
    error_message = "Only the alarms of the own subscribers may exist."
  }
}

run "existing_bus_key" {
  command = apply

  variables {
    existing_bus = { arn = "arn:aws:events:us-east-1:444455556666:event-busv2/platform-prod-orders/zyxwvutsrqponmlkjihgfedcb" }
  }

  assert {
    condition     = length(jsondecode(output.publisher_policy_json).Statement) == 1
    error_message = "Your key is not the key of the other bus, so publishers get no right on it."
  }
}

run "logs" {
  command   = apply
  state_key = "logs"

  variables {
    subscribers     = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" }, audit = { target_arn = "arn:aws:sqs:us-east-1:111122223333:audit" }, noisy = { target_arn = "arn:aws:sqs:us-east-1:111122223333:noisy" } }
    subscriber_logs = { create = true, level = "INFO", include_payload = "FULL", disabled = ["noisy"], retention_in_days = 14 }
  }

  override_resource {
    target = aws_cloudcontrolapi_resource.subscriber["billing"]
    values = { id = "arn:aws:events:us-east-1:111122223333:subscriber/shop-dev-orders-billing/subscriberid1234567890123" }
  }

  override_resource {
    target = aws_cloudcontrolapi_resource.subscriber["audit"]
    values = { id = "arn:aws:events:us-east-1:111122223333:subscriber/shop-dev-orders-audit/subscriberid1234567890123" }
  }

  override_resource {
    target = aws_cloudcontrolapi_resource.subscriber["noisy"]
    values = { id = "arn:aws:events:us-east-1:111122223333:subscriber/shop-dev-orders-noisy/subscriberid1234567890123" }
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state).LogConfiguration == { Level = "INFO", IncludePayload = "FULL" } && jsondecode(aws_cloudcontrolapi_resource.subscriber["audit"].desired_state).LogConfiguration.Level == "INFO" && jsondecode(aws_cloudcontrolapi_resource.subscriber["noisy"].desired_state).LogConfiguration == { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }
    error_message = "Logs must be on, except for the disabled subscriber."
  }

  assert {
    condition     = length(module.log_group) == 1 && length(module.log_export) == 1 && local.logged_subscribers == toset(["audit", "billing"])
    error_message = "The log group and the delivery must exist."
  }
}

run "logs_all_disabled" {
  command = apply

  variables {
    subscribers     = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" } }
    subscriber_logs = { create = true, disabled = ["billing"] }
  }

  assert {
    condition     = length(module.log_export) == 0 && jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state).LogConfiguration.Level == "OFF"
    error_message = "A disabled subscriber writes no logs."
  }
}

run "logs_off" {
  command   = apply
  state_key = "logs"

  variables {
    subscribers = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" }, audit = { target_arn = "arn:aws:sqs:us-east-1:111122223333:audit" }, noisy = { target_arn = "arn:aws:sqs:us-east-1:111122223333:noisy" } }
  }

  assert {
    condition     = length(module.log_group) + length(module.log_export) == 0 && jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state).LogConfiguration == { Level = "OFF", IncludePayload = "ON_ERROR_ONLY" }
    error_message = "The logs go, and the subscribers stay."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    subscribers = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" } }
    alarms      = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["publish_throttled", "publish_failed", "billing_dropped", "billing_dead_letters", "billing_dead_letters_failed"])
    error_message = "Every alarm with a good default must exist."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarms) : alarm.namespace == "AWS/EventsV2" && alarm.threshold == 0 && alarm.statistic == "Sum"])
    error_message = "The alarms must fire at the first event."
  }

  assert {
    condition     = local.alarms["publish_throttled"].metric_name == "PublishEventsApproximateThrottledCallCount" && local.alarms["publish_failed"].metric_name == "PublishEventsFailedEntriesCount" && local.alarms["publish_failed"].dimensions == { EventBus = "shop-dev-orders" }
    error_message = "The alarms of the bus must use its name."
  }

  assert {
    condition     = local.alarms["billing_dropped"].metric_name == "EventsDropped" && local.alarms["billing_dead_letters"].metric_name == "OnFailureDestinationDelivered" && local.alarms["billing_dead_letters_failed"].metric_name == "OnFailureDestinationFailed" && local.alarms["billing_dropped"].dimensions == { EventBus = "shop-dev-orders/abcdefghijklmnopqrstuvwxy", Subscriber = "shop-dev-orders-billing/subscriberid1234567890123" }
    error_message = "The alarms of a subscriber must use the end of both ARNs."
  }
}

run "alarms_choice" {
  command   = apply
  state_key = "alarms"

  variables {
    subscribers = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" } }
    alarms      = { create = true, disabled = ["publish_failed", "billing_dropped"], thresholds = { billing_backlog_age = 600000, billing_dead_letters = 5, billing_dropped = 1 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["publish_throttled", "billing_dead_letters", "billing_dead_letters_failed", "billing_backlog_age"]) && local.alarms["billing_backlog_age"].threshold == 600000 && local.alarms["billing_backlog_age"].statistic == "Maximum" && local.alarms["billing_backlog_age"].metric_name == "ApproximateBacklogAge" && local.alarms["billing_dead_letters"].threshold == 5
    error_message = "disabled wins, and thresholds must reach the alarms."
  }
}

run "alarms_off" {
  command   = apply
  state_key = "alarms"

  variables {
    subscribers = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" } }
  }

  assert {
    condition     = length(output.alarm_arns) == 0 && length(aws_cloudcontrolapi_resource.subscriber) == 1
    error_message = "The alarms go, and the subscriber stays."
  }
}

run "china" {
  command = apply

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    shared_with = { partner = { principal = "444455556666", access = ["publish"] } }
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.resource_policy[0].desired_state).PolicyDocument.Statement[0].Principal.AWS == "arn:aws-cn:iam::444455556666:root"
    error_message = "ARNs must have the partition."
  }
}

run "limits_low" {
  command = apply

  variables {
    retention_in_days = 1
    subscribers       = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing", batch_size = 1, retry = { max_attempts = 0, max_age_seconds = 60 } } }
    tags              = { for i in range(46) : "key${i}" => "v" }
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state).BatchConfiguration.MaxBatchSize == 1 && jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state).RetryPolicy.MaxRetryAttempts == 0 && jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state).RetryPolicy.MaxEventAgeInSeconds == 60 && length(jsondecode(aws_cloudcontrolapi_resource.subscriber["billing"].desired_state).Tags) == 50
    error_message = "The lowest values and 46 tags must be accepted."
  }
}

run "application_wrong" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_wrong" {
  command = plan

  variables {
    name = "orders-"
  }

  expect_failures = [var.name]
}

run "name_too_long" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "key${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_reserved" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_wrong_key" {
  command = plan

  variables {
    tags = { "a!" = "v" }
  }

  expect_failures = [var.tags]
}

run "description_empty" {
  command = plan

  variables {
    description = ""
  }

  expect_failures = [var.description]
}

run "description_line_break" {
  command = plan

  variables {
    description = "a\nb"
  }

  expect_failures = [var.description]
}

run "description_too_long" {
  command = plan

  variables {
    description = join("", [for i in range(513) : "a"])
  }

  expect_failures = [var.description]
}

run "existing_bus_without_id" {
  command = plan

  variables {
    existing_bus = { arn = "arn:aws:events:us-east-1:444455556666:event-busv2/orders" }
  }

  expect_failures = [var.existing_bus]
}

run "existing_bus_classic" {
  command = plan

  variables {
    existing_bus = { arn = "arn:aws:events:us-east-1:444455556666:event-bus/orders" }
  }

  expect_failures = [var.existing_bus]
}

run "existing_bus_with_bus_settings_0" {
  command = plan

  variables {
    existing_bus      = { arn = "arn:aws:events:us-east-1:444455556666:event-busv2/platform-prod-orders/zyxwvutsrqponmlkjihgfedcb" }
    retention_in_days = 7
  }

  expect_failures = [var.existing_bus]
}

run "existing_bus_with_bus_settings_1" {
  command = plan

  variables {
    existing_bus = { arn = "arn:aws:events:us-east-1:444455556666:event-busv2/platform-prod-orders/zyxwvutsrqponmlkjihgfedcb" }
    description  = "x"
  }

  expect_failures = [var.existing_bus]
}

run "existing_bus_with_bus_settings_2" {
  command = plan

  variables {
    existing_bus = { arn = "arn:aws:events:us-east-1:444455556666:event-busv2/platform-prod-orders/zyxwvutsrqponmlkjihgfedcb" }
    shared_with  = { a = { principal = "444455556666", access = ["publish"] } }
  }

  expect_failures = [var.existing_bus]
}

run "existing_bus_with_bus_settings_3" {
  command = plan

  variables {
    existing_bus      = { arn = "arn:aws:events:us-east-1:444455556666:event-busv2/platform-prod-orders/zyxwvutsrqponmlkjihgfedcb" }
    policy_statements = { A = { actions = ["events:PutEvents"], principals = ["arn:aws:iam::444455556666:root"] } }
  }

  expect_failures = [var.existing_bus]
}

run "retention_wrong_0" {
  command = plan

  variables {
    retention_in_days = 0
  }

  expect_failures = [var.retention_in_days]
}

run "retention_wrong_1" {
  command = plan

  variables {
    retention_in_days = 366
  }

  expect_failures = [var.retention_in_days]
}

run "retention_wrong_2" {
  command = plan

  variables {
    retention_in_days = 1.5
  }

  expect_failures = [var.retention_in_days]
}

run "encryption_off" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "key_missing" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_alias" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_check_key_state" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Disabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "key_check_key_manager" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "key_check_key_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "key_check_aws_account_id" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "444455556666"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "key_other_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "shared_with_wrong_0" {
  command = plan

  variables {
    shared_with = { a-b = { principal = "444455556666", access = ["publish"] } }
  }

  expect_failures = [var.shared_with]
}

run "shared_with_wrong_1" {
  command = plan

  variables {
    shared_with = { a = { principal = "44445555", access = ["publish"] } }
  }

  expect_failures = [var.shared_with]
}

run "shared_with_wrong_2" {
  command = plan

  variables {
    shared_with = { a = { principal = "*", access = ["publish"] } }
  }

  expect_failures = [var.shared_with]
}

run "shared_with_wrong_3" {
  command = plan

  variables {
    shared_with = { a = { principal = "444455556666", access = [] } }
  }

  expect_failures = [var.shared_with]
}

run "shared_with_wrong_4" {
  command = plan

  variables {
    shared_with = { a = { principal = "444455556666", access = ["admin"] } }
  }

  expect_failures = [var.shared_with]
}

run "policy_wrong_0" {
  command = plan

  variables {
    policy_statements = { a-b = { actions = ["events:PutEvents"], principals = ["arn:aws:iam::444455556666:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "policy_wrong_1" {
  command = plan

  variables {
    policy_statements = { ShareX = { actions = ["events:PutEvents"], principals = ["arn:aws:iam::444455556666:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "policy_wrong_2" {
  command = plan

  variables {
    policy_statements = { A = { actions = ["events:PutEvents"], principals = ["arn:aws:iam::444455556666:root"], effect = "Maybe" } }
  }

  expect_failures = [var.policy_statements]
}

run "policy_wrong_3" {
  command = plan

  variables {
    policy_statements = { A = { actions = ["events:DeleteEventBus"], principals = ["arn:aws:iam::444455556666:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "policy_wrong_4" {
  command = plan

  variables {
    policy_statements = { A = { actions = ["events:*"], principals = ["arn:aws:iam::444455556666:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "policy_wrong_5" {
  command = plan

  variables {
    policy_statements = { A = { actions = [], principals = ["arn:aws:iam::444455556666:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "policy_wrong_6" {
  command = plan

  variables {
    policy_statements = { A = { actions = ["events:PutEvents"], principals = ["444455556666"] } }
  }

  expect_failures = [var.policy_statements]
}

run "policy_wrong_7" {
  command = plan

  variables {
    policy_statements = { A = { actions = ["events:PutEvents"], principals = ["arn:aws:iam::444455556666:root"], conditions = [{ test = "StringEquals", variable = "events:source", values = [] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "policy_wrong_8" {
  command = plan

  variables {
    policy_statements = { A = { actions = ["events:PutEvents"], principals = ["arn:aws:iam::444455556666:root"], conditions = [{ test = "StringEquals", variable = "events:source", values = ["a"] }, { test = "StringEquals", variable = "events:Source", values = ["b"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "policy_wrong_9" {
  command = plan

  variables {
    policy_statements = { A = { actions = ["events:PutEvents"], principals = ["*"] } }
  }

  expect_failures = [var.policy_statements]
}

run "policy_wrong_10" {
  command = plan

  variables {
    policy_statements = { A = { actions = ["events:PutEvents"], principals = ["*"], conditions = [{ test = "StringEquals", variable = "events:source", values = ["a"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "event_source_wrong_0" {
  command = plan

  variables {
    event_sources = { A = { service = "aws.s3" } }
  }

  expect_failures = [var.event_sources]
}

run "event_source_wrong_1" {
  command = plan

  variables {
    event_sources = { a = { service = "s3" } }
  }

  expect_failures = [var.event_sources]
}

run "event_source_wrong_2" {
  command = plan

  variables {
    event_sources = { a = { service = "aws.*" } }
  }

  expect_failures = [var.event_sources]
}

run "event_source_wrong_3" {
  command = plan

  variables {
    event_sources = { a = { service = "aws.s3", pattern = "x" } }
  }

  expect_failures = [var.event_sources]
}

run "event_source_wrong_4" {
  command = plan

  variables {
    event_sources = { a = { service = "aws.s3", pattern = jsonencode({ source = ["aws.s3"] }) } }
  }

  expect_failures = [var.event_sources]
}

run "event_source_wrong_5" {
  command = plan

  variables {
    event_sources = { a = { service = "aws.s3", description = "" } }
  }

  expect_failures = [var.event_sources]
}

run "event_source_wrong_6" {
  command = plan

  variables {
    event_sources = { a = { service = "aws.s3", dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:failed.fifo" } } }
  }

  expect_failures = [var.event_sources]
}

run "event_source_queue_other_account" {
  command = plan

  variables {
    event_sources = { a = { service = "aws.s3", dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:444455556666:failed" } } }
  }

  expect_failures = [aws_cloudcontrolapi_resource.event_source["a"]]
}

run "event_source_other_region" {
  command = plan

  variables {
    existing_bus  = { arn = "arn:aws:events:eu-west-1:444455556666:event-busv2/platform-prod-orders/zyxwvutsrqponmlkjihgfedcb" }
    event_sources = { a = { service = "aws.s3" } }
  }

  expect_failures = [aws_cloudcontrolapi_resource.event_source["a"]]
}

run "subscriber_wrong_label" {
  command = plan

  variables {
    subscribers = { A = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_null_entry" {
  command = plan

  variables {
    subscribers = { a = null }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_target_type" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:s3:::bucket" } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_target_action_case" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:events:::aws-sdk:ecs:RunTask", api_call = { input = "{}", permissions = { run = { actions = ["ecs:RunTask"], resources = ["*"] } } } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_description" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", description = "" } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_filters_empty" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", filters = {} } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_filters_not_json" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", filters = { data = "x" } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_filters_metadata_list" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", filters = { metadata = "[1]" } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_filters_too_long" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", filters = { data = jsonencode({ a = [format("%4096s", "a")] }) } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_filters_wildcard" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", filters = { data = jsonencode({ a = [{ wildcard = "x*" }] }) } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_transform" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", transform = "JSONATA" } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_transform_open" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", transform = "{% $events" } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_transform_classic" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:events:us-east-1:111122223333:event-bus/default", transform = "WITH_METADATA" } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_transform_api_call" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:events:::aws-sdk:ecs:runTask", transform = "WITH_METADATA", api_call = { input = "{}", permissions = { run = { actions = ["ecs:RunTask"], resources = ["*"] } } } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_batch_zero" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:lambda:us-east-1:111122223333:function:f", batch_size = 0 } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_batch_too_large" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:lambda:us-east-1:111122223333:function:f", batch_size = 501 } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_window" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", batch_window_seconds = 301 } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_replay_until_only" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", replay = { until = 1790000000 } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_replay_order" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", replay = { from = 1790000001, until = 1790000000 } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_replay_fraction" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", replay = { from = 1.5 } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_retry_attempts" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", retry = { max_attempts = 186 } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_retry_age_low" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", retry = { max_age_seconds = 59 } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_retry_age_high" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", retry = { max_age_seconds = 86401 } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_dead_letter" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", dead_letter_queue = { arn = "arn:aws:sns:us-east-1:111122223333:x" } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_fifo_without_group" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q.fifo" } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_group_without_fifo" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", message_group_id = "a" } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_deduplication_without_fifo" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", message_deduplication_id = "a" } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_attributes" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:lambda:us-east-1:111122223333:function:f", message_attributes = { a = "b" } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_attributes_too_many" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", message_attributes = { for i in range(11) : "a${i}" => "b" } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_partition_key_missing" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/s" } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_partition_key" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", partition_key = "a" } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_wait" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", wait_for_result = true } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_timeout_high" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:lambda:us-east-1:111122223333:function:f", timeout_seconds = 31 } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_timeout_target" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", timeout_seconds = 5 } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_http_target" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", http = {} } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_http_header" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:execute-api:us-east-1:111122223333:a1/prod/POST/x", http = { headers = { Authorization = "x" } } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_api_call_missing" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:events:::aws-sdk:ecs:runTask" } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_api_call_target" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", api_call = { input = "{}", permissions = { run = { actions = ["ecs:RunTask"], resources = ["*"] } } } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_api_call_input" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:events:::aws-sdk:ecs:runTask", api_call = { input = "x", permissions = { run = { actions = ["ecs:RunTask"], resources = ["*"] } } } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_api_call_without_permissions" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:events:::aws-sdk:ecs:runTask", api_call = { input = "{}" } } }
  }

  expect_failures = [var.subscribers]
}

run "subscriber_wrong_api_call_action" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:events:::aws-sdk:ecs:runTask", api_call = { input = "{}", permissions = { a = { actions = ["ecs:*"], resources = ["*"] } } } } }
  }

  expect_failures = [var.subscribers]
}

run "api_call_permissions_with_role" {
  command = plan

  variables {
    role        = { arn = "arn:aws:iam::111122223333:role/mocked" }
    subscribers = { a = { target_arn = "arn:aws:events:::aws-sdk:ecs:runTask", api_call = { input = "{}", permissions = { run = { actions = ["ecs:RunTask"], resources = ["*"] } } } } }
  }

  expect_failures = [var.subscribers]
}

run "batch_above_target_0" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q", batch_size = 11 } }
  }

  expect_failures = [aws_cloudcontrolapi_resource.subscriber["a"]]
}

run "batch_above_target_1" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:lambda:us-east-1:111122223333:function:f", batch_size = 101 } }
  }

  expect_failures = [aws_cloudcontrolapi_resource.subscriber["a"]]
}

run "batch_above_target_2" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:execute-api:us-east-1:111122223333:a1/prod/POST/x", batch_size = 2 } }
  }

  expect_failures = [aws_cloudcontrolapi_resource.subscriber["a"]]
}

run "target_other_account" {
  command = plan

  variables {
    subscribers = { a = { target_arn = "arn:aws:sqs:us-east-1:444455556666:q" } }
  }

  expect_failures = [aws_cloudcontrolapi_resource.subscriber["a"]]
}

run "subscriber_other_region" {
  command = plan

  variables {
    existing_bus = { arn = "arn:aws:events:eu-west-1:444455556666:event-busv2/platform-prod-orders/zyxwvutsrqponmlkjihgfedcb" }
    subscribers  = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
  }

  expect_failures = [aws_cloudcontrolapi_resource.subscriber["a"]]
}

run "target_key_alias" {
  command = plan

  variables {
    subscribers         = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
    target_kms_key_arns = { a = "alias/x" }
  }

  expect_failures = [var.target_kms_key_arns]
}

run "target_key_without_subscriber" {
  command = plan

  variables {
    target_kms_key_arns = { a = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
  }

  expect_failures = [var.target_kms_key_arns]
}

run "target_key_with_role" {
  command = plan

  variables {
    role                = { arn = "arn:aws:iam::111122223333:role/mocked" }
    subscribers         = { a = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
    target_kms_key_arns = { a = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
  }

  expect_failures = [var.target_kms_key_arns]
}

run "role_wrong" {
  command = plan

  variables {
    role = { arn = "events" }
  }

  expect_failures = [var.role]
}

run "role_with_boundary" {
  command = plan

  variables {
    role                     = { arn = "arn:aws:iam::111122223333:role/mocked" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/b"
  }

  expect_failures = [var.role]
}

run "role_with_policies" {
  command = plan

  variables {
    role                = { arn = "arn:aws:iam::111122223333:role/mocked" }
    managed_policy_arns = ["arn:aws:iam::111122223333:policy/b"]
  }

  expect_failures = [var.role]
}

run "managed_policy_wrong" {
  command = plan

  variables {
    managed_policy_arns = ["x"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "boundary_wrong" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "logs_wrong_0" {
  command = plan

  variables {
    subscribers     = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" } }
    subscriber_logs = { level = "TRACE" }
  }

  expect_failures = [var.subscriber_logs]
}

run "logs_wrong_1" {
  command = plan

  variables {
    subscribers     = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" } }
    subscriber_logs = { include_payload = "ALL" }
  }

  expect_failures = [var.subscriber_logs]
}

run "logs_wrong_2" {
  command = plan

  variables {
    subscribers     = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" } }
    subscriber_logs = { disabled = ["x"] }
  }

  expect_failures = [var.subscriber_logs]
}

run "logs_wrong_3" {
  command = plan

  variables {
    subscribers     = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" } }
    subscriber_logs = { retention_in_days = 2 }
  }

  expect_failures = [var.subscriber_logs]
}

run "logs_without_subscriber" {
  command = plan

  variables {
    subscriber_logs = { create = true }
  }

  expect_failures = [var.subscriber_logs]
}

run "logs_name_too_long" {
  command = plan

  variables {
    subscribers     = { a23456789-123456789-123456789-1234567 = { target_arn = "arn:aws:sqs:us-east-1:111122223333:q" } }
    subscriber_logs = { create = true }
  }

  expect_failures = [var.subscriber_logs]
}

run "alarms_wrong_0" {
  command = plan

  variables {
    subscribers = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" } }
    alarms      = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_wrong_1" {
  command = plan

  variables {
    subscribers = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" } }
    alarms      = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_wrong_2" {
  command = plan

  variables {
    subscribers = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" } }
    alarms      = { thresholds = { billing_x = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_wrong_3" {
  command = plan

  variables {
    subscribers = { billing = { target_arn = "arn:aws:sqs:us-east-1:111122223333:billing" } }
    alarms      = { thresholds = { billing_dropped = -1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_existing_bus" {
  command = plan

  variables {
    existing_bus = { arn = "arn:aws:events:us-east-1:444455556666:event-busv2/platform-prod-orders/zyxwvutsrqponmlkjihgfedcb" }
    alarms       = { disabled = ["publish_failed"] }
  }

  expect_failures = [var.alarms]
}
