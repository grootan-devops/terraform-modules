# The environments leave the paid choices out. This run turns them all on.
run "every_choice" {
  command   = apply
  state_key = "every_choice"

  variables {
    backup_services   = { Timestream = true, DSQL = null }
    application       = "gate"
    environment       = "prod"
    account_alias     = "every-choice"
    main_region       = true
    data_lake         = true
    uses              = ["ai", "containers", "inventory", "mail", "text-messages", "traces", "zone-shifts"]
    sms_monthly_limit = 1
    lake_admin_arns   = ["arn:aws:iam::111122223333:role/terraform"]
    lake_key_arns     = { lake = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
  }
}
