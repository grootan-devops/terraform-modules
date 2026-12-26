# The environments leave the paid choices out. This run turns them all on.
run "every_choice" {
  command   = apply
  state_key = "every_choice"

  variables {
    application          = "gate"
    environment          = "prod"
    security_email       = "security@example.com"
    main_region          = true
    watch                = ["cloudtrail", "config", "detective", "guardduty", "inspector", "macie", "security-hub"]
    checked_services     = ["iam"]
    record_changes_every = "change"
    history_days         = 365
  }
}
