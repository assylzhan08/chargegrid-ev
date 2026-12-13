USE chargegrid;
SELECT 'tables (expect 16)'              AS check_name, COUNT(*) AS value FROM information_schema.tables
  WHERE table_schema='chargegrid' AND table_type='BASE TABLE'
UNION ALL SELECT 'foreign keys (17)',      COUNT(*) FROM information_schema.referential_constraints WHERE constraint_schema='chargegrid'
UNION ALL SELECT 'CHECK constraints (27)', COUNT(*) FROM information_schema.table_constraints WHERE constraint_schema='chargegrid' AND constraint_type='CHECK'
UNION ALL SELECT 'views (9)',              COUNT(*) FROM information_schema.views WHERE table_schema='chargegrid'
UNION ALL SELECT 'triggers (28)',          COUNT(*) FROM information_schema.triggers WHERE trigger_schema='chargegrid'
UNION ALL SELECT 'procedures (9)',         COUNT(*) FROM information_schema.routines WHERE routine_schema='chargegrid' AND routine_type='PROCEDURE'
UNION ALL SELECT 'generated columns (3)',  COUNT(*) FROM information_schema.columns WHERE table_schema='chargegrid' AND extra LIKE '%VIRTUAL GENERATED%'
UNION ALL SELECT 'customers (12)',         COUNT(*) FROM customers
UNION ALL SELECT 'vehicles (14)',          COUNT(*) FROM vehicles
UNION ALL SELECT 'chargers (20)',          COUNT(*) FROM chargers
UNION ALL SELECT 'sessions (45)',          COUNT(*) FROM charging_sessions
UNION ALL SELECT 'payments (45)',          COUNT(*) FROM payments
UNION ALL SELECT 'reviews (25)',           COUNT(*) FROM reviews
UNION ALL SELECT 'tickets (10)',           COUNT(*) FROM maintenance_tickets
UNION ALL SELECT 'Emre unpaid (3)',        unpaid_count FROM v_unpaid_by_customer WHERE customer_id = 8
UNION ALL SELECT 'low-rated chargers (1)', COUNT(*) FROM v_low_rated_chargers
UNION ALL SELECT 'SLA breaches (>=1)',     COUNT(*) FROM v_sla_breaches;

-- every FK and its referential action (RESTRICT except the 2 compatibility FKs)
SELECT table_name, constraint_name, referenced_table_name, update_rule, delete_rule
FROM information_schema.referential_constraints
WHERE constraint_schema='chargegrid' ORDER BY table_name, constraint_name;

-- the 3 generated columns
SELECT table_name, column_name, generation_expression
FROM information_schema.columns
WHERE table_schema='chargegrid' AND extra LIKE '%VIRTUAL GENERATED%';