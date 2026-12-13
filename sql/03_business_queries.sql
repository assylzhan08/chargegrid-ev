USE chargegrid;

-- Q1: Monthly revenue per charging type with running total and share (CTE + window)
WITH monthly AS (
  SELECT DATE_FORMAT(s.start_time,'%Y-%m') AS ym, ct.name AS charging_type,
         SUM(p.amount) AS revenue, SUM(s.meter_end_kwh - s.meter_start_kwh) AS kwh
  FROM payments p
  JOIN charging_sessions s ON s.session_id = p.session_id
  JOIN chargers c          ON c.charger_id = s.charger_id
  JOIN charging_types ct   ON ct.charging_type_id = c.charging_type_id
  WHERE p.status = 'Paid'
  GROUP BY DATE_FORMAT(s.start_time,'%Y-%m'), ct.name)
SELECT ym, charging_type, revenue, kwh,
       SUM(revenue) OVER (PARTITION BY charging_type ORDER BY ym) AS running_revenue,
       ROUND(100*revenue/SUM(revenue) OVER (PARTITION BY ym),1)   AS pct_of_month
FROM monthly ORDER BY ym, charging_type;

-- Q2: Charger ranking inside each station (LEFT JOIN + RANK)
SELECT st.name AS station, c.serial_no, ct.name AS charging_type,
       COUNT(s.session_id) AS sessions,
       COALESCE(SUM(s.meter_end_kwh - s.meter_start_kwh),0) AS kwh,
       RANK() OVER (PARTITION BY st.station_id
                    ORDER BY COALESCE(SUM(s.meter_end_kwh - s.meter_start_kwh),0) DESC) AS rank_in_station
FROM chargers c
JOIN stations st ON st.station_id = c.station_id
JOIN charging_types ct ON ct.charging_type_id = c.charging_type_id
LEFT JOIN charging_sessions s ON s.charger_id = c.charger_id AND s.status = 'Completed'
GROUP BY st.station_id, st.name, c.charger_id, c.serial_no, ct.name
ORDER BY st.name, rank_in_station;

-- Q3: Customer value and risk (CTE + NTILE)
WITH cust AS (
  SELECT cu.customer_id, cu.full_name,
         COUNT(DISTINCT s.session_id) AS sessions,
         COALESCE(SUM(p.amount),0) AS billed,
         COUNT(CASE WHEN p.status IN ('Pending','Failed') THEN 1 END) AS unpaid_cnt
  FROM customers cu
  LEFT JOIN vehicles v ON v.customer_id = cu.customer_id
  LEFT JOIN charging_sessions s ON s.vehicle_id = v.vehicle_id
  LEFT JOIN payments p ON p.session_id = s.session_id
  GROUP BY cu.customer_id, cu.full_name)
SELECT cust.*, NTILE(4) OVER (ORDER BY billed DESC) AS value_quartile,
       CASE WHEN unpaid_cnt >= 3 THEN 'BLOCKED (BR-04)'
            WHEN unpaid_cnt >= 1 THEN 'WATCH' ELSE 'OK' END AS risk
FROM cust ORDER BY billed DESC;

-- Q4: Technician workload and SLA breaches (CTE + LEFT JOIN + GROUP BY)
WITH wl AS (
  SELECT technician_id, COUNT(*) AS open_tickets
  FROM maintenance_tickets WHERE status IN ('Assigned','InProgress')
  GROUP BY technician_id)
SELECT te.full_name, te.is_active, COALESCE(wl.open_tickets,0) AS open_tickets,
       5 - COALESCE(wl.open_tickets,0) AS free_slots, COUNT(b.ticket_id) AS sla_breaches
FROM technicians te
LEFT JOIN wl ON wl.technician_id = te.technician_id
LEFT JOIN v_sla_breaches b ON b.technician_id = te.technician_id
GROUP BY te.technician_id, te.full_name, te.is_active, wl.open_tickets
ORDER BY open_tickets DESC;


-- Q4b: SLA breaches that nobody owns yet
SELECT * FROM v_sla_breaches WHERE technician_id IS NULL;

-- Q5: Charging cadence per customer (LAG + moving average)
SELECT cu.full_name, s.session_id, s.start_time, sc.energy_kwh,
       DATEDIFF(s.start_time, LAG(s.start_time) OVER w) AS days_since_prev,
       ROUND(AVG(sc.energy_kwh) OVER (PARTITION BY cu.customer_id ORDER BY s.start_time
             ROWS BETWEEN 2 PRECEDING AND CURRENT ROW),1) AS moving_avg_kwh
FROM charging_sessions s
JOIN vehicles v ON v.vehicle_id = s.vehicle_id
JOIN customers cu ON cu.customer_id = v.customer_id
JOIN v_session_cost sc ON sc.session_id = s.session_id
WINDOW w AS (PARTITION BY cu.customer_id ORDER BY s.start_time)
ORDER BY cu.full_name, s.start_time;

-- Q6: Peak vs off-peak by charging type (GROUP BY ... HAVING)
SELECT ct.name AS charging_type, t.period, COUNT(*) AS sessions,
       ROUND(SUM(sc.energy_kwh),1) AS kwh, ROUND(SUM(sc.session_cost),2) AS revenue,
       ROUND(AVG(t.price_per_kwh),3) AS avg_price
FROM v_session_cost sc
JOIN tariffs t ON t.tariff_id = sc.tariff_id
JOIN chargers c ON c.charger_id = sc.charger_id
JOIN charging_types ct ON ct.charging_type_id = c.charging_type_id
GROUP BY ct.name, t.period HAVING COUNT(*) >= 2
ORDER BY ct.name, t.period;

-- Q7: Charger rating versus its station average (CTE + window)
WITH cr AS (
  SELECT c.charger_id, c.serial_no, c.station_id, COUNT(r.review_id) AS n, AVG(r.rating) AS avg_r
  FROM chargers c
  JOIN charging_sessions s ON s.charger_id = c.charger_id
  JOIN reviews r ON r.session_id = s.session_id AND r.status = 'Published'
  GROUP BY c.charger_id, c.serial_no, c.station_id)
SELECT cr.serial_no, cr.n, ROUND(cr.avg_r,2) AS avg_rating,
       ROUND(AVG(cr.avg_r) OVER (PARTITION BY cr.station_id),2) AS station_avg,
       ROUND(cr.avg_r - AVG(cr.avg_r) OVER (PARTITION BY cr.station_id),2) AS delta
FROM cr ORDER BY delta;

-- Q8: Idle chargers in the last 30 days (anti-join)
SELECT c.charger_id, c.serial_no, c.status
FROM chargers c
LEFT JOIN charging_sessions s
       ON s.charger_id = c.charger_id AND s.start_time >= DATE_SUB(NOW(), INTERVAL 30 DAY)
WHERE s.session_id IS NULL;

-- ===== Extra: practice queries for the oral exam (JOIN, GROUP BY/HAVING, LEFT JOIN, filter, DML) =====
-- JOIN: completed sessions with customer, plate, station and cost
SELECT cu.full_name, v.license_plate, st.name AS station, c.serial_no, sc.energy_kwh, sc.session_cost
FROM v_session_cost sc
JOIN charging_sessions s ON s.session_id = sc.session_id
JOIN vehicles v   ON v.vehicle_id = s.vehicle_id
JOIN customers cu ON cu.customer_id = v.customer_id
JOIN chargers c   ON c.charger_id = s.charger_id
JOIN stations st  ON st.station_id = c.station_id;

-- GROUP BY / HAVING: stations with more than 500 revenue (Paid)
SELECT st.name, ROUND(SUM(p.amount),2) AS revenue
FROM payments p JOIN charging_sessions s ON s.session_id = p.session_id
JOIN chargers c ON c.charger_id = s.charger_id JOIN stations st ON st.station_id = c.station_id
WHERE p.status = 'Paid' GROUP BY st.name HAVING SUM(p.amount) > 500;

-- LEFT JOIN: customers who never charged
SELECT cu.full_name FROM customers cu
LEFT JOIN vehicles v ON v.customer_id = cu.customer_id
LEFT JOIN charging_sessions s ON s.vehicle_id = v.vehicle_id
WHERE s.session_id IS NULL;

-- Filtering: available DC chargers >= 50 kW in Istanbul
SELECT c.serial_no, c.power_kw, st.name
FROM chargers c JOIN stations st ON st.station_id = c.station_id
JOIN charging_types ct ON ct.charging_type_id = c.charging_type_id
WHERE c.status = 'Available' AND ct.current_type = 'DC' AND c.power_kw >= 50 AND st.city = 'Istanbul';

-- DML examples
INSERT INTO customers (full_name,email,password_hash) VALUES ('Test User','test.user@mail.com','x');
UPDATE technicians SET is_active = FALSE WHERE technician_id = 6;
DELETE FROM customers WHERE email = 'test.user@mail.com';          -- works: no history
-- DELETE FROM charging_sessions WHERE session_id = 1;               -- ERROR 1644 BR-12
-- DELETE FROM stations WHERE station_id = 1;                        -- ERROR 1451
