# Adopted, not created: the proxy owns its default target group, and destroy is a no-op.
resource "aws_db_proxy_default_target_group" "this" {
  db_proxy_name = aws_db_proxy.this.name

  connection_pool_config {
    connection_borrow_timeout    = var.connection.connection_borrow_timeout
    max_connections_percent      = var.connection.max_connections_percent
    max_idle_connections_percent = local.max_idle_connections_percent
    init_query                   = var.connection.init_query
  }

  lifecycle {
    replace_triggered_by = [aws_db_proxy.this.id]
  }
}
