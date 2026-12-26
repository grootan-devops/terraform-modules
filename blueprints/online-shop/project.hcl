locals {
  application = "shop"

  # Off at the first apply. Turn them on in env.hcl later, each when it is ready: mail_ready when AWS has verified the domain and lets you
  # write to real addresses, connect_warehouse when the keys of the VPN are stored, and code_released when your pipeline has released your
  # code. The check tries them together.
  second_step = {
    mail_ready        = true
    connect_warehouse = true
    code_released     = true
  }

  timezone = "Europe/Berlin"

  # Anybody may make an account, as in every store. false: an administrator invites the customers.
  self_sign_up = true

  # What the app in Kubernetes listens to, and the path that answers 200 when it works.
  app_port    = 8080
  health_path = "/health"

  # Only these paths of the app take files and bodies above 8 KB, such as "/reviews". The web firewall blocks them everywhere else.
  upload_paths = []

  # Switches that the team turns in AppConfig while the app runs, without a release. All start turned off.
  switches = {
    assistant = "Show the assistant"
    returns   = "Customers start a return themselves"
  }

  # When AWS may test each week that the app lives without one zone, in UTC.
  zone_test_windows = ["Tue:09:00-Tue:15:00", "Thu:09:00-Thu:15:00"]

  # The other company network, with a program of its own for the stock. null for none.
  warehouse = {
    cidr_block  = "192.168.40.0/24"
    vpn_address = "203.0.113.40"
    domain_name = "warehouse.example.net"
    dns_servers = ["192.168.40.10", "192.168.40.11"]
    stock_url   = "https://erp.warehouse.example.net/stock"
  }

  # Port of the old label program on its server.
  label_port = 9100

  # When this server installs patches, in UTC.
  patch_schedule = "cron(0 2 ? * SUN *)"

  # The VPN for the team: its addresses, and the groups of the company login that may use it.
  team_cidr_block = "172.16.0.0/22"
  team_groups     = ["shop-engineers"]

  # SAML metadata of the VPN app in your company login, such as Entra ID or Okta. They are public. This is a placeholder: put yours here.
  company_login = <<-XML
    <EntityDescriptor xmlns="urn:oasis:names:tc:SAML:2.0:metadata" entityID="https://login.example.com/vpn">
      <IDPSSODescriptor protocolSupportEnumeration="urn:oasis:names:tc:SAML:2.0:protocol">
        <KeyDescriptor use="signing"><KeyInfo xmlns="http://www.w3.org/2000/09/xmldsig#"><X509Data>
          <X509Certificate>${join("", formatlist("PLACEHOLDER%03d", range(60)))}</X509Certificate>
        </X509Data></KeyInfo></KeyDescriptor>
        <SingleSignOnService Binding="urn:oasis:names:tc:SAML:2.0:bindings:HTTP-Redirect" Location="https://login.example.com/vpn"/>
      </IDPSSODescriptor>
    </EntityDescriptor>
  XML

  # Domains that nothing in the network may ask for, besides those that AWS finds by their behavior.
  blocked_domains = []

  database_engine_version = "17.7"

  # Longest run of a function in seconds.
  function_timeout = 60

  # The stock comes from the warehouse. purchasing_email in env.hcl hears about products with fewer pieces than this.
  stock_schedule  = "rate(1 hour)"
  low_stock_below = 5

  # Each supplier gets a login of its own for its price lists.
  suppliers = ["north-textiles"]

  # Days that a customer has to send a parcel back.
  return_days = 30

  # The export for the tax office, on the first day of each month.
  tax_schedule = "cron(0 4 1 * ? *)"

  # Finds similar products by the meaning of their text.
  embedding_model = "amazon.titan-embed-text-v2:0"

  # What the assistant is belongs to the code, so it is the same everywhere.
  system_prompt = "You help the customers of a store for outdoor gear. Answer questions about products only from the manuals, and say so when you do not find an answer. For questions about an order ask for its number and the postcode of the delivery."

  # The tables of silver and gold. The jobs and queries belong to them, so they are the same everywhere.
  tables = {
    orders = {
      namespace = "silver"
      schema = [
        { name = "order_id", type = "string" },
        { name = "customer_id", type = "string" },
        { name = "email", type = "string" },
        { name = "product_id", type = "string" },
        { name = "pieces", type = "int" },
        { name = "total", type = "decimal(12,2)" },
        { name = "day", type = "date" },
      ]
    }
    clicks = {
      namespace = "silver"
      schema = [
        { name = "session_id", type = "string" },
        { name = "product_id", type = "string" },
        { name = "day", type = "date" },
      ]
    }
    sales = {
      namespace = "gold"
      schema = [
        { name = "day", type = "date" },
        { name = "orders", type = "long" },
        { name = "total", type = "decimal(38,2)" },
      ]
    }
    best_sellers = {
      namespace = "gold"
      schema = [
        { name = "day", type = "date" },
        { name = "product_id", type = "string" },
        { name = "pieces", type = "long" },
        { name = "clicks", type = "long" },
      ]
    }
  }

  # The reports: when they are made, and the columns of the orders that analysts do not see.
  report_schedule  = "cron(0 2 * * ? *)"
  personal_columns = ["customer_id", "email"]

  # Each query fills one table of gold with the numbers of yesterday. A second run of the same day changes nothing.
  gold_queries = {
    sales        = <<-SQL
      MERGE INTO sales t
      USING (
        SELECT day, count(DISTINCT order_id) AS orders, sum(total) AS total
        FROM "{lake}".silver.orders WHERE day = current_date - interval '1' day GROUP BY day
      ) s ON t.day = s.day
      WHEN MATCHED THEN UPDATE SET orders = s.orders, total = s.total
      WHEN NOT MATCHED THEN INSERT (day, orders, total) VALUES (s.day, s.orders, s.total)
    SQL
    best_sellers = <<-SQL
      MERGE INTO best_sellers t
      USING (
        SELECT o.day, o.product_id, sum(o.pieces) AS pieces, coalesce(max(c.clicks), 0) AS clicks
        FROM "{lake}".silver.orders o
        LEFT JOIN (
          SELECT day, product_id, count(*) AS clicks FROM "{lake}".silver.clicks GROUP BY day, product_id
        ) c ON c.day = o.day AND c.product_id = o.product_id
        WHERE o.day = current_date - interval '1' day GROUP BY o.day, o.product_id
      ) s ON t.day = s.day AND t.product_id = s.product_id
      WHEN MATCHED THEN UPDATE SET pieces = s.pieces, clicks = s.clicks
      WHEN NOT MATCHED THEN INSERT (day, product_id, pieces, clicks) VALUES (s.day, s.product_id, s.pieces, s.clicks)
    SQL
  }
}
