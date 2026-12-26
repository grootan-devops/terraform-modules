-- Run it once in the query editor of RDS, as the main user, in the database shop.
CREATE TABLE IF NOT EXISTS orders (
  id          text PRIMARY KEY,
  customer_id text NOT NULL,
  email       text NOT NULL,
  postcode    text NOT NULL,
  lines       jsonb NOT NULL,
  total       numeric(12, 2) NOT NULL,
  state       text NOT NULL DEFAULT 'placed',
  day         date NOT NULL DEFAULT current_date
);
CREATE INDEX IF NOT EXISTS orders_of_customer ON orders (customer_id, day DESC);

-- The shop, the functions and the export log in as this user with IAM. There is no password.
CREATE USER shop;
GRANT rds_iam TO shop;
GRANT SELECT, INSERT, UPDATE ON orders TO shop;
