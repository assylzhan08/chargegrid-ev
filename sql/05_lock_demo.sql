-- ======================= TAB A =======================
USE chargegrid;
SET @ch := 5, @veh := 1;                  -- vehicle 1 (CCS2) on charger 5 (CCS2 ultra-fast)
START TRANSACTION;
SELECT status FROM chargers WHERE charger_id = @ch FOR UPDATE;      -- Tab A now owns the row lock
INSERT INTO charging_sessions (vehicle_id, charger_id, tariff_id, start_time, meter_start_kwh, status)
SELECT @veh, @ch, t.tariff_id, NOW(), 2000.000, 'Active'
FROM tariffs t JOIN chargers c ON c.charging_type_id = t.charging_type_id
WHERE c.charger_id = @ch AND HOUR(NOW()) >= t.start_hour AND HOUR(NOW()) < t.end_hour
  AND CURDATE() >= t.valid_from AND (t.valid_to IS NULL OR CURDATE() <= t.valid_to);
UPDATE chargers SET status = 'InUse' WHERE charger_id = @ch;
-- >>> now switch to Tab B and run its CALL. Wait about 15 seconds, then run:
COMMIT;

-- ======================= TAB B =======================
USE chargegrid;
CALL sp_start_session(2, 5, 2000.000, @sid);   -- vehicle 2 (CCS2): BLOCKS until Tab A commits
-- after A's COMMIT: ERROR 1644: BR-01: charger is not Available

-- ======================= CLEAN UP (any tab, afterwards) =======================
-- Stop the demo session so the charger is Available again:
-- CALL sp_stop_session((SELECT MAX(session_id) FROM charging_sessions), 2010.000);