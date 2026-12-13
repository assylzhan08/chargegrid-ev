USE chargegrid;
-- TC-01 Faulty charger                      -> BR-01
CALL sp_start_session(2, 12, 5000, @s);
-- TC-02 Type 2 inlet on a CCS2 plug         -> BR-02
CALL sp_start_session(3, 17, 5000, @s);
-- TC-03 Emre, 3 unpaid                      -> BR-04
CALL sp_start_session(8, 17, 5000, @s);
-- TC-04 station 5 limit 150 kW              -> third call gives BR-07
CALL sp_start_session(2, 17, 2000, @s1);
CALL sp_start_session(5, 18, 2000, @s2);
CALL sp_start_session(6, 19, 2000, @s3);
CALL sp_stop_session(@s1, 2010);              -- clean up
CALL sp_stop_session(@s2, 2010);
-- TC-05 Critical ticket makes charger Faulty
INSERT INTO maintenance_tickets (charger_id, priority, description) VALUES (1,'Critical','test');
SELECT charger_id, status FROM chargers WHERE charger_id = 1;       -- Faulty
-- TC-06 skip a status                       -> BR-10
UPDATE maintenance_tickets SET status='Resolved' WHERE ticket_id = 9;
-- TC-07 6th ticket for technician 1         -> BR-11
UPDATE maintenance_tickets SET status='Assigned', technician_id=1 WHERE ticket_id = 9;
-- TC-08 delete a session                    -> BR-12
DELETE FROM charging_sessions WHERE session_id = 1;
-- TC-09 4th active method (first insert OK, second fails -> BR-14)
INSERT INTO payment_methods (customer_id, method_type, provider, gateway_token) VALUES (1,'Wallet','PayWallet','tok_x1');
INSERT INTO payment_methods (customer_id, method_type, provider, gateway_token) VALUES (1,'Wallet','PayWallet','tok_x2');
-- TC-10 review older than 14 days           -> BR-16
CALL sp_submit_review(1, 12, 5, NULL);
-- TC-11 rating 2 without a comment          -> 3819
CALL sp_submit_review(1, 45, 2, NULL);
-- TC-12 second Active session for one vehicle -> 1062
CALL sp_start_session(2, 3, 3000, @s1);
INSERT INTO charging_sessions (vehicle_id, charger_id, tariff_id, start_time, meter_start_kwh, status)
VALUES (2, 5, 10, NOW(), 1, 'Active');
CALL sp_stop_session(@s1, 3010);              -- clean up
-- TC-13 overlapping tariff                  -> BR-05
INSERT INTO tariffs (charging_type_id, period, start_hour, end_hour, price_per_kwh, valid_from)
VALUES (3,'OffPeak',0,10,9.000,'2026-06-01');
-- TC-15 SLA view
SELECT * FROM v_sla_breaches;
-- TC-16 delete a station with chargers      -> 1451
DELETE FROM stations WHERE station_id = 1;
-- TC-17 30 kW charger typed AC_NORMAL       -> BR-13
INSERT INTO chargers (station_id, charging_type_id, connector_type_id, serial_no, power_kw, installed_on)
VALUES (1,1,1,'TEST-30KW',30.0,CURDATE());
-- TC-18 other customer's method             -> BR-15
SELECT payment_id INTO @p FROM payments WHERE session_id = 45;
CALL sp_pay_payment(@p, 3);
-- TC-25 double payment (first OK, second -> BR-15 "already completed")
CALL sp_pay_payment(@p, 1);
CALL sp_pay_payment(@p, 1);
-- TC-19 edit a review                       -> BR-18
UPDATE reviews SET rating = 1 WHERE review_id = 1;
-- TC-20 gapless invoice numbers: both SELECTs must show the SAME number
START TRANSACTION; CALL sp_next_invoice_no(@a); SELECT @a AS first_try; ROLLBACK;
CALL sp_next_invoice_no(@b); SELECT @b AS second_try;               -- same value as first_try
-- TC-21 masked views
SELECT * FROM v_customers_masked LIMIT 5;
SELECT * FROM v_payment_methods_masked LIMIT 5;
-- TC-22 audit log
SELECT * FROM status_log ORDER BY log_id DESC LIMIT 10;
-- TC-24 invalid reference                   -> 1452
INSERT INTO vehicles (customer_id, connector_type_id, license_plate, make, model, battery_kwh)
VALUES (999, 1, '99 ZZZ 999', 'X', 'Y', 50);