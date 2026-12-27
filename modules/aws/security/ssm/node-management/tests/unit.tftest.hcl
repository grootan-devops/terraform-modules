variables {
  application = "shop"
  environment = "dev"
  name        = "servers"
}

mock_provider "aws" {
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

  mock_resource "aws_ssm_document" {
    defaults = { arn = "arn:aws:ssm:us-east-1:111122223333:document/mocked" }
  }

  mock_resource "aws_ssm_association" {
    defaults = { association_id = "11111111-2222-4333-8444-555555555555" }
  }

  mock_resource "aws_ssm_maintenance_window" {
    defaults = { id = "mw-0123456789abcdef0" }
  }

  mock_resource "aws_ssm_maintenance_window_target" {
    defaults = { id = "22222222-2222-4222-8222-222222222222" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }
}

run "nothing" {
  command = apply

  assert {
    condition     = length(aws_ssm_document.this) == 0 && length(aws_ssm_association.this) == 0 && length(aws_ssm_maintenance_window.this) == 0 && length(aws_ssm_resource_data_sync.this) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(module.window_role) == 0 && length(module.automation_role) == 0 && length(module.task_log_group) == 0
    error_message = "Without inputs there is nothing."
  }

  assert {
    condition     = length(output.document_names) == 0 && length(output.document_arns) == 0 && length(output.association_ids) == 0 && length(output.maintenance_window_ids) == 0 && length(output.role_arns) == 0 && output.node_policy_json == null
    error_message = "The outputs must be empty."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                = null
    encryption          = null
    kms_key_arn         = null
    documents           = null
    associations        = null
    maintenance_windows = null
    roles               = null
    task_logs           = null
    data_syncs          = null
    alerts              = null
  }

  assert {
    condition     = length(aws_ssm_document.this) == 0 && length(aws_ssm_association.this) == 0 && length(aws_ssm_maintenance_window.this) == 0 && length(aws_ssm_resource_data_sync.this) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(module.window_role) == 0 && length(module.automation_role) == 0 && length(module.task_log_group) == 0
    error_message = "null must be the same as not set."
  }
}

run "documents" {
  command   = apply
  state_key = "documents"

  variables {
    tags = { Team = "orders", Environment = "wrong" }
    documents = {
      hello = { content = "schemaVersion: '2.2'" }
      book  = { content = jsonencode({ schemaVersion = "0.3" }), type = "Automation", target_type = "/AWS::EC2::Instance", version_name = "one", public = true }
      sale  = { content = "BEGIN:VCALENDAR", type = "ChangeCalendar" }
    }
  }

  assert {
    condition     = aws_ssm_document.this["hello"].name == "shop-dev-servers-hello" && aws_ssm_document.this["hello"].document_type == "Command" && aws_ssm_document.this["hello"].document_format == "YAML" && aws_ssm_document.this["hello"].permissions == null && aws_ssm_document.this["hello"].target_type == null
    error_message = "A document must be a private Command document."
  }

  assert {
    condition     = aws_ssm_document.this["hello"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-servers-hello", ManagedBy = "Terraform", Team = "orders" })
    error_message = "The governance tags must win."
  }

  assert {
    condition     = aws_ssm_document.this["book"].document_type == "Automation" && aws_ssm_document.this["book"].document_format == "JSON" && aws_ssm_document.this["book"].target_type == "/AWS::EC2::Instance" && aws_ssm_document.this["book"].version_name == "one" && aws_ssm_document.this["book"].permissions == tomap({ type = "Share", account_ids = "All" })
    error_message = "Each field must reach the document, and public must share it with all."
  }

  assert {
    condition     = aws_ssm_document.this["sale"].document_format == "TEXT" && aws_ssm_document.this["sale"].document_type == "ChangeCalendar"
    error_message = "A calendar is text."
  }

  assert {
    condition     = output.document_names["hello"] == "shop-dev-servers-hello" && output.document_arns["hello"] == "arn:aws:ssm:us-east-1:111122223333:document/mocked"
    error_message = "The outputs must name the documents."
  }
}

run "documents_off" {
  command   = apply
  state_key = "documents"

  assert {
    condition     = length(aws_ssm_document.this) == 0
    error_message = "The documents go."
  }
}

run "associations" {
  command   = apply
  state_key = "associations"

  variables {
    documents = {
      hello = { content = "schemaVersion: '2.2'" }
      book  = { content = "schemaVersion: '0.3'", type = "Automation" }
      sale  = { content = "BEGIN:VCALENDAR", type = "ChangeCalendar" }
    }
    associations = {
      agent  = { document = "AWS-UpdateSSMAgent", targets = { all_nodes = true } }
      own    = { document = "hello", document_version = "3", parameters = { a = "b" }, targets = { node_ids = ["i-0123456789abcdef0", "mi-0123456789abcdef0"] }, schedule = "cron(0 2 ? * SUN *)", run_now = false, max_concurrency = "5", max_errors = "0", severity = "HIGH", calendars = ["sale", "arn:aws:ssm:us-east-1:111122223333:document/other"], output = { bucket_name = "files", prefix = "x", region = "eu-west-1", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
      group  = { document = "arn:aws:ssm:us-east-1:444455556666:document/shared", targets = { resource_group = "web" }, output = { bucket_name = "files" } }
      book   = { runbook = "book", parameters = { Who = "x" } }
      tagged = { runbook = "AWS-RestartEC2Instance", targets = { tags = { Role = ["batch", "web"], Team = ["a"] } }, target_parameter = "InstanceId", schedule = "rate(1 day)" }
    }
    roles = { automation = { statements = { Restart = { actions = ["ec2:RebootInstances"], resources = ["*"] } }, permissions_boundary_arn = "arn:aws:iam::111122223333:policy/limit", managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"] } }
  }

  assert {
    condition     = aws_ssm_association.this["agent"].association_name == "shop-dev-servers-agent" && aws_ssm_association.this["agent"].name == "AWS-UpdateSSMAgent" && aws_ssm_association.this["agent"].document_version == "$DEFAULT" && !aws_ssm_association.this["agent"].apply_only_at_cron_interval && aws_ssm_association.this["agent"].schedule_expression == null && aws_ssm_association.this["agent"].max_concurrency == "10%" && aws_ssm_association.this["agent"].max_errors == "10%" && aws_ssm_association.this["agent"].compliance_severity == "UNSPECIFIED" && aws_ssm_association.this["agent"].sync_compliance == "AUTO" && aws_ssm_association.this["agent"].calendar_names == null && length(aws_ssm_association.this["agent"].output_location) == 0 && aws_ssm_association.this["agent"].tags["Name"] == "shop-dev-servers-agent"
    error_message = "The defaults must run now, on a tenth of the nodes at a time."
  }

  assert {
    condition     = [for target in aws_ssm_association.this["agent"].targets : [target.key, target.values]] == [["InstanceIds", tolist(["*"])]] && [for target in aws_ssm_association.this["own"].targets : [target.key, target.values]] == [["InstanceIds", tolist(["i-0123456789abcdef0", "mi-0123456789abcdef0"])]] && [for target in aws_ssm_association.this["group"].targets : [target.key, target.values]] == [["resource-groups:Name", tolist(["web"])]] && [for target in aws_ssm_association.this["tagged"].targets : [target.key, target.values]] == [["tag:Role", tolist(["batch", "web"])], ["tag:Team", tolist(["a"])]]
    error_message = "Each kind of target must have the key of AWS."
  }

  assert {
    condition     = aws_ssm_association.this["own"].name == "shop-dev-servers-hello" && aws_ssm_association.this["own"].document_version == "3" && aws_ssm_association.this["own"].apply_only_at_cron_interval && aws_ssm_association.this["own"].schedule_expression == "cron(0 2 ? * SUN *)" && aws_ssm_association.this["own"].max_concurrency == "5" && aws_ssm_association.this["own"].max_errors == "0" && aws_ssm_association.this["own"].compliance_severity == "HIGH" && aws_ssm_association.this["own"].calendar_names == toset(["arn:aws:ssm:us-east-1:111122223333:document/mocked", "arn:aws:ssm:us-east-1:111122223333:document/other"]) && aws_ssm_association.this["own"].parameters == tomap({ a = "b" })
    error_message = "Each field must reach the association."
  }

  assert {
    condition     = aws_ssm_association.this["own"].output_location[0].s3_bucket_name == "files" && aws_ssm_association.this["own"].output_location[0].s3_key_prefix == "x" && aws_ssm_association.this["own"].output_location[0].s3_region == "eu-west-1"
    error_message = "The output must go to your bucket."
  }

  assert {
    condition     = aws_ssm_association.this["book"].name == "shop-dev-servers-book" && aws_ssm_association.this["book"].max_concurrency == null && aws_ssm_association.this["book"].max_errors == null && aws_ssm_association.this["book"].parameters == tomap({ AutomationAssumeRole = "arn:aws:iam::111122223333:role/mocked", Who = "x" })
    error_message = "A runbook gets the role, and no rate without targets."
  }

  assert {
    condition     = aws_ssm_association.this["tagged"].automation_target_parameter_name == "InstanceId" && aws_ssm_association.this["tagged"].name == "AWS-RestartEC2Instance"
    error_message = "A runbook with targets needs its parameter."
  }

  assert {
    condition     = length(module.window_role) == 0 && output.role_arns == tomap({ automation = "arn:aws:iam::111122223333:role/mocked" }) && output.association_ids["agent"] == "11111111-2222-4333-8444-555555555555"
    error_message = "Only the role of the runbooks exists."
  }

  assert {
    condition     = jsondecode(output.node_policy_json).Statement == [{ Sid = "WriteOutput", Effect = "Allow", Action = ["s3:PutObject"], Resource = ["arn:aws:s3:::files/*", "arn:aws:s3:::files/x*"] }, { Sid = "CheckBuckets", Effect = "Allow", Action = ["s3:GetEncryptionConfiguration"], Resource = ["arn:aws:s3:::files"] }, { Sid = "KeysOfOutput", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], Condition = { StringLike = { "kms:ViaService" = ["s3.*.amazonaws.com"] } } }]
    error_message = "The nodes need only the places of the output, and the keys of these buckets."
  }
}

run "associations_off" {
  command   = apply
  state_key = "associations"

  assert {
    condition     = length(aws_ssm_association.this) == 0 && length(module.automation_role) == 0
    error_message = "The associations and the role go."
  }
}

run "runbook_own_role" {
  command = apply

  variables {
    associations = { a = { runbook = "AWS-X" }, b = { runbook = "AWS-X", parameters = { AutomationAssumeRole = "arn:aws:iam::111122223333:role/special" } } }
    roles        = { automation = { role = { arn = "arn:aws:iam::111122223333:role/own" } } }
  }

  assert {
    condition     = length(module.automation_role) == 0 && aws_ssm_association.this["a"].parameters["AutomationAssumeRole"] == "arn:aws:iam::111122223333:role/own" && aws_ssm_association.this["b"].parameters["AutomationAssumeRole"] == "arn:aws:iam::111122223333:role/special" && output.role_arns["automation"] == "arn:aws:iam::111122223333:role/own"
    error_message = "Your own role must be used, and a parameter wins."
  }
}

run "runbook_role_by_parameter" {
  command = apply

  variables {
    associations = { b = { runbook = "AWS-X", parameters = { AutomationAssumeRole = "arn:aws:iam::111122223333:role/special" } } }
  }

  assert {
    condition     = length(module.automation_role) == 0 && aws_ssm_association.this["b"].parameters["AutomationAssumeRole"] == "arn:aws:iam::111122223333:role/special" && length(output.role_arns) == 0
    error_message = "The parameter of the runbook is enough."
  }
}

run "windows" {
  command   = apply
  state_key = "windows"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    documents   = { clean = { content = "schemaVersion: '2.2'" } }
    maintenance_windows = {
      main = {
        schedule       = "cron(0 22 ? * SAT#2 *)"
        timezone       = "Europe/Berlin"
        duration_hours = 4
        cutoff_hours   = 2
        offset_days    = 1
        start_date     = "2030-01-01T00:00:00Z"
        end_date       = "2031-01-01T00:00:00Z"
        description    = "Work"
        targets        = { tags = { Role = ["db"] } }
        tasks = {
          clean   = { document = "clean", parameters = { a = ["b", "c"] }, priority = 2, max_concurrency = "1", max_errors = "0", timeout_seconds = 60, cancel_at_cutoff = true, description = "Clean", output = { bucket_name = "files", prefix = "w" } }
          patch   = { document = "AWS-RunPatchBaseline", parameters = { Operation = ["Install"] } }
          restart = { runbook = "AWS-RestartEC2Instance", parameters = { InstanceId = ["{{RESOURCE_ID}}"] }, document_version = "2" }
          report  = { runbook = "AWS-Report", run_once = true, priority = 3 }
        }
      }
      group = { schedule = "rate(7 days)", enabled = false, targets = { resource_group = "web" }, tasks = { clean = { document = "AWS-RunShellScript" } } }
    }
    roles = {
      automation         = { statements = { Restart = { actions = ["ec2:RebootInstances"], resources = ["*"] } } }
      maintenance_window = { managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/limit" }
    }
    task_logs = { create = true, retention_in_days = 7 }
    alerts    = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }, off = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["window_failed"], enabled = false } }
  }

  assert {
    condition     = aws_ssm_maintenance_window.this["main"].name == "shop-dev-servers-main" && aws_ssm_maintenance_window.this["main"].schedule == "cron(0 22 ? * SAT#2 *)" && aws_ssm_maintenance_window.this["main"].schedule_timezone == "Europe/Berlin" && aws_ssm_maintenance_window.this["main"].schedule_offset == 1 && aws_ssm_maintenance_window.this["main"].duration == 4 && aws_ssm_maintenance_window.this["main"].cutoff == 2 && aws_ssm_maintenance_window.this["main"].start_date == "2030-01-01T00:00:00Z" && aws_ssm_maintenance_window.this["main"].end_date == "2031-01-01T00:00:00Z" && aws_ssm_maintenance_window.this["main"].description == "Work" && aws_ssm_maintenance_window.this["main"].enabled && !aws_ssm_maintenance_window.this["main"].allow_unassociated_targets
    error_message = "Each field must reach the window."
  }

  assert {
    condition     = !aws_ssm_maintenance_window.this["group"].enabled && aws_ssm_maintenance_window.this["group"].schedule_timezone == "Etc/UTC" && aws_ssm_maintenance_window.this["group"].duration == 3 && aws_ssm_maintenance_window.this["group"].cutoff == 1
    error_message = "The defaults are three hours in UTC."
  }

  assert {
    condition     = aws_ssm_maintenance_window_target.this["main"].resource_type == "INSTANCE" && aws_ssm_maintenance_window_target.this["main"].targets[0].key == "tag:Role" && aws_ssm_maintenance_window_target.this["group"].resource_type == "RESOURCE_GROUP" && aws_ssm_maintenance_window_target.this["group"].targets[0].key == "resource-groups:Name"
    error_message = "The targets must have the kind of AWS."
  }

  assert {
    condition     = aws_ssm_maintenance_window_task.this["main/clean"].task_type == "RUN_COMMAND" && aws_ssm_maintenance_window_task.this["main/clean"].task_arn == "shop-dev-servers-clean" && aws_ssm_maintenance_window_task.this["main/clean"].name == "shop-dev-servers-clean" && aws_ssm_maintenance_window_task.this["main/clean"].priority == 2 && aws_ssm_maintenance_window_task.this["main/clean"].max_concurrency == "1" && aws_ssm_maintenance_window_task.this["main/clean"].max_errors == "0" && aws_ssm_maintenance_window_task.this["main/clean"].cutoff_behavior == "CANCEL_TASK" && aws_ssm_maintenance_window_task.this["main/clean"].description == "Clean" && aws_ssm_maintenance_window_task.this["main/clean"].service_role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "Each field must reach the task."
  }

  assert {
    condition     = aws_ssm_maintenance_window_task.this["main/clean"].targets[0].key == "WindowTargetIds" && aws_ssm_maintenance_window_task.this["main/clean"].targets[0].values[0] == "22222222-2222-4222-8222-222222222222" && one(aws_ssm_maintenance_window_task.this["main/clean"].task_invocation_parameters[0].run_command_parameters[0].parameter).values == tolist(["b", "c"]) && aws_ssm_maintenance_window_task.this["main/clean"].task_invocation_parameters[0].run_command_parameters[0].timeout_seconds == 60 && aws_ssm_maintenance_window_task.this["main/clean"].task_invocation_parameters[0].run_command_parameters[0].output_s3_bucket == "files" && aws_ssm_maintenance_window_task.this["main/clean"].task_invocation_parameters[0].run_command_parameters[0].output_s3_key_prefix == "w" && aws_ssm_maintenance_window_task.this["main/clean"].task_invocation_parameters[0].run_command_parameters[0].cloudwatch_config[0].cloudwatch_log_group_name == "/aws/ssm/shop-dev-servers/tasks" && aws_ssm_maintenance_window_task.this["main/clean"].task_invocation_parameters[0].run_command_parameters[0].cloudwatch_config[0].cloudwatch_output_enabled
    error_message = "A document task must have its nodes, parameters and logs."
  }

  assert {
    condition     = aws_ssm_maintenance_window_task.this["main/restart"].task_type == "AUTOMATION" && { for parameter in aws_ssm_maintenance_window_task.this["main/restart"].task_invocation_parameters[0].automation_parameters[0].parameter : parameter.name => parameter.values } == { AutomationAssumeRole = tolist(["arn:aws:iam::111122223333:role/mocked"]), InstanceId = tolist(["{{RESOURCE_ID}}"]) } && aws_ssm_maintenance_window_task.this["main/restart"].task_invocation_parameters[0].automation_parameters[0].document_version == "2"
    error_message = "A runbook must get its role."
  }

  assert {
    condition     = aws_ssm_maintenance_window_task.this["main/report"].task_type == "AUTOMATION" && aws_ssm_maintenance_window_task.this["main/report"].task_arn == "AWS-Report" && length(aws_ssm_maintenance_window_task.this["main/report"].targets) == 0 && aws_ssm_maintenance_window_task.this["main/report"].cutoff_behavior == "CONTINUE_TASK" && length(aws_ssm_maintenance_window_task.this["main/restart"].targets) == 1
    error_message = "A runbook runs for each node, or one time."
  }

  assert {
    condition     = toset(keys(output.role_arns)) == toset(["automation", "maintenance_window"]) && output.maintenance_window_ids["main"] == "mw-0123456789abcdef0"
    error_message = "The outputs must name the window and the roles."
  }

  assert {
    condition     = { for sid, statement in local.window_statements : sid => jsonencode([statement.actions, statement.resources]) } == { for sid, statement in { RunDocuments = [["ssm:SendCommand"], ["arn:aws:ssm:us-east-1::document/AWS-RunShellScript", "arn:aws:ssm:us-east-1:111122223333:document/mocked", "arn:aws:ssm:us-east-1::document/AWS-RunPatchBaseline", "arn:aws:ec2:us-east-1:111122223333:instance/*", "arn:aws:ssm:us-east-1:111122223333:managed-instance/*"]], FollowCommands = [["ssm:CancelCommand", "ssm:DescribeInstanceInformation", "ssm:GetCommandInvocation", "ssm:ListCommandInvocations", "ssm:ListCommands"], ["*"]], StartRunbooks = [["ssm:StartAutomationExecution"], ["arn:aws:ssm:us-east-1::document/AWS-Report", "arn:aws:ssm:us-east-1::document/AWS-RestartEC2Instance", "arn:aws:ssm:us-east-1:111122223333:automation-execution/*"]], FollowRunbooks = [["ssm:GetAutomationExecution"], ["arn:aws:ssm:us-east-1:111122223333:automation-execution/*"]], PassAutomationRole = [["iam:PassRole"], ["arn:aws:iam::111122223333:role/mocked"]], FindNodes = [["tag:GetResources", "resource-groups:ListGroups"], ["*"]], ReadGroups = [["resource-groups:ListGroupResources"], ["arn:aws:resource-groups:us-east-1:111122223333:group/web"]] } : sid => jsonencode(statement) }
    error_message = "The role must have the rights for these tasks only."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["team"].event_pattern) == { source = ["aws.ssm"], "detail-type" = ["Maintenance Window Execution State-change Notification"], detail = { "window-id" = ["mw-0123456789abcdef0", "mw-0123456789abcdef0"], status = ["FAILED", "SKIPPED_OVERLAPPING", "TIMED_OUT"] } } && aws_cloudwatch_event_rule.alert["team"].name == "shop-dev-servers-node-management-team" && aws_cloudwatch_event_rule.alert["team"].event_bus_name == "default" && aws_cloudwatch_event_rule.alert["off"].state == "DISABLED"
    error_message = "The alert must watch only the windows of this module."
  }

  assert {
    condition     = aws_cloudwatch_event_target.alert["team"].arn == "arn:aws:sns:us-east-1:111122223333:alerts"
    error_message = "The message must go to your topic."
  }

  assert {
    condition     = jsondecode(output.node_policy_json).Statement[0] == { Sid = "WriteLogs", Effect = "Allow", Action = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"], Resource = ["arn:aws:logs:us-east-1:111122223333:log-group:mocked", "arn:aws:logs:us-east-1:111122223333:log-group:mocked:*"] } && jsondecode(output.node_policy_json).Statement[1].Action == ["logs:DescribeLogGroups"]
    error_message = "The nodes must be able to write the logs."
  }
}

run "windows_off" {
  command   = apply
  state_key = "windows"

  assert {
    condition     = length(aws_ssm_maintenance_window.this) == 0 && length(aws_ssm_maintenance_window_task.this) == 0 && length(module.window_role) == 0 && length(module.task_log_group) == 0 && length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "The windows, the role, the logs and the alerts go."
  }
}

run "window_minimal" {
  command = apply

  variables {
    maintenance_windows = { a = { schedule = "at(2030-01-31T22:00:00)", tasks = { a = { runbook = "AWS-X", parameters = { AutomationAssumeRole = ["arn:aws:iam::111122223333:role/special"] } } } } }
    roles               = { maintenance_window = { role = { arn = "arn:aws:iam::111122223333:role/own" } } }
  }

  assert {
    condition     = length(module.window_role) == 0 && aws_ssm_maintenance_window_task.this["a/a"].service_role_arn == "arn:aws:iam::111122223333:role/own" && length(aws_ssm_maintenance_window_target.this) == 0 && keys(local.window_statements) == ["FollowRunbooks", "StartRunbooks"] && one(aws_ssm_maintenance_window_task.this["a/a"].task_invocation_parameters[0].automation_parameters[0].parameter).name == "AutomationAssumeRole"
    error_message = "Your own role must be used, and a window can be without nodes."
  }
}

run "window_with_long_names" {
  command   = apply
  state_key = "long_window"

  variables {
    application         = "shop-with-a-long-name"
    name                = "servers-with-a-long-name-too-xx"
    maintenance_windows = { every-second-saturday-of-the-month-late-in-the-evening-xxx = { schedule = "rate(7 days)", targets = { node_ids = ["i-0123456789abcdef0"] }, tasks = { a = { document = "AWS-X" } } } }
  }

  assert {
    condition     = alltrue([for target in aws_ssm_maintenance_window_target.this : length(target.description) == 128])
    error_message = "The description must fit, because AWS takes at most 128 characters."
  }
}

run "alert_associations" {
  command = apply

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true } } }
    alerts       = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["team"].event_pattern) == { source = ["aws.ssm"], "detail-type" = ["EC2 State Manager Association State Change"], detail = { "association-id" = ["11111111-2222-4333-8444-555555555555"], status = ["Failed"] } }
    error_message = "The alert must watch only the associations of this module."
  }
}

run "data_syncs" {
  command   = apply
  state_key = "data"

  variables {
    data_syncs = { a = { bucket_name = "files" }, b = { bucket_name = "files", region = "eu-west-1", prefix = "x", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", share_with_organization = true } }
  }

  assert {
    condition     = aws_ssm_resource_data_sync.this["a"].name == "shop-dev-servers-a" && aws_ssm_resource_data_sync.this["a"].s3_destination[0].region == "us-east-1" && length(aws_ssm_resource_data_sync.this["a"].s3_destination[0].destination_data_sharing) == 0 && aws_ssm_resource_data_sync.this["a"].s3_destination[0].kms_key_arn == null && aws_ssm_resource_data_sync.this["b"].s3_destination[0].region == "eu-west-1" && aws_ssm_resource_data_sync.this["b"].s3_destination[0].prefix == "x" && aws_ssm_resource_data_sync.this["b"].s3_destination[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_ssm_resource_data_sync.this["b"].s3_destination[0].destination_data_sharing[0].destination_data_sharing_type == "Organization"
    error_message = "Each field must reach the sync, and by default the organization has no part in it."
  }
}

run "data_syncs_off" {
  command   = apply
  state_key = "data"

  assert {
    condition     = length(aws_ssm_resource_data_sync.this) == 0
    error_message = "The syncs go."
  }
}

run "china" {
  command = plan

  variables {
    kms_key_arn         = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    maintenance_windows = { a = { schedule = "rate(1 day)", targets = { node_ids = ["i-01234567"] }, tasks = { a = { document = "AWS-RunShellScript" } } } }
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
    condition     = contains(local.window_statements["RunDocuments"].resources, "arn:aws-cn:ssm:cn-north-1::document/AWS-RunShellScript")
    error_message = "ARNs must use the partition and Region of the provider."
  }
}

run "schedule_0" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true }, schedule = "rate(30 minutes)" } }
  }

  assert {
    condition     = aws_ssm_association.this["a"].schedule_expression == "rate(30 minutes)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_1" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true }, schedule = "rate(99 minutes)" } }
  }

  assert {
    condition     = aws_ssm_association.this["a"].schedule_expression == "rate(99 minutes)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_2" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true }, schedule = "rate(100 minutes)" } }
  }

  assert {
    condition     = aws_ssm_association.this["a"].schedule_expression == "rate(100 minutes)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_3" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true }, schedule = "rate(1 hour)" } }
  }

  assert {
    condition     = aws_ssm_association.this["a"].schedule_expression == "rate(1 hour)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_4" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true }, schedule = "rate(2 hours)" } }
  }

  assert {
    condition     = aws_ssm_association.this["a"].schedule_expression == "rate(2 hours)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_5" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true }, schedule = "rate(1 day)" } }
  }

  assert {
    condition     = aws_ssm_association.this["a"].schedule_expression == "rate(1 day)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_6" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true }, schedule = "rate(30 days)" } }
  }

  assert {
    condition     = aws_ssm_association.this["a"].schedule_expression == "rate(30 days)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_7" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true }, schedule = "cron(0/30 * * * ? *)" } }
  }

  assert {
    condition     = aws_ssm_association.this["a"].schedule_expression == "cron(0/30 * * * ? *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_8" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true }, schedule = "cron(0 */30 * * * ? *)" } }
  }

  assert {
    condition     = aws_ssm_association.this["a"].schedule_expression == "cron(0 */30 * * * ? *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_9" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true }, schedule = "cron(0 0/2 * * ? *)" } }
  }

  assert {
    condition     = aws_ssm_association.this["a"].schedule_expression == "cron(0 0/2 * * ? *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_10" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true }, schedule = "cron(15 13 ? * MON *)" } }
  }

  assert {
    condition     = aws_ssm_association.this["a"].schedule_expression == "cron(15 13 ? * MON *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_11" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true }, schedule = "cron(30 23 ? * TUE#3 *)" } }
  }

  assert {
    condition     = aws_ssm_association.this["a"].schedule_expression == "cron(30 23 ? * TUE#3 *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_12" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true }, schedule = "cron(0 0 ? * 3L *)" } }
  }

  assert {
    condition     = aws_ssm_association.this["a"].schedule_expression == "cron(0 0 ? * 3L *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_13" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true }, schedule = "cron(0 0 L * ? *)" } }
  }

  assert {
    condition     = aws_ssm_association.this["a"].schedule_expression == "cron(0 0 L * ? *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_14" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true }, schedule = "at(2030-01-31T22:00:00)" } }
  }

  assert {
    condition     = aws_ssm_association.this["a"].schedule_expression == "at(2030-01-31T22:00:00)"
    error_message = "A valid schedule must be accepted."
  }
}

run "window_schedule_0" {
  command = plan

  variables {
    maintenance_windows = { a = { schedule = "cron(0 9 ? JAN,MAR MON-FRI *)", duration_hours = 24, cutoff_hours = 23, targets = { node_ids = ["i-01234567"] }, tasks = { a = { document = "AWS-X" } } } }
  }

  assert {
    condition     = aws_ssm_maintenance_window.this["a"].schedule == "cron(0 9 ? JAN,MAR MON-FRI *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "window_schedule_1" {
  command = plan

  variables {
    maintenance_windows = { a = { schedule = "cron(0 0 9 ? * WED *)", duration_hours = 24, cutoff_hours = 23, targets = { node_ids = ["i-01234567"] }, tasks = { a = { document = "AWS-X" } } } }
  }

  assert {
    condition     = aws_ssm_maintenance_window.this["a"].schedule == "cron(0 0 9 ? * WED *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "window_schedule_2" {
  command = plan

  variables {
    maintenance_windows = { a = { schedule = "rate(1 minute)", duration_hours = 24, cutoff_hours = 23, targets = { node_ids = ["i-01234567"] }, tasks = { a = { document = "AWS-X" } } } }
  }

  assert {
    condition     = aws_ssm_maintenance_window.this["a"].schedule == "rate(1 minute)"
    error_message = "A valid schedule must be accepted."
  }
}

run "window_schedule_3" {
  command = plan

  variables {
    maintenance_windows = { a = { schedule = "rate(14 days)", duration_hours = 24, cutoff_hours = 23, targets = { node_ids = ["i-01234567"] }, tasks = { a = { document = "AWS-X" } } } }
  }

  assert {
    condition     = aws_ssm_maintenance_window.this["a"].schedule == "rate(14 days)"
    error_message = "A valid schedule must be accepted."
  }
}

run "window_schedule_4" {
  command = plan

  variables {
    maintenance_windows = { a = { schedule = "at(2030-01-31T22:00)", duration_hours = 24, cutoff_hours = 23, targets = { node_ids = ["i-01234567"] }, tasks = { a = { document = "AWS-X" } } } }
  }

  assert {
    condition     = aws_ssm_maintenance_window.this["a"].schedule == "at(2030-01-31T22:00)"
    error_message = "A valid schedule must be accepted."
  }
}

run "limits" {
  command = plan

  variables {
    application  = "aaaaaaaaaaaaaaaaaaaaaaaaa"
    name         = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
    tags         = { for number in range(46) : "key${number}" => "x" }
    documents    = { "dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd" = { content = "a: 1", target_type = "/xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx" } }
    associations = { "eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee" = { document = "AWS-X", targets = { tags = { for number in range(5) : "t${number}" => [for value in range(50) : "v${value}"] } }, max_concurrency = "100%", max_errors = "100%" } }
  }

  assert {
    condition     = length(aws_ssm_association.this) == 1 && length(aws_ssm_document.this) == 1
    error_message = "The highest accepted values must work."
  }
}

run "wrong_application_0" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "wrong_application_1" {
  command = plan

  variables {
    application = "-shop"
  }

  expect_failures = [var.application]
}

run "wrong_application_2" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "wrong_application_3" {
  command = plan

  variables {
    application = "aws-x"
  }

  expect_failures = [var.application]
}

run "wrong_application_4" {
  command = plan

  variables {
    application = "amazonx"
  }

  expect_failures = [var.application]
}

run "wrong_application_5" {
  command = plan

  variables {
    application = "amzn"
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name_0" {
  command = plan

  variables {
    name = "API"
  }

  expect_failures = [var.name]
}

run "wrong_name_1" {
  command = plan

  variables {
    name = "api-"
  }

  expect_failures = [var.name]
}

run "wrong_name_2" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "wrong_name_long" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "wrong_tags_many" {
  command = plan

  variables {
    tags = { for number in range(47) : "key${number}" => "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_key" {
  command = plan

  variables {
    tags = { "a#b" = "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_aws" {
  command = plan

  variables {
    tags = { "AWS:x" = "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "wrong_key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/shop"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_with_aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_missing" {
  command = plan

  variables {
    maintenance_windows = { a = { schedule = "rate(1 day)", targets = { node_ids = ["i-01234567"] }, tasks = { a = { document = "AWS-X" } } } }
    task_logs           = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_document_null" {
  command = plan

  variables {
    documents = { "a" = null }
  }

  expect_failures = [var.documents]
}

run "wrong_document_size" {
  command = plan

  variables {
    documents = { "a" = { content = "a: ${format("%065537d", 0)}" } }
  }

  expect_failures = [var.documents]
}

run "wrong_document_name" {
  command = plan

  variables {
    documents = { "a b" = { content = "a: 1" } }
  }

  expect_failures = [var.documents]
}

run "wrong_document_type" {
  command = plan

  variables {
    documents = { "a" = { content = "a: 1", type = "Package" } }
  }

  expect_failures = [var.documents]
}

run "wrong_document_content" {
  command = plan

  variables {
    documents = { "a" = { content = "text" } }
  }

  expect_failures = [var.documents]
}

run "wrong_document_calendar" {
  command = plan

  variables {
    documents = { "a" = { content = "a: 1", type = "ChangeCalendar" } }
  }

  expect_failures = [var.documents]
}

run "wrong_document_target_type" {
  command = plan

  variables {
    documents = { "a" = { content = "a: 1", target_type = "AWS::EC2::Instance" } }
  }

  expect_failures = [var.documents]
}

run "wrong_document_version_name" {
  command = plan

  variables {
    documents = { "a" = { content = "a: 1", version_name = "a" } }
  }

  expect_failures = [var.documents]
}

run "wrong_association_null" {
  command = plan

  variables {
    associations = { "a" = null }
  }

  expect_failures = [var.associations]
}

run "wrong_association_name" {
  command = plan

  variables {
    associations = { "a b" = { document = "AWS-X", targets = { all_nodes = true } } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_nothing" {
  command = plan

  variables {
    associations = { "a" = { targets = { all_nodes = true } } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_both" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", runbook = "AWS-Y", targets = { all_nodes = true } } }
    roles        = { automation = { role = { arn = "arn:aws:iam::111122223333:role/own" } } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_unknown_document" {
  command = plan

  variables {
    associations = { "a" = { document = "hello", targets = { all_nodes = true } } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_document_type" {
  command = plan

  variables {
    associations = { "a" = { document = "book", targets = { all_nodes = true } } }
    documents    = { book = { content = "a: 1", type = "Automation" } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_unknown_runbook" {
  command = plan

  variables {
    associations = { "a" = { runbook = "hello" } }
    roles        = { automation = { role = { arn = "arn:aws:iam::111122223333:role/own" } } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_runbook_type" {
  command = plan

  variables {
    associations = { "a" = { runbook = "hello" } }
    roles        = { automation = { role = { arn = "arn:aws:iam::111122223333:role/own" } } }
    documents    = { hello = { content = "a: 1" } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_version" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", document_version = "latest", targets = { all_nodes = true } } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_no_targets" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X" } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_two_targets" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true, resource_group = "a" } } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_empty_targets" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = {} } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_node_id" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { node_ids = ["server"] } } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_tags_many" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { tags = { for number in range(6) : "t${number}" => ["x"] } } } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_tag_empty" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { tags = { a = [] } } } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_target_parameter_missing" {
  command = plan

  variables {
    associations = { "a" = { runbook = "AWS-X", targets = { all_nodes = true } } }
    roles        = { automation = { role = { arn = "arn:aws:iam::111122223333:role/own" } } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_target_parameter" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, target_parameter = "InstanceId" } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_schedule_0" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, schedule = "rate(15 minutes)" } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_schedule_1" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, schedule = "rate(31 days)" } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_schedule_2" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, schedule = "rate(1 hours)" } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_schedule_3" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, schedule = "cron(0/5 * * * ? *)" } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_schedule_4" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, schedule = "cron(* * * * ? *)" } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_schedule_5" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, schedule = "cron(0 2 ? JAN SUN *)" } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_schedule_6" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, schedule = "cron(0 2 ? * MON-FRI *)" } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_schedule_7" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, schedule = "daily" } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_run_now" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, schedule = "rate(1 day)", run_now = false } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_run_never" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, run_now = false } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_concurrency" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, max_concurrency = "0" } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_errors" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, max_errors = "101%" } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_severity" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, severity = "INFORMATIONAL" } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_output_key" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, output = { bucket_name = "files", kms_key_arn = "alias/x" } } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_bucket" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, output = { bucket_name = "A" } } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_calendar" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, calendars = ["sale"] } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_no_calendar" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-X", targets = { all_nodes = true }, calendars = [] } }
  }

  expect_failures = [var.associations]
}

run "wrong_association_old" {
  command = plan

  variables {
    associations = { "a" = { document = "AWS-RunAnsiblePlaybook", targets = { all_nodes = true } } }
  }

  expect_failures = [var.associations]
}

run "wrong_window_null" {
  command = plan

  variables {
    maintenance_windows = { a = null }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_name" {
  command = plan

  variables {
    maintenance_windows = { "a b" = { schedule = "rate(1 day)", tasks = { "a" = { runbook = "AWS-X", parameters = { AutomationAssumeRole = ["arn:aws:iam::111122223333:role/special"] } } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_schedule" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "daily", tasks = { "a" = { runbook = "AWS-X", parameters = { AutomationAssumeRole = ["arn:aws:iam::111122223333:role/special"] } } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_duration" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", duration_hours = 25, tasks = { "a" = { runbook = "AWS-X", parameters = { AutomationAssumeRole = ["arn:aws:iam::111122223333:role/special"] } } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_cutoff" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", duration_hours = 2, cutoff_hours = 2, tasks = { "a" = { runbook = "AWS-X", parameters = { AutomationAssumeRole = ["arn:aws:iam::111122223333:role/special"] } } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_offset" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", offset_days = 1, tasks = { "a" = { runbook = "AWS-X", parameters = { AutomationAssumeRole = ["arn:aws:iam::111122223333:role/special"] } } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_date" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", start_date = "x", tasks = { "a" = { runbook = "AWS-X", parameters = { AutomationAssumeRole = ["arn:aws:iam::111122223333:role/special"] } } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_targets" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", targets = {}, tasks = { "a" = { runbook = "AWS-X", parameters = { AutomationAssumeRole = ["arn:aws:iam::111122223333:role/special"] } } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_node_id" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", targets = { node_ids = ["x"] }, tasks = { "a" = { runbook = "AWS-X", parameters = { AutomationAssumeRole = ["arn:aws:iam::111122223333:role/special"] } } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_description" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", description = format("%0129d", 0), tasks = { "a" = { runbook = "AWS-X", parameters = { AutomationAssumeRole = ["arn:aws:iam::111122223333:role/special"] } } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_name" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", tasks = { "a b" = { runbook = "AWS-X", parameters = { AutomationAssumeRole = ["arn:aws:iam::111122223333:role/special"] } } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_no_tasks" {
  command = plan

  variables {
    maintenance_windows = { a = { schedule = "rate(1 day)", tasks = {} } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_empty" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", tasks = { "a" = { priority = 1 } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_two" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", targets = { tags = { a = ["b"] } }, tasks = { "a" = { runbook = "AWS-Y", document = "AWS-X" } } } }
    roles               = { automation = { role = { arn = "arn:aws:iam::111122223333:role/own" } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_document" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", targets = { tags = { a = ["b"] } }, tasks = { "a" = { document = "hello" } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_runbook" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", tasks = { "a" = { runbook = "hello" } } } }
    roles               = { automation = { role = { arn = "arn:aws:iam::111122223333:role/own" } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_without_nodes" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", tasks = { "a" = { document = "AWS-X" } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_once" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", targets = { tags = { a = ["b"] } }, tasks = { "a" = { document = "AWS-X", run_once = true } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_node_parameter" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", targets = { tags = { a = ["b"] } }, tasks = { "a" = { runbook = "AWS-X" } } } }
    roles               = { automation = { role = { arn = "arn:aws:iam::111122223333:role/own" } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_output" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", tasks = { "a" = { runbook = "AWS-X", parameters = { AutomationAssumeRole = ["arn:aws:iam::111122223333:role/special"] }, output = { bucket_name = "files" } } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_priority" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", tasks = { "a" = { runbook = "AWS-X", parameters = { AutomationAssumeRole = ["arn:aws:iam::111122223333:role/special"] }, priority = 0 } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_timeout" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", targets = { tags = { a = ["b"] } }, tasks = { "a" = { document = "AWS-X", timeout_seconds = 29 } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_rate" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", targets = { tags = { a = ["b"] } }, tasks = { "a" = { document = "AWS-X", max_errors = "x" } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_version" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", targets = { tags = { a = ["b"] } }, tasks = { "a" = { document = "AWS-X", document_version = "x" } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_bucket" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", targets = { tags = { a = ["b"] } }, tasks = { "a" = { document = "AWS-X", output = { bucket_name = "A" } } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_output_key" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", targets = { tags = { a = ["b"] } }, tasks = { "a" = { document = "AWS-X", output = { bucket_name = "files", kms_key_arn = "alias/x" } } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_window_task_old" {
  command = plan

  variables {
    maintenance_windows = { "a" = { schedule = "rate(1 day)", targets = { tags = { a = ["b"] } }, tasks = { "a" = { document = "AWS-ApplyPatchBaseline" } } } }
  }

  expect_failures = [var.maintenance_windows]
}

run "wrong_role_arn" {
  command = plan

  variables {
    roles = { maintenance_window = { role = { arn = "own" } } }
  }

  expect_failures = [var.roles]
}

run "wrong_role_extended" {
  command = plan

  variables {
    roles = { maintenance_window = { role = { arn = "arn:aws:iam::111122223333:role/own" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"] } }
  }

  expect_failures = [var.roles]
}

run "wrong_role_automation_extended" {
  command = plan

  variables {
    roles = { automation = { role = { arn = "arn:aws:iam::111122223333:role/own" }, statements = { A = { actions = ["ec2:RebootInstances"], resources = ["*"] } } } }
  }

  expect_failures = [var.roles]
}

run "wrong_role_missing" {
  command = plan

  variables {
    associations = { a = { runbook = "AWS-X" } }
  }

  expect_failures = [var.roles]
}

run "wrong_role_missing_window" {
  command = plan

  variables {
    maintenance_windows = { a = { schedule = "rate(1 day)", tasks = { a = { runbook = "AWS-X" } } } }
  }

  expect_failures = [var.roles]
}

run "wrong_task_logs_days" {
  command = plan

  variables {
    task_logs = { retention_in_days = 2 }
  }

  expect_failures = [var.task_logs]
}

run "wrong_task_logs_alone" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    task_logs   = { create = true }
  }

  expect_failures = [var.task_logs]
}

run "wrong_sync_null" {
  command = plan

  variables {
    data_syncs = { "a" = null }
  }

  expect_failures = [var.data_syncs]
}

run "wrong_sync_name" {
  command = plan

  variables {
    data_syncs = { "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" = { bucket_name = "files" } }
  }

  expect_failures = [var.data_syncs]
}

run "wrong_sync_bucket" {
  command = plan

  variables {
    data_syncs = { "a" = { bucket_name = "A" } }
  }

  expect_failures = [var.data_syncs]
}

run "wrong_sync_region" {
  command = plan

  variables {
    data_syncs = { "a" = { bucket_name = "files", region = "x" } }
  }

  expect_failures = [var.data_syncs]
}

run "wrong_sync_key" {
  command = plan

  variables {
    data_syncs = { "a" = { bucket_name = "files", kms_key_arn = "alias/x" } }
  }

  expect_failures = [var.data_syncs]
}

run "wrong_alert_null" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true } } }
    alerts       = { a = null }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_label" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true } } }
    alerts       = { Team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_fifo" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true } } }
    alerts       = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_event" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true } } }
    alerts       = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_no_events" {
  command = plan

  variables {
    associations = { a = { document = "AWS-X", targets = { all_nodes = true } } }
    alerts       = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = [] } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_nothing" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [aws_cloudwatch_event_rule.alert]
}
