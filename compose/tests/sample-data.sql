-- More sample data for the MCP test database `mcpsampledb` (see compose/tests/mcp-proto.py).
-- All names, emails and numbers are made up. Safe to run again: tables use IF NOT EXISTS, rows use fixed ids and ON CONFLICT DO NOTHING.
-- Run as the database superuser; SET ROLE makes the tables belong to `mcpsample`, the role the Minimal project connects as.
SET ROLE mcpsample;

CREATE TABLE IF NOT EXISTS public.departments (
  id serial PRIMARY KEY, name text NOT NULL UNIQUE, location text NOT NULL);
INSERT INTO public.departments (id, name, location) VALUES
  (1, 'Engineering', 'Bengaluru'), (2, 'Sales', 'Mumbai'), (3, 'Support', 'Chennai'), (4, 'Finance', 'Delhi')
  ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.customers (
  id serial PRIMARY KEY, name text NOT NULL, email text NOT NULL, city text NOT NULL, country text NOT NULL,
  tier text NOT NULL CHECK (tier IN ('bronze', 'silver', 'gold')), signup_date date NOT NULL);
INSERT INTO public.customers (id, name, email, city, country, tier, signup_date) VALUES
  (1, 'Acme Retail',     'buyer@acme-retail.example',   'Pune',      'IN', 'gold',   '2025-01-15'),
  (2, 'Blue Harbor Co',  'ops@blueharbor.example',      'Kochi',     'IN', 'silver', '2025-03-02'),
  (3, 'Cedar Foods',     'hello@cedarfoods.example',    'Mumbai',    'IN', 'bronze', '2025-04-21'),
  (4, 'Delta Logistics', 'accounts@deltalog.example',   'Chennai',   'IN', 'gold',   '2025-05-09'),
  (5, 'Evergreen Labs',  'lab@evergreen.example',       'Singapore', 'SG', 'silver', '2025-06-30'),
  (6, 'Fjord Outdoors',  'sales@fjord.example',         'Oslo',      'NO', 'bronze', '2025-07-18'),
  (7, 'Garnet Studio',   'studio@garnet.example',       'Dubai',     'AE', 'silver', '2025-08-04'),
  (8, 'Harbor Light',    'info@harborlight.example',    'Colombo',   'LK', 'bronze', '2025-09-12')
  ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.products (
  id serial PRIMARY KEY, sku text NOT NULL UNIQUE, name text NOT NULL, category text NOT NULL,
  price numeric(10,2) NOT NULL, stock integer NOT NULL);
INSERT INTO public.products (id, sku, name, category, price, stock) VALUES
  (1, 'KB-100', 'Mechanical keyboard', 'accessories', 89.00,  120),
  (2, 'MS-200', 'Wireless mouse',      'accessories', 29.50,  300),
  (3, 'MN-270', '27 inch monitor',     'displays',    249.00,  45),
  (4, 'MN-320', '32 inch monitor',     'displays',    379.00,  18),
  (5, 'DK-010', 'USB-C dock',          'accessories', 119.00,  60),
  (6, 'WC-720', 'HD webcam',           'video',       59.90,   90),
  (7, 'HS-500', 'Noise-cancelling headset', 'audio',  149.00,  75),
  (8, 'CH-900', 'Ergonomic chair',     'furniture',   329.00,  12)
  ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.orders (
  id serial PRIMARY KEY, customer_id integer NOT NULL REFERENCES public.customers (id),
  order_date date NOT NULL, status text NOT NULL CHECK (status IN ('placed', 'shipped', 'delivered', 'cancelled')),
  total numeric(12,2) NOT NULL DEFAULT 0);
INSERT INTO public.orders (id, customer_id, order_date, status) VALUES
  (1, 1, '2025-10-02', 'delivered'), (2, 1, '2025-10-20', 'delivered'), (3, 2, '2025-10-05', 'delivered'),
  (4, 3, '2025-10-11', 'cancelled'), (5, 4, '2025-10-14', 'shipped'),   (6, 4, '2025-10-28', 'placed'),
  (7, 5, '2025-10-17', 'delivered'), (8, 6, '2025-10-22', 'shipped'),   (9, 7, '2025-10-25', 'placed'),
  (10, 8, '2025-10-30', 'placed')
  ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.order_items (
  id serial PRIMARY KEY, order_id integer NOT NULL REFERENCES public.orders (id),
  product_id integer NOT NULL REFERENCES public.products (id), quantity integer NOT NULL CHECK (quantity > 0),
  unit_price numeric(10,2) NOT NULL);
INSERT INTO public.order_items (id, order_id, product_id, quantity, unit_price) VALUES
  (1, 1, 3, 2, 249.00), (2, 1, 1, 2, 89.00),  (3, 2, 5, 1, 119.00), (4, 3, 2, 10, 29.50),
  (5, 3, 6, 4, 59.90),  (6, 4, 8, 1, 329.00), (7, 5, 4, 3, 379.00), (8, 5, 5, 3, 119.00),
  (9, 6, 7, 5, 149.00), (10, 7, 3, 1, 249.00), (11, 7, 1, 1, 89.00), (12, 8, 8, 2, 329.00),
  (13, 9, 2, 6, 29.50), (14, 9, 6, 2, 59.90), (15, 10, 7, 1, 149.00), (16, 10, 2, 2, 29.50)
  ON CONFLICT (id) DO NOTHING;

-- order totals are derived from the items, so the numbers agree
UPDATE public.orders o SET total = (SELECT COALESCE(SUM(i.quantity * i.unit_price), 0) FROM public.order_items i WHERE i.order_id = o.id);

-- keep the serial counters ahead of the fixed ids
SELECT setval(pg_get_serial_sequence('public.departments', 'id'), (SELECT max(id) FROM public.departments));
SELECT setval(pg_get_serial_sequence('public.customers', 'id'), (SELECT max(id) FROM public.customers));
SELECT setval(pg_get_serial_sequence('public.products', 'id'), (SELECT max(id) FROM public.products));
SELECT setval(pg_get_serial_sequence('public.orders', 'id'), (SELECT max(id) FROM public.orders));
SELECT setval(pg_get_serial_sequence('public.order_items', 'id'), (SELECT max(id) FROM public.order_items));
