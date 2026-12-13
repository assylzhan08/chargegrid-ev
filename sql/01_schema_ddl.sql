DROP DATABASE IF EXISTS chargegrid;
CREATE DATABASE chargegrid CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE chargegrid;
SET NAMES utf8mb4;

CREATE TABLE customers (
  customer_id   INT AUTO_INCREMENT PRIMARY KEY,
  full_name     VARCHAR(100) NOT NULL,
  email         VARCHAR(120) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  phone         VARCHAR(20)  NULL,
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT uq_customers_email UNIQUE (email),
  CONSTRAINT ck_customers_email CHECK (email LIKE '%_@_%._%')
) ENGINE=InnoDB;

CREATE TABLE connector_types (
  connector_type_id SMALLINT AUTO_INCREMENT PRIMARY KEY,
  code          VARCHAR(20) NOT NULL,
  name          VARCHAR(60) NOT NULL,
  current_type  ENUM('AC','DC') NOT NULL,
  CONSTRAINT uq_connector_code UNIQUE (code)
) ENGINE=InnoDB;

CREATE TABLE connector_compatibility (
  inlet_type_id SMALLINT NOT NULL,
  plug_type_id  SMALLINT NOT NULL,
  PRIMARY KEY (inlet_type_id, plug_type_id),
  CONSTRAINT fk_cc_inlet FOREIGN KEY (inlet_type_id) REFERENCES connector_types(connector_type_id) ON DELETE CASCADE ON UPDATE RESTRICT,
  CONSTRAINT fk_cc_plug  FOREIGN KEY (plug_type_id)  REFERENCES connector_types(connector_type_id) ON DELETE CASCADE ON UPDATE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE vehicles (
  vehicle_id        INT AUTO_INCREMENT PRIMARY KEY,
  customer_id       INT NOT NULL,
  connector_type_id SMALLINT NOT NULL,
  license_plate     VARCHAR(15) NOT NULL,
  make              VARCHAR(50) NOT NULL,
  model             VARCHAR(50) NOT NULL,
  battery_kwh       DECIMAL(5,1) NOT NULL,
  CONSTRAINT uq_vehicles_plate UNIQUE (license_plate),
  CONSTRAINT ck_vehicles_battery CHECK (battery_kwh > 0),
  CONSTRAINT fk_veh_customer  FOREIGN KEY (customer_id)       REFERENCES customers(customer_id)               ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_veh_connector FOREIGN KEY (connector_type_id) REFERENCES connector_types(connector_type_id)   ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE payment_methods (
  payment_method_id INT AUTO_INCREMENT PRIMARY KEY,
  customer_id   INT NOT NULL,
  method_type   ENUM('Card','Wallet','Mobile') NOT NULL,
  provider      VARCHAR(50)  NOT NULL,
  gateway_token VARCHAR(100) NOT NULL,
  last4         CHAR(4) NULL,
  expiry_date   DATE NULL,
  is_default    BOOLEAN NOT NULL DEFAULT FALSE,
  is_active     BOOLEAN NOT NULL DEFAULT TRUE,
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  default_owner_id INT GENERATED ALWAYS AS (IF(is_default = 1 AND is_active = 1, customer_id, NULL)) VIRTUAL,
  CONSTRAINT uq_pm_token UNIQUE (gateway_token),
  CONSTRAINT uq_pm_one_default UNIQUE (default_owner_id),
  CONSTRAINT ck_pm_last4 CHECK (last4 IS NULL OR last4 REGEXP '^[0-9]{4}$'),
  CONSTRAINT ck_pm_card CHECK (method_type <> 'Card' OR (last4 IS NOT NULL AND expiry_date IS NOT NULL)),
  CONSTRAINT ck_pm_default_active CHECK (is_default = 0 OR is_active = 1),
  CONSTRAINT fk_pm_customer FOREIGN KEY (customer_id) REFERENCES customers(customer_id) ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE stations (
  station_id INT AUTO_INCREMENT PRIMARY KEY,
  name       VARCHAR(100) NOT NULL,
  address    VARCHAR(150) NOT NULL,
  city       VARCHAR(60)  NOT NULL,
  latitude   DECIMAL(9,6) NULL,
  longitude  DECIMAL(9,6) NULL,
  max_capacity_kw DECIMAL(7,1) NOT NULL,
  CONSTRAINT uq_stations_name UNIQUE (name),
  CONSTRAINT ck_st_capacity CHECK (max_capacity_kw > 0),
  CONSTRAINT ck_st_lat CHECK (latitude  IS NULL OR latitude  BETWEEN -90 AND 90),
  CONSTRAINT ck_st_lon CHECK (longitude IS NULL OR longitude BETWEEN -180 AND 180)
) ENGINE=InnoDB;

CREATE TABLE charging_types (
  charging_type_id SMALLINT AUTO_INCREMENT PRIMARY KEY,
  code          VARCHAR(20) NOT NULL,
  name          VARCHAR(50) NOT NULL,
  current_type  ENUM('AC','DC') NOT NULL,
  min_power_kw  DECIMAL(5,1) NOT NULL,
  max_power_kw  DECIMAL(5,1) NOT NULL,
  description   VARCHAR(200) NULL,
  CONSTRAINT uq_ctype_code UNIQUE (code),
  CONSTRAINT uq_ctype_name UNIQUE (name),
  CONSTRAINT ck_ctype_min CHECK (min_power_kw > 0),
  CONSTRAINT ck_ctype_max CHECK (max_power_kw > min_power_kw)
) ENGINE=InnoDB;

CREATE TABLE chargers (
  charger_id        INT AUTO_INCREMENT PRIMARY KEY,
  station_id        INT NOT NULL,
  charging_type_id  SMALLINT NOT NULL,
  connector_type_id SMALLINT NOT NULL,
  serial_no   VARCHAR(40) NOT NULL,
  power_kw    DECIMAL(5,1) NOT NULL,
  status      ENUM('Available','InUse','Faulty','Offline') NOT NULL DEFAULT 'Available',
  installed_on DATE NOT NULL,
  CONSTRAINT uq_chargers_serial UNIQUE (serial_no),
  CONSTRAINT ck_chargers_power CHECK (power_kw > 0),
  CONSTRAINT fk_ch_station   FOREIGN KEY (station_id)        REFERENCES stations(station_id)                 ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_ch_ctype     FOREIGN KEY (charging_type_id)  REFERENCES charging_types(charging_type_id)     ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_ch_connector FOREIGN KEY (connector_type_id) REFERENCES connector_types(connector_type_id)   ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE tariffs (
  tariff_id        INT AUTO_INCREMENT PRIMARY KEY,
  charging_type_id SMALLINT NOT NULL,
  period       ENUM('Peak','OffPeak') NOT NULL,
  start_hour   TINYINT NOT NULL,
  end_hour     TINYINT NOT NULL,
  price_per_kwh DECIMAL(6,3) NOT NULL,
  valid_from   DATE NOT NULL,
  valid_to     DATE NULL,
  CONSTRAINT ck_tariff_start CHECK (start_hour BETWEEN 0 AND 23),
  CONSTRAINT ck_tariff_end   CHECK (end_hour BETWEEN 1 AND 24),
  CONSTRAINT ck_tariff_order CHECK (end_hour > start_hour),
  CONSTRAINT ck_tariff_price CHECK (price_per_kwh > 0),
  CONSTRAINT ck_tariff_valid CHECK (valid_to IS NULL OR valid_to >= valid_from),
  CONSTRAINT ck_tariff_peak  CHECK (period <> 'Peak' OR (start_hour = 17 AND end_hour = 22)),
  CONSTRAINT fk_tar_ctype FOREIGN KEY (charging_type_id) REFERENCES charging_types(charging_type_id) ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE charging_sessions (
  session_id  BIGINT AUTO_INCREMENT PRIMARY KEY,
  vehicle_id  INT NOT NULL,
  charger_id  INT NOT NULL,
  tariff_id   INT NOT NULL,
  start_time  DATETIME NOT NULL,
  end_time    DATETIME NULL,
  meter_start_kwh DECIMAL(9,3) NOT NULL,
  meter_end_kwh   DECIMAL(9,3) NULL,
  status ENUM('Active','Completed','Aborted') NOT NULL DEFAULT 'Active',
  active_charger_id INT GENERATED ALWAYS AS (IF(status = 'Active', charger_id, NULL)) VIRTUAL,
  active_vehicle_id INT GENERATED ALWAYS AS (IF(status = 'Active', vehicle_id, NULL)) VIRTUAL,
  CONSTRAINT uq_cs_one_active_charger UNIQUE (active_charger_id),
  CONSTRAINT uq_cs_one_active_vehicle UNIQUE (active_vehicle_id),
  CONSTRAINT ck_cs_meter_start CHECK (meter_start_kwh >= 0),
  CONSTRAINT ck_cs_time  CHECK (end_time IS NULL OR end_time > start_time),
  CONSTRAINT ck_cs_meter CHECK (meter_end_kwh IS NULL OR meter_end_kwh >= meter_start_kwh),
  CONSTRAINT ck_cs_completed CHECK (status <> 'Completed' OR (end_time IS NOT NULL AND meter_end_kwh IS NOT NULL)),
  CONSTRAINT fk_cs_vehicle FOREIGN KEY (vehicle_id) REFERENCES vehicles(vehicle_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_cs_charger FOREIGN KEY (charger_id) REFERENCES chargers(charger_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_cs_tariff  FOREIGN KEY (tariff_id)  REFERENCES tariffs(tariff_id)   ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE payments (
  payment_id        INT AUTO_INCREMENT PRIMARY KEY,
  session_id        BIGINT NOT NULL,
  payment_method_id INT NULL,
  invoice_no        VARCHAR(20) NOT NULL,
  amount            DECIMAL(10,2) NOT NULL,
  status ENUM('Pending','Paid','Failed') NOT NULL DEFAULT 'Pending',
  paid_at    DATETIME NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT uq_pay_session UNIQUE (session_id),
  CONSTRAINT uq_pay_invoice UNIQUE (invoice_no),
  CONSTRAINT ck_pay_amount  CHECK (amount >= 0),
  CONSTRAINT ck_pay_paid_at CHECK (status <> 'Paid' OR paid_at IS NOT NULL),
  CONSTRAINT fk_pay_session FOREIGN KEY (session_id)        REFERENCES charging_sessions(session_id)  ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_pay_method  FOREIGN KEY (payment_method_id) REFERENCES payment_methods(payment_method_id) ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE reviews (
  review_id  INT AUTO_INCREMENT PRIMARY KEY,
  session_id BIGINT NOT NULL,
  rating     SMALLINT NOT NULL,
  comment    VARCHAR(500) NULL,
  status     ENUM('Published','Hidden') NOT NULL DEFAULT 'Published',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT uq_rev_session UNIQUE (session_id),
  CONSTRAINT ck_rev_rating  CHECK (rating BETWEEN 1 AND 5),
  CONSTRAINT ck_rev_comment CHECK (rating > 2 OR (comment IS NOT NULL AND CHAR_LENGTH(TRIM(comment)) > 0)),
  CONSTRAINT fk_rev_session FOREIGN KEY (session_id) REFERENCES charging_sessions(session_id) ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE technicians (
  technician_id INT AUTO_INCREMENT PRIMARY KEY,
  full_name VARCHAR(100) NOT NULL,
  email     VARCHAR(120) NOT NULL,
  phone     VARCHAR(20) NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  CONSTRAINT uq_tech_email UNIQUE (email)
) ENGINE=InnoDB;

CREATE TABLE maintenance_tickets (
  ticket_id     INT AUTO_INCREMENT PRIMARY KEY,
  charger_id    INT NOT NULL,
  technician_id INT NULL,
  priority ENUM('Low','Medium','High','Critical') NOT NULL,
  status   ENUM('Open','Assigned','InProgress','Resolved','Closed') NOT NULL DEFAULT 'Open',
  description TEXT NOT NULL,
  opened_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  assigned_at DATETIME NULL,
  resolved_at DATETIME NULL,
  CONSTRAINT ck_tk_assigned CHECK (assigned_at IS NULL OR assigned_at >= opened_at),
  CONSTRAINT ck_tk_resolved CHECK (resolved_at IS NULL OR (assigned_at IS NOT NULL AND resolved_at >= assigned_at)),
  CONSTRAINT fk_tk_charger FOREIGN KEY (charger_id)    REFERENCES chargers(charger_id)       ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_tk_tech    FOREIGN KEY (technician_id) REFERENCES technicians(technician_id) ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE status_log (
  log_id     BIGINT AUTO_INCREMENT PRIMARY KEY,
  table_name VARCHAR(40) NOT NULL,
  row_id     BIGINT NOT NULL,
  old_status VARCHAR(20) NOT NULL,
  new_status VARCHAR(20) NOT NULL,
  changed_by VARCHAR(100) NOT NULL,
  changed_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_sl_row (table_name, row_id)
) ENGINE=InnoDB;

CREATE TABLE document_sequences (
  doc_type VARCHAR(20) PRIMARY KEY,
  prefix   VARCHAR(10) NOT NULL,
  last_no  INT UNSIGNED NOT NULL DEFAULT 0
) ENGINE=InnoDB;
INSERT INTO document_sequences (doc_type, prefix, last_no) VALUES ('INVOICE', 'INV-', 0);

-- Performance indexes
CREATE INDEX idx_cs_charger_time ON charging_sessions (charger_id, start_time);
CREATE INDEX idx_cs_start        ON charging_sessions (start_time);
CREATE INDEX idx_pay_status      ON payments (status);
CREATE INDEX idx_tk_status       ON maintenance_tickets (status, priority);
CREATE INDEX idx_rev_created     ON reviews (created_at);

-- ===================== Conger views =====================
CREATE OR REPLACE VIEW v_session_cost AS
SELECT s.session_id, s.vehicle_id, s.charger_id, s.tariff_id,
       (s.meter_end_kwh - s.meter_start_kwh) AS energy_kwh,
       t.price_per_kwh,
       ROUND((s.meter_end_kwh - s.meter_start_kwh) * t.price_per_kwh, 2) AS session_cost
FROM charging_sessions s JOIN tariffs t ON t.tariff_id = s.tariff_id
WHERE s.status = 'Completed';

CREATE OR REPLACE VIEW v_unpaid_by_customer AS
SELECT c.customer_id, c.full_name, COUNT(p.payment_id) AS unpaid_count
FROM customers c
LEFT JOIN vehicles v ON v.customer_id = c.customer_id
LEFT JOIN charging_sessions s ON s.vehicle_id = v.vehicle_id
LEFT JOIN payments p ON p.session_id = s.session_id AND p.status IN ('Pending','Failed')
GROUP BY c.customer_id, c.full_name;

CREATE OR REPLACE VIEW v_station_load AS
SELECT st.station_id, st.name, st.max_capacity_kw,
       COALESCE(SUM(CASE WHEN c.status = 'InUse' THEN c.power_kw END), 0) AS live_load_kw,
       st.max_capacity_kw - COALESCE(SUM(CASE WHEN c.status = 'InUse' THEN c.power_kw END), 0) AS free_kw
FROM stations st LEFT JOIN chargers c ON c.station_id = st.station_id
GROUP BY st.station_id, st.name, st.max_capacity_kw;

CREATE OR REPLACE VIEW v_sla_breaches AS
SELECT * FROM (
  SELECT t.ticket_id, t.charger_id, t.technician_id, t.priority, t.status, t.opened_at, t.assigned_at,
         CASE t.priority WHEN 'Critical' THEN 2 WHEN 'High' THEN 8 WHEN 'Medium' THEN 24 ELSE 72 END AS sla_hours,
         TIMESTAMPDIFF(MINUTE, t.opened_at, COALESCE(t.assigned_at, NOW())) AS minutes_to_assign
  FROM maintenance_tickets t
) x
WHERE x.minutes_to_assign > x.sla_hours * 60;

CREATE OR REPLACE VIEW v_charger_rating AS
SELECT c.charger_id, c.serial_no, COUNT(r.review_id) AS review_count, ROUND(AVG(r.rating), 2) AS avg_rating
FROM chargers c
LEFT JOIN charging_sessions s ON s.charger_id = c.charger_id
LEFT JOIN reviews r ON r.session_id = s.session_id AND r.status = 'Published'
GROUP BY c.charger_id, c.serial_no;

CREATE OR REPLACE VIEW v_low_rated_chargers AS
SELECT c.charger_id, c.serial_no, st.name AS station, COUNT(*) AS review_count, ROUND(AVG(r.rating), 2) AS avg_rating
FROM reviews r
JOIN charging_sessions s ON s.session_id = r.session_id
JOIN chargers c ON c.charger_id = s.charger_id
JOIN stations st ON st.station_id = c.station_id
WHERE r.status = 'Published' AND r.created_at >= DATE_SUB(NOW(), INTERVAL 90 DAY)
GROUP BY c.charger_id, c.serial_no, st.name
HAVING COUNT(*) >= 5 AND AVG(r.rating) < 2.5;

CREATE OR REPLACE VIEW v_invoice AS   -- assumption: prices VAT-inclusive, VAT 20%
SELECT p.payment_id, p.invoice_no, p.created_at AS issued_at, p.session_id, v.customer_id, p.status,
       p.amount AS gross_total,
       ROUND(p.amount / 1.20, 2) AS net_amount,
       p.amount - ROUND(p.amount / 1.20, 2) AS vat_amount
FROM payments p
JOIN charging_sessions s ON s.session_id = p.session_id
JOIN vehicles v ON v.vehicle_id = s.vehicle_id;

CREATE OR REPLACE VIEW v_customers_masked AS
SELECT customer_id, CONCAT(LEFT(full_name, 1), '***') AS full_name_masked,
       CONCAT(LEFT(email, 2), '***@', SUBSTRING_INDEX(email, '@', -1)) AS email_masked,
       IF(phone IS NULL, NULL, CONCAT('*******', RIGHT(phone, 4))) AS phone_masked, created_at
FROM customers;

CREATE OR REPLACE VIEW v_payment_methods_masked AS
SELECT payment_method_id, customer_id, method_type, provider,
       IF(last4 IS NULL, NULL, CONCAT('**** **** **** ', last4)) AS masked_card,
       expiry_date, is_default, is_active
FROM payment_methods;