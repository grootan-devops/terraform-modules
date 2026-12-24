resource "aws_arczonalshift_autoshift_observer_notification_status" "this" {
  count = var.autoshift_notifications == null ? 0 : 1

  status = var.autoshift_notifications ? "ENABLED" : "DISABLED"
}

resource "aws_fis_safety_lever_state" "this" {
  count = var.safety_lever == null ? 0 : 1

  state {
    status = var.safety_lever.stop_all ? "engaged" : "disengaged"
    reason = var.safety_lever.reason
  }

  lifecycle {
    postcondition {
      condition     = self.state[0].status == (var.safety_lever.stop_all ? "engaged" : "disengaged")
      error_message = "${local.rendered_name}: the safety lever is not where safety_lever wants it. Look at it in the console of FIS before you start a failure test."
    }
  }
}
