locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  settings = {
    for name, value in {
      containerInsights               = var.container_insights == null ? null : { off = "disabled", basic = "enabled", enhanced = "enhanced" }[var.container_insights]
      fargateTaskRetirementWaitPeriod = var.fargate_update_wait_days == null ? null : tostring(var.fargate_update_wait_days)
      fargateEventWindows             = var.fargate_update_windows == null ? null : "enabled"
      fargateFIPSMode                 = var.fargate_fips == null ? null : var.fargate_fips ? "enabled" : "disabled"
      dualStackIPv6                   = var.ipv6_addresses == null ? null : var.ipv6_addresses ? "enabled" : "disabled"
      awsvpcTrunking                  = var.more_tasks_per_server == null ? null : var.more_tasks_per_server ? "enabled" : "disabled"
      defaultLogDriverMode            = var.default_log_mode
    } : name => value if value != null
  }
}
