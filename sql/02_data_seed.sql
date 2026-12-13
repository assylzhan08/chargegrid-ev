-- =====================================================================
-- 02_data_seed.sql  -  ChargeGrid seed data (run AFTER 01 and 01b)
-- Sessions are created in chronological order so invoice numbers follow dates.
-- session_id = call order (1..45), because the database is fresh.
-- =====================================================================
USE chargegrid;
SET NAMES utf8mb4;
SET time_zone = '+03:00';
SET SQL_SAFE_UPDATES = 0;      -- Workbench "safe update" mode would block the bulk UPDATEs below

-- ---------- lookups ----------
INSERT INTO connector_types (code, name, current_type) VALUES
 ('TYPE2',  'Type 2 (Mennekes)',            'AC'),
 ('CCS2',   'Combined Charging System 2',   'DC'),
 ('CHADEMO','CHAdeMO',                      'DC');

-- (inlet on the vehicle, plug on the charger)
INSERT INTO connector_compatibility (inlet_type_id, plug_type_id) VALUES
 (1,1), (2,2), (2,1), (3,3);

INSERT INTO charging_types (code, name, current_type, min_power_kw, max_power_kw, description) VALUES
 ('AC_NORMAL','AC Normal',     'AC',   1.4,   7.4, 'Slow AC: home, workplace, overnight'),
 ('AC_FAST',  'AC Fast',       'AC',   7.5,  22.0, 'Fast AC: urban parking'),
 ('DC_FAST',  'DC Fast',       'DC',  22.1, 149.9, 'Fast DC: city hubs and highways'),
 ('DC_ULTRA', 'DC Ultra-fast', 'DC', 150.0, 400.0, 'Ultra-fast DC: 10-80 percent in about 20 minutes');

INSERT INTO stations (name, address, city, latitude, longitude, max_capacity_kw) VALUES
 ('Kadikoy Central Hub',     'Bahariye Cad. 12, Kadikoy',            'Istanbul', 40.990700, 29.029300, 400.0),
 ('Sisli Mall Charge Point', 'Halaskargazi Cad. 80, Sisli',          'Istanbul', 41.060200, 28.987000, 300.0),
 ('Ankara Kizilay Station',  'Ataturk Blv. 45, Cankaya',             'Ankara',   39.920800, 32.854100, 250.0),
 ('Izmir Alsancak Station',  'Kibris Sehitleri Cad. 20, Konak',      'Izmir',    38.438200, 27.143500, 200.0),
 ('Bursa Nilufer Station',   'Fatih Sultan Mehmet Blv. 5, Nilufer',  'Bursa',    40.211000, 28.968000, 150.0);

-- illustrative prices in TRY per kWh (VAT-inclusive): off-peak 0-17 and 22-24, peak 17-22
INSERT INTO tariffs (charging_type_id, period, start_hour, end_hour, price_per_kwh, valid_from) VALUES
 (1,'OffPeak', 0,17,  6.000,'2026-01-01'), (1,'Peak',17,22,  8.500,'2026-01-01'), (1,'OffPeak',22,24,  6.000,'2026-01-01'),
 (2,'OffPeak', 0,17,  7.000,'2026-01-01'), (2,'Peak',17,22,  9.500,'2026-01-01'), (2,'OffPeak',22,24,  7.000,'2026-01-01'),
 (3,'OffPeak', 0,17, 10.500,'2026-01-01'), (3,'Peak',17,22, 13.500,'2026-01-01'), (3,'OffPeak',22,24, 10.500,'2026-01-01'),
 (4,'OffPeak', 0,17, 12.000,'2026-01-01'), (4,'Peak',17,22, 15.500,'2026-01-01'), (4,'OffPeak',22,24, 12.000,'2026-01-01');

-- ---------- people ----------
INSERT INTO customers (full_name, email, password_hash, phone) VALUES
 ('Ayse Demir',    'ayse.demir@mail.com',    'pbkdf2$seed$not-a-real-login', '+90 532 111 0001'),
 ('Mehmet Kaya',   'mehmet.kaya@mail.com',   'pbkdf2$seed$not-a-real-login', '+90 532 111 0002'),
 ('Elif Yildiz',   'elif.yildiz@mail.com',   'pbkdf2$seed$not-a-real-login', '+90 532 111 0003'),
 ('Can Ozturk',    'can.ozturk@mail.com',    'pbkdf2$seed$not-a-real-login', '+90 532 111 0004'),
 ('Zeynep Arslan', 'zeynep.arslan@mail.com', 'pbkdf2$seed$not-a-real-login', '+90 532 111 0005'),
 ('Burak Sahin',   'burak.sahin@mail.com',   'pbkdf2$seed$not-a-real-login', '+90 532 111 0006'),
 ('Selin Aydin',   'selin.aydin@mail.com',   'pbkdf2$seed$not-a-real-login', '+90 532 111 0007'),
 ('Emre Celik',    'emre.celik@mail.com',    'pbkdf2$seed$not-a-real-login', '+90 532 111 0008'),
 ('Deniz Koc',     'deniz.koc@mail.com',     'pbkdf2$seed$not-a-real-login', '+90 532 111 0009'),
 ('Ozan Polat',    'ozan.polat@mail.com',    'pbkdf2$seed$not-a-real-login', '+90 532 111 0010'),
 ('Gamze Tekin',   'gamze.tekin@mail.com',   'pbkdf2$seed$not-a-real-login', '+90 532 111 0011'),
 ('Kerem Aksoy',   'kerem.aksoy@mail.com',   'pbkdf2$seed$not-a-real-login', NULL);

INSERT INTO payment_methods (customer_id, method_type, provider, gateway_token, last4, expiry_date, is_default, is_active) VALUES
 (1,'Card',  'Visa',       'tok_visa_0001',  '1234','2028-09-30',1,1),
 (1,'Wallet','PayWallet',  'tok_wal_0002',   NULL,  NULL,        0,1),
 (2,'Card',  'Mastercard', 'tok_mc_0003',    '5678','2029-03-31',1,1),
 (3,'Card',  'Visa',       'tok_visa_0004',  '4242','2028-12-31',1,1),
 (4,'Mobile','Papara',     'tok_mob_0005',   NULL,  NULL,        1,1),
 (5,'Card',  'Mastercard', 'tok_mc_0006',    '9012','2029-06-30',1,1),
 (5,'Wallet','PayWallet',  'tok_wal_0007',   NULL,  NULL,        0,1),
 (6,'Card',  'Visa',       'tok_visa_0008',  '3456','2028-11-30',1,1),
 (7,'Card',  'Troy',       'tok_troy_0009',  '7788','2029-01-31',1,1),
 (8,'Card',  'Visa',       'tok_visa_0010',  '2468','2028-10-31',1,1),
 (8,'Mobile','Papara',     'tok_mob_0011',   NULL,  NULL,        0,1),
 (9,'Wallet','PayWallet',  'tok_wal_0012',   NULL,  NULL,        1,1),
 (10,'Card', 'Mastercard', 'tok_mc_0013',    '1357','2029-08-31',1,1),
 (10,'Wallet','PayWallet', 'tok_wal_0014',   NULL,  NULL,        0,1),
 (11,'Card', 'Visa',       'tok_visa_0015',  '8642','2028-08-31',1,1),
 (12,'Card', 'Troy',       'tok_troy_0016',  '9753','2029-02-28',1,1);

-- inlet types: 1 Type2, 2 CCS2, 3 CHAdeMO
INSERT INTO vehicles (customer_id, connector_type_id, license_plate, make, model, battery_kwh) VALUES
 (1, 2,'34 ABC 101','Tesla',      'Model Y',        75.0),
 (2, 2,'34 DEF 202','Volkswagen', 'ID.4',           77.0),
 (3, 1,'06 GHI 303','Renault',    'Zoe',            52.0),
 (4, 3,'35 JKL 404','Nissan',     'Leaf',           40.0),
 (5, 2,'16 MNO 505','Hyundai',    'Ioniq 5',        72.6),
 (6, 2,'34 PRS 606','BMW',        'i4',             83.9),
 (7, 1,'06 TUV 707','Peugeot',    'e-208',          50.0),
 (8, 2,'35 YZA 808','Kia',        'EV6',            77.4),
 (9, 3,'16 BCD 909','Nissan',     'Leaf e+',        62.0),
 (10,2,'34 EFG 110','Togg',       'T10X',           88.5),
 (1, 1,'34 HIJ 111','Fiat',       '500e',           42.0),
 (2, 2,'34 KLM 112','Skoda',      'Enyaq',          77.0),
 (5, 1,'16 NOP 113','Renault',    'Megane E-Tech',  60.0),
 (11,2,'34 QRS 114','Tesla',      'Model 3',        60.0);

INSERT INTO technicians (full_name, email, phone) VALUES
 ('Murat Yilmaz','murat.yilmaz@chargegrid.com','+90 533 200 0001'),
 ('Hasan Cinar', 'hasan.cinar@chargegrid.com', '+90 533 200 0002'),
 ('Leyla Kurt',  'leyla.kurt@chargegrid.com',  '+90 533 200 0003'),
 ('Orhan Guler', 'orhan.guler@chargegrid.com', '+90 533 200 0004'),
 ('Pinar Ak',    'pinar.ak@chargegrid.com',    '+90 533 200 0005'),
 ('Tolga Eren',  'tolga.eren@chargegrid.com',  '+90 533 200 0006');

-- ---------- chargers (trigger sp_chk_charger validates power range and AC/DC) ----------
INSERT INTO chargers (station_id, charging_type_id, connector_type_id, serial_no, power_kw, status, installed_on) VALUES
 (1,1,1,'KDK-AC-01',  7.4,'Available','2025-03-10'),
 (1,2,1,'KDK-AC-02', 22.0,'Available','2025-03-10'),
 (1,3,2,'KDK-DC-01', 60.0,'Available','2025-03-12'),
 (1,3,3,'KDK-DC-02', 50.0,'Available','2025-03-12'),
 (1,4,2,'KDK-UL-01',150.0,'Available','2025-06-01'),
 (2,1,1,'SSL-AC-01',  7.4,'Available','2025-04-15'),
 (2,2,1,'SSL-AC-02', 11.0,'Available','2025-04-15'),
 (2,3,2,'SSL-DC-01',100.0,'Available','2025-04-20'),
 (2,4,2,'SSL-UL-01',180.0,'Available','2025-07-01'),
 (3,1,1,'ANK-AC-01',  7.4,'Available','2025-05-05'),
 (3,2,1,'ANK-AC-02', 22.0,'Available','2025-05-05'),
 (3,3,2,'ANK-DC-01', 60.0,'Available','2025-05-10'),
 (3,3,3,'ANK-DC-02', 50.0,'Available','2025-05-10'),
 (4,1,1,'IZM-AC-01',  3.7,'Available','2025-08-01'),
 (4,2,1,'IZM-AC-02', 11.0,'Available','2025-08-01'),
 (4,3,2,'IZM-DC-01', 75.0,'Available','2025-08-05'),
 (5,3,2,'BRS-DC-01', 60.0,'Available','2025-09-01'),
 (5,3,2,'BRS-DC-02', 60.0,'Available','2025-09-01'),
 (5,3,2,'BRS-DC-03', 50.0,'Available','2025-09-01'),
 (5,1,1,'BRS-AC-01',  7.4,'Offline',  '2025-09-01');

-- ---------- helper procedures (dropped at the end) ----------
DELIMITER $$
CREATE PROCEDURE sp_seed_session(IN p_veh INT, IN p_chg INT, IN p_start DATETIME, IN p_kwh DECIMAL(9,3), IN p_min INT)
BEGIN
  DECLARE v_tariff INT;
  DECLARE v_m0 DECIMAL(9,3);
  SELECT t.tariff_id INTO v_tariff
    FROM tariffs t JOIN chargers c ON c.charging_type_id = t.charging_type_id
   WHERE c.charger_id = p_chg
     AND HOUR(p_start) >= t.start_hour AND HOUR(p_start) < t.end_hour
     AND DATE(p_start) >= t.valid_from AND (t.valid_to IS NULL OR DATE(p_start) <= t.valid_to)
   LIMIT 1;
  SELECT COALESCE(MAX(meter_end_kwh), 1000.000) + 1 INTO v_m0
    FROM charging_sessions WHERE charger_id = p_chg;
  INSERT INTO charging_sessions
         (vehicle_id, charger_id, tariff_id, start_time, end_time, meter_start_kwh, meter_end_kwh, status)
  VALUES (p_veh, p_chg, v_tariff, p_start, DATE_ADD(p_start, INTERVAL p_min MINUTE), v_m0, v_m0 + p_kwh, 'Completed');
END$$

CREATE PROCEDURE sp_seed_review(IN p_sid BIGINT, IN p_rating SMALLINT, IN p_comment VARCHAR(500), IN p_hours INT)
BEGIN
  INSERT INTO reviews (session_id, rating, comment, created_at)
  SELECT session_id, p_rating, p_comment, DATE_ADD(end_time, INTERVAL p_hours HOUR)
    FROM charging_sessions WHERE session_id = p_sid;
END$$
DELIMITER ;

-- ---------- 45 completed sessions: (vehicle, charger, start, kWh, minutes) ----------
CALL sp_seed_session( 1, 3,'2026-10-02 09:15:00',32.5, 40);
CALL sp_seed_session( 3, 2,'2026-10-03 18:30:00',14.2, 90);
CALL sp_seed_session( 2, 5,'2026-10-04 12:00:00',48.0, 35);
CALL sp_seed_session( 4, 4,'2026-10-05 19:10:00',24.0, 50);
CALL sp_seed_session( 5, 8,'2026-10-06 08:20:00',41.3, 30);
CALL sp_seed_session( 7,10,'2026-10-07 21:00:00', 9.8,150);
CALL sp_seed_session( 6, 9,'2026-10-08 13:40:00',55.0, 25);
CALL sp_seed_session( 8,12,'2026-10-09 17:45:00',28.4, 35);   -- 8  (customer 8, unpaid #1)
CALL sp_seed_session(10,16,'2026-10-10 10:05:00',36.0, 30);
CALL sp_seed_session( 9,13,'2026-10-12 20:15:00',18.6, 40);   -- 10 (becomes the Failed payment)
CALL sp_seed_session( 1, 3,'2026-10-14 07:50:00',29.0, 35);
CALL sp_seed_session(11, 1,'2026-10-15 22:30:00',11.0,240);   -- 12 (no review: BR-16 demo, older than 14 days)
CALL sp_seed_session(12,17,'2026-10-17 15:30:00',33.0, 35);
CALL sp_seed_session(13, 6,'2026-10-18 11:10:00', 6.4, 90);
CALL sp_seed_session( 2,12,'2026-10-20 18:05:00',33.1, 40);   -- 15
CALL sp_seed_session( 5,12,'2026-10-22 19:20:00',40.0, 45);   -- 16
CALL sp_seed_session( 3, 7,'2026-10-24 09:00:00',10.5, 60);
CALL sp_seed_session( 6, 5,'2026-10-26 17:15:00',62.0, 30);
CALL sp_seed_session(10, 9,'2026-10-28 12:30:00',70.2, 35);
CALL sp_seed_session( 8,12,'2026-10-30 18:40:00',26.0, 30);   -- 20 (customer 8, unpaid #2)
CALL sp_seed_session( 4, 4,'2026-11-02 10:10:00',20.0, 45);
CALL sp_seed_session( 1, 8,'2026-11-03 19:45:00',35.7, 30);
CALL sp_seed_session( 7,11,'2026-11-05 08:30:00',12.0, 60);
CALL sp_seed_session( 2, 3,'2026-11-06 21:10:00',30.8, 35);
CALL sp_seed_session( 5,16,'2026-11-08 14:00:00',40.0, 35);
CALL sp_seed_session(13,10,'2026-11-09 23:05:00', 7.2,120);
CALL sp_seed_session( 9, 4,'2026-11-11 17:30:00',22.5, 50);
CALL sp_seed_session( 6, 3,'2026-11-12 09:45:00',33.5, 35);
CALL sp_seed_session(12,12,'2026-11-14 18:15:00',31.2, 35);   -- 29
CALL sp_seed_session(10, 5,'2026-11-16 13:10:00',58.4, 30);
CALL sp_seed_session( 3,15,'2026-11-18 20:00:00', 9.0, 50);
CALL sp_seed_session( 1, 1,'2026-11-20 06:55:00', 7.0,120);   -- CCS2 inlet on a Type 2 plug (compatibility row 2,1)
CALL sp_seed_session( 8,16,'2026-11-22 12:20:00',35.0, 30);   -- 33 (customer 8, unpaid #3)
CALL sp_seed_session( 2, 9,'2026-11-24 18:50:00',66.0, 30);
CALL sp_seed_session( 5, 8,'2026-11-26 10:30:00',43.5, 30);
CALL sp_seed_session(11, 1,'2026-11-28 19:05:00', 8.4, 70);
CALL sp_seed_session( 6,17,'2026-11-29 21:30:00',33.0, 35);
CALL sp_seed_session(10, 3,'2026-12-01 09:05:00',34.0, 35);
CALL sp_seed_session( 4,13,'2026-12-02 18:20:00',19.5, 45);
CALL sp_seed_session( 7, 2,'2026-12-03 07:40:00',13.3, 40);
CALL sp_seed_session( 1, 5,'2026-12-05 12:45:00',52.0, 28);
CALL sp_seed_session( 2,18,'2026-12-06 17:10:00',30.5, 33);
CALL sp_seed_session( 6,16,'2026-12-08 10:00:00',36.0, 30);   -- 43 (recent, stays Pending)
CALL sp_seed_session( 4, 4,'2026-12-09 19:30:00',21.0, 45);   -- 44 (recent, stays Pending)
CALL sp_seed_session( 1, 3,'2026-12-10 08:15:00',28.0, 30);   -- 45 (recent, stays Pending)

-- ---------- payments: the triggers already created 45 Pending rows ----------
-- one Failed payment (customer 9, wallet)
UPDATE payments SET payment_method_id = 12, status = 'Failed'
 WHERE session_id = (SELECT MIN(s.session_id) FROM charging_sessions s
                     JOIN vehicles v ON v.vehicle_id = s.vehicle_id WHERE v.customer_id = 9);

-- everything older than 8 Dec is Paid with the customer's default method,
-- except customer 8, who keeps exactly 3 unpaid sessions (BR-04 demo)
UPDATE payments p
  JOIN charging_sessions s ON s.session_id = p.session_id
  JOIN vehicles v          ON v.vehicle_id = s.vehicle_id
  JOIN payment_methods pm  ON pm.customer_id = v.customer_id AND pm.is_default = 1 AND pm.is_active = 1
   SET p.payment_method_id = pm.payment_method_id,
       p.status  = 'Paid',
       p.paid_at = DATE_ADD(p.created_at, INTERVAL 10 MINUTE)
 WHERE p.status = 'Pending' AND v.customer_id <> 8 AND s.start_time < '2026-12-08 00:00:00';

-- ---------- 25 reviews (5 low ratings on charger 12 -> v_low_rated_chargers) ----------
CALL sp_seed_review( 8,1,'Cable latch stuck, could not unplug for 20 minutes',3);
CALL sp_seed_review(15,2,'Charging stopped twice, had to restart',5);
CALL sp_seed_review(16,1,'Screen frozen and card reader not working',2);
CALL sp_seed_review(20,2,'Very slow and the cooling fan is loud',4);
CALL sp_seed_review(29,2,'Unreliable again, third bad visit this month',6);
CALL sp_seed_review( 1,5,'Fast and easy',2);
CALL sp_seed_review( 2,4,NULL,5);
CALL sp_seed_review( 3,5,'Very fast, great location',3);
CALL sp_seed_review( 4,4,NULL,8);
CALL sp_seed_review( 5,5,NULL,2);
CALL sp_seed_review( 6,3,'Slow but fine overnight',20);
CALL sp_seed_review( 7,5,'Ultra-fast, 20 minutes only',2);
CALL sp_seed_review( 9,4,NULL,10);
CALL sp_seed_review(10,3,'Okay, queue was long',7);
CALL sp_seed_review(11,5,NULL,4);
CALL sp_seed_review(13,4,NULL,9);
CALL sp_seed_review(14,4,'Quiet and clean',12);
CALL sp_seed_review(17,5,NULL,6);
CALL sp_seed_review(18,5,'Excellent',3);
CALL sp_seed_review(19,4,NULL,15);
CALL sp_seed_review(21,3,'Price a bit high',30);
CALL sp_seed_review(22,5,NULL,2);
CALL sp_seed_review(23,4,NULL,11);
CALL sp_seed_review(24,4,'Good',5);
CALL sp_seed_review(25,5,NULL,3);

-- ---------- 10 maintenance tickets (tickets are always created Open + unassigned) ----------
INSERT INTO maintenance_tickets (charger_id, priority, description, opened_at) VALUES
 (12,'Critical','Connector latch jammed, cable cannot be released', '2026-11-15 08:00:00'),  -- 1  stays Open: SLA breach, unowned
 ( 7,'Medium',  'Display flickers during charging',                '2026-12-01 09:00:00'),  -- 2
 (10,'Low',     'Worn cable sleeve',                               '2026-12-02 10:00:00'),  -- 3
 (14,'Medium',  'RFID reader works intermittently',                '2026-12-03 11:00:00'),  -- 4
 (16,'High',    'Overheating warning on the power module',         '2026-12-04 07:30:00'),  -- 5
 (19,'Low',     'Paint damage on housing',                         '2026-12-05 12:00:00'),  -- 6
 ( 3,'High',    'Payment terminal offline',                        '2026-11-20 10:00:00'),  -- 7
 ( 5,'Critical','Power module failure',                            '2026-11-25 06:00:00'),  -- 8
 (18,'Medium',  'Screen cracked',                                  '2026-12-06 16:00:00'),  -- 9  stays Open
 ( 2,'High',    'Ground-fault trips the breaker',                  '2026-12-08 13:00:00');  -- 10

-- technician 1 receives exactly 5 open tickets (BR-11 limit reached)
UPDATE maintenance_tickets SET status='Assigned', technician_id=1, assigned_at='2026-12-01 14:00:00' WHERE ticket_id=2;
UPDATE maintenance_tickets SET status='Assigned', technician_id=1, assigned_at='2026-12-03 10:00:00' WHERE ticket_id=3;
UPDATE maintenance_tickets SET status='InProgress' WHERE ticket_id=3;
UPDATE maintenance_tickets SET status='Assigned', technician_id=1, assigned_at='2026-12-03 15:00:00' WHERE ticket_id=4;
UPDATE maintenance_tickets SET status='Assigned', technician_id=1, assigned_at='2026-12-04 09:00:00' WHERE ticket_id=5;
UPDATE maintenance_tickets SET status='InProgress' WHERE ticket_id=5;
UPDATE maintenance_tickets SET status='Assigned', technician_id=1, assigned_at='2026-12-05 16:00:00' WHERE ticket_id=6;
-- ticket 7: fully repaired -> charger 3 becomes Available again (BR-09)
UPDATE maintenance_tickets SET status='Assigned', technician_id=2, assigned_at='2026-11-20 12:00:00' WHERE ticket_id=7;
UPDATE maintenance_tickets SET status='InProgress' WHERE ticket_id=7;
UPDATE maintenance_tickets SET status='Resolved', resolved_at='2026-11-21 09:00:00' WHERE ticket_id=7;
-- ticket 8: assigned late (4.5 h > 2 h SLA) and closed
UPDATE maintenance_tickets SET status='Assigned', technician_id=3, assigned_at='2026-11-25 10:30:00' WHERE ticket_id=8;
UPDATE maintenance_tickets SET status='InProgress' WHERE ticket_id=8;
UPDATE maintenance_tickets SET status='Resolved', resolved_at='2026-11-26 16:00:00' WHERE ticket_id=8;
UPDATE maintenance_tickets SET status='Closed' WHERE ticket_id=8;
UPDATE maintenance_tickets SET status='Assigned', technician_id=2, assigned_at='2026-12-08 14:00:00' WHERE ticket_id=10;

-- ---------- clean up and verify ----------
DROP PROCEDURE sp_seed_session;
DROP PROCEDURE sp_seed_review;
SET SQL_SAFE_UPDATES = 1;

SELECT 'customers' AS tbl, COUNT(*) AS n FROM customers UNION ALL
SELECT 'payment_methods', COUNT(*) FROM payment_methods UNION ALL
SELECT 'vehicles', COUNT(*) FROM vehicles UNION ALL
SELECT 'connector_types', COUNT(*) FROM connector_types UNION ALL
SELECT 'connector_compatibility', COUNT(*) FROM connector_compatibility UNION ALL
SELECT 'stations', COUNT(*) FROM stations UNION ALL
SELECT 'charging_types', COUNT(*) FROM charging_types UNION ALL
SELECT 'chargers', COUNT(*) FROM chargers UNION ALL
SELECT 'tariffs', COUNT(*) FROM tariffs UNION ALL
SELECT 'technicians', COUNT(*) FROM technicians UNION ALL
SELECT 'charging_sessions', COUNT(*) FROM charging_sessions UNION ALL
SELECT 'payments', COUNT(*) FROM payments UNION ALL
SELECT 'reviews', COUNT(*) FROM reviews UNION ALL
SELECT 'maintenance_tickets', COUNT(*) FROM maintenance_tickets UNION ALL
SELECT 'status_log (auto)', COUNT(*) FROM status_log;