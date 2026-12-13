USE chargegrid;
CREATE USER IF NOT EXISTS 'chargegrid_app'@'localhost' IDENTIFIED BY 'ChangeMe_2026!';

GRANT SELECT  ON chargegrid.* TO 'chargegrid_app'@'localhost';
GRANT EXECUTE ON chargegrid.* TO 'chargegrid_app'@'localhost';   -- sp_start_session, sp_pay_payment, ...

-- master / profile tables: insert + update
GRANT INSERT, UPDATE ON chargegrid.customers           TO 'chargegrid_app'@'localhost';
GRANT INSERT, UPDATE ON chargegrid.vehicles            TO 'chargegrid_app'@'localhost';
GRANT INSERT, UPDATE ON chargegrid.payment_methods     TO 'chargegrid_app'@'localhost';
GRANT INSERT, UPDATE ON chargegrid.stations            TO 'chargegrid_app'@'localhost';
GRANT INSERT, UPDATE ON chargegrid.chargers            TO 'chargegrid_app'@'localhost';
GRANT INSERT, UPDATE ON chargegrid.technicians         TO 'chargegrid_app'@'localhost';
GRANT INSERT, UPDATE ON chargegrid.maintenance_tickets TO 'chargegrid_app'@'localhost';

-- DELETE only on parent tables, so deleting rows with history shows Error 1451
GRANT DELETE ON chargegrid.customers       TO 'chargegrid_app'@'localhost';
GRANT DELETE ON chargegrid.vehicles        TO 'chargegrid_app'@'localhost';
GRANT DELETE ON chargegrid.payment_methods TO 'chargegrid_app'@'localhost';
GRANT DELETE ON chargegrid.stations        TO 'chargegrid_app'@'localhost';
GRANT DELETE ON chargegrid.chargers        TO 'chargegrid_app'@'localhost';

-- moderation: only the status column of reviews
GRANT UPDATE (status) ON chargegrid.reviews TO 'chargegrid_app'@'localhost';

-- NOT granted: any INSERT/UPDATE/DELETE on charging_sessions, payments, reviews (insert), status_log.
-- They change only through the stored procedures and triggers, which run with the definer's rights.
FLUSH PRIVILEGES;
SHOW GRANTS FOR 'chargegrid_app'@'localhost';