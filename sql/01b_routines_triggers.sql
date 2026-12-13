USE chargegrid;
DELIMITER $$

-- ======================= PROCEDURES =======================
CREATE PROCEDURE sp_next_invoice_no(OUT p_no VARCHAR(20))
BEGIN
  UPDATE document_sequences SET last_no = last_no + 1 WHERE doc_type = 'INVOICE';
  SELECT CONCAT(prefix, YEAR(CURDATE()), '-', LPAD(last_no, 6, '0')) INTO p_no
  FROM document_sequences WHERE doc_type = 'INVOICE';
END$$

CREATE PROCEDURE sp_chk_pm_limit(IN p_customer_id INT)
BEGIN
  DECLARE v_lock INT;
  DECLARE v_cnt INT;
  SELECT customer_id INTO v_lock FROM customers WHERE customer_id = p_customer_id FOR UPDATE;
  SELECT COUNT(*) INTO v_cnt FROM payment_methods WHERE customer_id = p_customer_id AND is_active = 1;
  IF v_cnt >= 3 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-14: a customer may hold at most 3 active payment methods';
  END IF;
END$$

CREATE PROCEDURE sp_chk_charger(IN p_type SMALLINT, IN p_conn SMALLINT, IN p_power DECIMAL(5,1))
BEGIN
  DECLARE v_min DECIMAL(5,1);
  DECLARE v_max DECIMAL(5,1);
  DECLARE v_cur_type VARCHAR(2);
  DECLARE v_cur_conn VARCHAR(2);
  SELECT min_power_kw, max_power_kw, current_type INTO v_min, v_max, v_cur_type
  FROM charging_types WHERE charging_type_id = p_type;
  SELECT current_type INTO v_cur_conn FROM connector_types WHERE connector_type_id = p_conn;
  IF v_min IS NULL OR v_cur_conn IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-13: unknown charging type or connector type';
  END IF;
  IF p_power < v_min OR p_power > v_max THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-13: power_kw is outside the range of the charging type';
  END IF;
  IF v_cur_type <> v_cur_conn THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-13: connector current (AC/DC) does not match the charging type';
  END IF;
END$$

CREATE PROCEDURE sp_chk_ctype_overlap(IN p_id SMALLINT, IN p_min DECIMAL(5,1), IN p_max DECIMAL(5,1))
BEGIN
  IF EXISTS (SELECT 1 FROM charging_types WHERE charging_type_id <> p_id AND p_min <= max_power_kw AND p_max >= min_power_kw) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-13: power ranges of charging types must not overlap';
  END IF;
END$$

CREATE PROCEDURE sp_chk_tariff_overlap(IN p_id INT, IN p_type SMALLINT, IN p_start TINYINT, IN p_end TINYINT, IN p_from DATE, IN p_to DATE)
BEGIN
  IF EXISTS (SELECT 1 FROM tariffs t
             WHERE t.charging_type_id = p_type AND t.tariff_id <> p_id
               AND p_start < t.end_hour AND p_end > t.start_hour
               AND p_from <= IFNULL(t.valid_to, '9999-12-31')
               AND IFNULL(p_to, '9999-12-31') >= t.valid_from) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-05: overlapping tariff window for this charging type';
  END IF;
END$$

CREATE PROCEDURE sp_start_session(IN p_vehicle_id INT, IN p_charger_id INT, IN p_meter_start DECIMAL(9,3), OUT p_session_id BIGINT)
BEGIN
  DECLARE v_cust INT;
  DECLARE v_lock INT;
  DECLARE v_station INT;
  DECLARE v_cap DECIMAL(7,1);
  DECLARE v_status VARCHAR(20);
  DECLARE v_power DECIMAL(5,1);
  DECLARE v_type SMALLINT;
  DECLARE v_load DECIMAL(9,1);
  DECLARE v_tariff INT;
  DECLARE v_now DATETIME;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;
  SELECT customer_id INTO v_cust FROM vehicles WHERE vehicle_id = p_vehicle_id;
  SELECT station_id INTO v_station FROM chargers WHERE charger_id = p_charger_id;
  IF v_cust IS NULL OR v_station IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Vehicle or charger not found';
  END IF;
  -- fixed lock order: customer -> station -> charger
  SELECT customer_id INTO v_lock FROM customers WHERE customer_id = v_cust FOR UPDATE;
  SELECT max_capacity_kw INTO v_cap FROM stations WHERE station_id = v_station FOR UPDATE;
  SELECT status, power_kw, charging_type_id INTO v_status, v_power, v_type
    FROM chargers WHERE charger_id = p_charger_id FOR UPDATE;
  IF v_status <> 'Available' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-01: charger is not Available';
  END IF;
  SELECT COALESCE(SUM(power_kw), 0) INTO v_load FROM chargers WHERE station_id = v_station AND status = 'InUse';
  IF v_load + v_power > v_cap THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-07: station power capacity would be exceeded';
  END IF;
  SET v_now = NOW();
  SELECT tariff_id INTO v_tariff FROM tariffs
   WHERE charging_type_id = v_type AND HOUR(v_now) >= start_hour AND HOUR(v_now) < end_hour
     AND DATE(v_now) >= valid_from AND (valid_to IS NULL OR DATE(v_now) <= valid_to) LIMIT 1;
  IF v_tariff IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-05: no valid tariff for this charging type and hour';
  END IF;
  INSERT INTO charging_sessions (vehicle_id, charger_id, tariff_id, start_time, meter_start_kwh, status)
  VALUES (p_vehicle_id, p_charger_id, v_tariff, v_now, p_meter_start, 'Active');
  SET p_session_id = LAST_INSERT_ID();
  UPDATE chargers SET status = 'InUse' WHERE charger_id = p_charger_id;
  COMMIT;
END$$

CREATE PROCEDURE sp_stop_session(IN p_session_id BIGINT, IN p_meter_end DECIMAL(9,3))
BEGIN
  DECLARE v_status VARCHAR(20);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;
  START TRANSACTION;
  SELECT status INTO v_status FROM charging_sessions WHERE session_id = p_session_id FOR UPDATE;
  IF v_status IS NULL OR v_status <> 'Active' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Session not found or not Active';
  END IF;
  UPDATE charging_sessions
     SET status = 'Completed', meter_end_kwh = p_meter_end,
         end_time = GREATEST(NOW(), DATE_ADD(start_time, INTERVAL 1 SECOND))
   WHERE session_id = p_session_id;
  COMMIT;
END$$

CREATE PROCEDURE sp_pay_payment(IN p_payment_id INT, IN p_method_id INT)
BEGIN
  DECLARE v_status VARCHAR(10);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;
  START TRANSACTION;
  SELECT status INTO v_status FROM payments WHERE payment_id = p_payment_id FOR UPDATE;
  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment not found';
  END IF;
  IF v_status = 'Paid' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-15: payment already completed (duplicate request rejected)';
  END IF;
  UPDATE payments SET payment_method_id = p_method_id, status = 'Paid', paid_at = NOW() WHERE payment_id = p_payment_id;
  COMMIT;
END$$

CREATE PROCEDURE sp_submit_review(IN p_customer_id INT, IN p_session_id BIGINT, IN p_rating SMALLINT, IN p_comment VARCHAR(500))
BEGIN
  DECLARE v_owner INT;
  SELECT v.customer_id INTO v_owner
    FROM charging_sessions s JOIN vehicles v ON v.vehicle_id = s.vehicle_id
   WHERE s.session_id = p_session_id;
  IF v_owner IS NULL OR v_owner <> p_customer_id THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-16: only the owner of the session may review it';
  END IF;
  INSERT INTO reviews (session_id, rating, comment) VALUES (p_session_id, p_rating, NULLIF(TRIM(p_comment), ''));
END$$

-- ======================= TRIGGERS =======================
-- payment_methods (BR-14)
CREATE TRIGGER trg_pm_bi BEFORE INSERT ON payment_methods FOR EACH ROW
BEGIN
  IF NEW.is_active = 1 THEN CALL sp_chk_pm_limit(NEW.customer_id); END IF;
END$$
CREATE TRIGGER trg_pm_bu BEFORE UPDATE ON payment_methods FOR EACH ROW
BEGIN
  IF NEW.is_active = 1 AND OLD.is_active = 0 THEN CALL sp_chk_pm_limit(NEW.customer_id); END IF;
END$$

-- charging_types overlap (BR-13)
CREATE TRIGGER trg_ctype_bi BEFORE INSERT ON charging_types FOR EACH ROW
BEGIN
  CALL sp_chk_ctype_overlap(IFNULL(NEW.charging_type_id, 0), NEW.min_power_kw, NEW.max_power_kw);
END$$
CREATE TRIGGER trg_ctype_bu BEFORE UPDATE ON charging_types FOR EACH ROW
BEGIN
  CALL sp_chk_ctype_overlap(NEW.charging_type_id, NEW.min_power_kw, NEW.max_power_kw);
END$$

-- chargers (BR-13) + status audit (BR-22)
CREATE TRIGGER trg_ch_bi BEFORE INSERT ON chargers FOR EACH ROW
BEGIN
  CALL sp_chk_charger(NEW.charging_type_id, NEW.connector_type_id, NEW.power_kw);
END$$
CREATE TRIGGER trg_ch_bu BEFORE UPDATE ON chargers FOR EACH ROW
BEGIN
  CALL sp_chk_charger(NEW.charging_type_id, NEW.connector_type_id, NEW.power_kw);
END$$
CREATE TRIGGER trg_ch_au AFTER UPDATE ON chargers FOR EACH ROW
BEGIN
  IF NEW.status <> OLD.status THEN
    INSERT INTO status_log (table_name, row_id, old_status, new_status, changed_by)
    VALUES ('chargers', NEW.charger_id, OLD.status, NEW.status, COALESCE(@app_user, CURRENT_USER()));
  END IF;
END$$

-- tariffs overlap (BR-05)
CREATE TRIGGER trg_tar_bi BEFORE INSERT ON tariffs FOR EACH ROW
BEGIN
  CALL sp_chk_tariff_overlap(IFNULL(NEW.tariff_id, 0), NEW.charging_type_id, NEW.start_hour, NEW.end_hour, NEW.valid_from, NEW.valid_to);
END$$
CREATE TRIGGER trg_tar_bu BEFORE UPDATE ON tariffs FOR EACH ROW
BEGIN
  CALL sp_chk_tariff_overlap(NEW.tariff_id, NEW.charging_type_id, NEW.start_hour, NEW.end_hour, NEW.valid_from, NEW.valid_to);
END$$

-- charging_sessions (BR-01, 02, 04, 05, 06, 12)
CREATE TRIGGER trg_cs_bi BEFORE INSERT ON charging_sessions FOR EACH ROW
BEGIN
  DECLARE v_status VARCHAR(20);
  DECLARE v_owner INT;
  DECLARE v_unpaid INT;
  IF NOT EXISTS (SELECT 1 FROM vehicles v
                 JOIN chargers c ON c.charger_id = NEW.charger_id
                 JOIN connector_compatibility cc ON cc.inlet_type_id = v.connector_type_id AND cc.plug_type_id = c.connector_type_id
                 WHERE v.vehicle_id = NEW.vehicle_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-02: charger plug is not compatible with the vehicle inlet';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM tariffs t JOIN chargers c ON c.charging_type_id = t.charging_type_id
                 WHERE t.tariff_id = NEW.tariff_id AND c.charger_id = NEW.charger_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-05: tariff does not belong to the charger charging type';
  END IF;
  IF NEW.status = 'Active' THEN
    SELECT status INTO v_status FROM chargers WHERE charger_id = NEW.charger_id;
    IF v_status <> 'Available' THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-01: charger is not Available';
    END IF;
    SELECT customer_id INTO v_owner FROM vehicles WHERE vehicle_id = NEW.vehicle_id;
    SELECT COUNT(*) INTO v_unpaid
      FROM payments p
      JOIN charging_sessions s ON s.session_id = p.session_id
      JOIN vehicles v ON v.vehicle_id = s.vehicle_id
     WHERE v.customer_id = v_owner AND p.status IN ('Pending','Failed');
    IF v_unpaid >= 3 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-04: customer has 3 or more unpaid sessions';
    END IF;
  END IF;
END$$

CREATE TRIGGER trg_cs_bu BEFORE UPDATE ON charging_sessions FOR EACH ROW
BEGIN
  IF OLD.status <> 'Active' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-12: finished sessions are immutable (audit retention)';
  END IF;
  IF NEW.vehicle_id <> OLD.vehicle_id OR NEW.charger_id <> OLD.charger_id OR NEW.tariff_id <> OLD.tariff_id
     OR NEW.start_time <> OLD.start_time OR NEW.meter_start_kwh <> OLD.meter_start_kwh THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-05: vehicle, charger, tariff and start values are fixed once a session starts';
  END IF;
END$$

CREATE TRIGGER trg_cs_ai AFTER INSERT ON charging_sessions FOR EACH ROW
BEGIN
  DECLARE v_inv VARCHAR(20);
  IF NEW.status = 'Completed' THEN
    CALL sp_next_invoice_no(v_inv);
    INSERT INTO payments (session_id, invoice_no, amount, status, created_at)
    SELECT NEW.session_id, v_inv, ROUND((NEW.meter_end_kwh - NEW.meter_start_kwh) * t.price_per_kwh, 2), 'Pending', NEW.end_time
    FROM tariffs t WHERE t.tariff_id = NEW.tariff_id;
  END IF;
END$$

CREATE TRIGGER trg_cs_au AFTER UPDATE ON charging_sessions FOR EACH ROW
BEGIN
  DECLARE v_inv VARCHAR(20);
  IF OLD.status = 'Active' AND NEW.status IN ('Completed','Aborted') THEN
    UPDATE chargers SET status = 'Available' WHERE charger_id = NEW.charger_id AND status = 'InUse';
  END IF;
  IF OLD.status = 'Active' AND NEW.status = 'Completed' THEN
    CALL sp_next_invoice_no(v_inv);
    INSERT INTO payments (session_id, invoice_no, amount, status, created_at)
    SELECT NEW.session_id, v_inv, ROUND((NEW.meter_end_kwh - NEW.meter_start_kwh) * t.price_per_kwh, 2), 'Pending', NEW.end_time
    FROM tariffs t WHERE t.tariff_id = NEW.tariff_id;
  END IF;
END$$

CREATE TRIGGER trg_cs_bd BEFORE DELETE ON charging_sessions FOR EACH ROW
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-12: charging sessions are never deleted (audit retention)'$$

-- payments (BR-12, 15, 22)
CREATE TRIGGER trg_pay_bu BEFORE UPDATE ON payments FOR EACH ROW
BEGIN
  DECLARE v_owner INT;
  DECLARE v_pm_owner INT;
  DECLARE v_active TINYINT;
  DECLARE v_exp DATE;
  IF OLD.status = 'Paid' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-12: a Paid payment is immutable';
  END IF;
  IF NEW.amount <> OLD.amount OR NEW.session_id <> OLD.session_id OR NEW.invoice_no <> OLD.invoice_no THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-06: amount, session and invoice number are a legal snapshot';
  END IF;
  IF NEW.status IN ('Paid','Failed') THEN
    IF NEW.payment_method_id IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-15: a payment method is required to mark Paid or Failed';
    END IF;
    SELECT v.customer_id INTO v_owner
      FROM charging_sessions s JOIN vehicles v ON v.vehicle_id = s.vehicle_id WHERE s.session_id = NEW.session_id;
    SELECT customer_id, is_active, expiry_date INTO v_pm_owner, v_active, v_exp
      FROM payment_methods WHERE payment_method_id = NEW.payment_method_id;
    IF v_pm_owner IS NULL OR v_pm_owner <> v_owner THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-15: payment method must belong to the owner of the vehicle';
    END IF;
    IF v_active = 0 OR (v_exp IS NOT NULL AND v_exp < DATE(IFNULL(NEW.paid_at, NOW()))) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-15: payment method is inactive or expired';
    END IF;
    IF NEW.status = 'Paid' AND NEW.paid_at IS NULL THEN SET NEW.paid_at = NOW(); END IF;
  END IF;
END$$

CREATE TRIGGER trg_pay_au AFTER UPDATE ON payments FOR EACH ROW
BEGIN
  IF NEW.status <> OLD.status THEN
    INSERT INTO status_log (table_name, row_id, old_status, new_status, changed_by)
    VALUES ('payments', NEW.payment_id, OLD.status, NEW.status, COALESCE(@app_user, CURRENT_USER()));
  END IF;
END$$

CREATE TRIGGER trg_pay_bd BEFORE DELETE ON payments FOR EACH ROW
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-12: payments are never deleted (audit retention)'$$

-- reviews (BR-16, 18)
CREATE TRIGGER trg_rev_bi BEFORE INSERT ON reviews FOR EACH ROW
BEGIN
  DECLARE v_status VARCHAR(20);
  DECLARE v_end DATETIME;
  SELECT status, end_time INTO v_status, v_end FROM charging_sessions WHERE session_id = NEW.session_id;
  IF v_status IS NULL OR v_status <> 'Completed' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-16: a review requires a Completed session';
  END IF;
  IF IFNULL(NEW.created_at, NOW()) > DATE_ADD(v_end, INTERVAL 14 DAY) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-16: reviews are allowed only within 14 days after the session ended';
  END IF;
  SET NEW.status = 'Published';
END$$

CREATE TRIGGER trg_rev_bu BEFORE UPDATE ON reviews FOR EACH ROW
BEGIN
  IF NOT (OLD.status = 'Published' AND NEW.status = 'Hidden') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-18: reviews can only change from Published to Hidden';
  END IF;
  IF NEW.session_id <> OLD.session_id OR NEW.rating <> OLD.rating
     OR NOT (NEW.comment <=> OLD.comment) OR NEW.created_at <> OLD.created_at THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-18: review content is never edited';
  END IF;
END$$

CREATE TRIGGER trg_rev_au AFTER UPDATE ON reviews FOR EACH ROW
BEGIN
  IF NEW.status <> OLD.status THEN
    INSERT INTO status_log (table_name, row_id, old_status, new_status, changed_by)
    VALUES ('reviews', NEW.review_id, OLD.status, NEW.status, COALESCE(@app_user, CURRENT_USER()));
  END IF;
END$$

CREATE TRIGGER trg_rev_bd BEFORE DELETE ON reviews FOR EACH ROW
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-18: reviews are never deleted'$$

-- maintenance_tickets (BR-09, 10, 11, 12, 22)
CREATE TRIGGER trg_tk_bi BEFORE INSERT ON maintenance_tickets FOR EACH ROW
BEGIN
  IF NEW.status <> 'Open' OR NEW.technician_id IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-10: a ticket must be created Open and unassigned';
  END IF;
END$$

CREATE TRIGGER trg_tk_ai AFTER INSERT ON maintenance_tickets FOR EACH ROW
BEGIN
  IF NEW.priority IN ('High','Critical') THEN
    UPDATE chargers SET status = 'Faulty' WHERE charger_id = NEW.charger_id AND status IN ('Available','InUse');
  END IF;
END$$

CREATE TRIGGER trg_tk_bu BEFORE UPDATE ON maintenance_tickets FOR EACH ROW
BEGIN
  DECLARE v_active TINYINT;
  DECLARE v_cnt INT;
  IF NEW.charger_id <> OLD.charger_id THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-12: the charger of a ticket cannot change';
  END IF;
  IF NEW.status <> OLD.status AND (NEW.status + 0) <> (OLD.status + 0) + 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-10: status order is Open > Assigned > InProgress > Resolved > Closed';
  END IF;
  IF NEW.status <> 'Open' AND NEW.technician_id IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-11: a technician is required once a ticket leaves Open';
  END IF;
  IF NEW.technician_id IS NOT NULL AND NOT (OLD.technician_id <=> NEW.technician_id) THEN
    SELECT is_active INTO v_active FROM technicians WHERE technician_id = NEW.technician_id FOR UPDATE;
    IF v_active IS NULL OR v_active = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-11: only active technicians can be assigned';
    END IF;
    SELECT COUNT(*) INTO v_cnt FROM maintenance_tickets
     WHERE technician_id = NEW.technician_id AND status IN ('Assigned','InProgress');
    IF v_cnt >= 5 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-11: technician already holds 5 unresolved tickets';
    END IF;
  END IF;
  IF NEW.status = 'Assigned' AND NEW.assigned_at IS NULL THEN SET NEW.assigned_at = NOW(); END IF;
  IF NEW.status = 'Resolved' AND NEW.resolved_at IS NULL THEN SET NEW.resolved_at = NOW(); END IF;
END$$

CREATE TRIGGER trg_tk_au AFTER UPDATE ON maintenance_tickets FOR EACH ROW
BEGIN
  IF NEW.status <> OLD.status THEN
    INSERT INTO status_log (table_name, row_id, old_status, new_status, changed_by)
    VALUES ('maintenance_tickets', NEW.ticket_id, OLD.status, NEW.status, COALESCE(@app_user, CURRENT_USER()));
  END IF;
  IF NEW.status IN ('Resolved','Closed') AND OLD.status NOT IN ('Resolved','Closed') THEN
    IF NOT EXISTS (SELECT 1 FROM maintenance_tickets
                   WHERE charger_id = NEW.charger_id AND status IN ('Open','Assigned','InProgress')) THEN
      UPDATE chargers SET status = 'Available' WHERE charger_id = NEW.charger_id AND status = 'Faulty';
    END IF;
  END IF;
END$$

CREATE TRIGGER trg_tk_bd BEFORE DELETE ON maintenance_tickets FOR EACH ROW
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-12: maintenance tickets are never deleted'$$

-- status_log append-only (BR-22)
CREATE TRIGGER trg_sl_bu BEFORE UPDATE ON status_log FOR EACH ROW
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-22: status_log is append-only'$$
CREATE TRIGGER trg_sl_bd BEFORE DELETE ON status_log FOR EACH ROW
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'BR-22: status_log is append-only'$$

DELIMITER ;