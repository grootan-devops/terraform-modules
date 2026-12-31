locals {
  application = "shop"

  schedule = { expression = "cron(0 2 * * ? *)", timezone = "Europe/Berlin" }

  # The tables of silver and gold. The jobs and queries belong to them, so they are the same everywhere.
  tables = {
    orders = {
      namespace = "silver"
      schema = [
        { name = "order_id", type = "string" },
        { name = "day", type = "date" },
        { name = "total", type = "decimal(12,2)" },
      ]
    }
    sales = {
      namespace = "gold"
      schema = [
        { name = "day", type = "date" },
        { name = "total", type = "decimal(38,2)" },
      ]
    }
  }

  gold_queries = {
    sales = "INSERT INTO sales SELECT day, sum(total) AS total FROM \"{lake}\".silver.orders WHERE day = current_date - interval '1' day GROUP BY day"
  }
}
