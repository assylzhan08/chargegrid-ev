# ChargeGrid: EV Charging Network & Maintenance Database
CEN3007 Database Systems I (Fall 2026), Lab 3 final project. Squad 01.

MySQL 8 (InnoDB) database with 16 tables, 9 views, 9 stored procedures and 28 triggers,
plus a Streamlit client that performs real CRUD and shows MySQL errors (1062, 1451, 1452, 3819, BR-xx).

## Requirements
MySQL Server 8.0.16 or newer, MySQL Workbench, Python 3.10 or newer.

## 1. Create the database (MySQL Workbench)
Open each file with File -> Open SQL Script and run it with the lightning-bolt icon, in this order:
1. `sql/01_schema_ddl.sql`          tables, indexes, views
2. `sql/01b_routines_triggers.sql`  procedures and triggers
3. `sql/02_data_seed.sql`           221 seed rows (prints the row counts at the end)
4. `sql/03_business_queries.sql`    Q1-Q8 and practice queries (run one statement at a time with Ctrl+Enter)
5. `sql/04_security.sql`            optional least-privilege account `chargegrid_app`
6. `sql/05_lock_demo.sql`           two-tab SELECT ... FOR UPDATE demonstration
7. `sql/06_verify.sql`              checks that the live schema matches the ERD

Command-line alternative: `mysql -u root -p < sql/01_schema_ddl.sql` (repeat for 01b and 02).
Re-running 01 drops and recreates the `chargegrid` database, which resets everything.

## 2. Run the application
    cd app
    python -m venv .venv
    .venv\Scripts\activate          (macOS/Linux: source .venv/bin/activate)
    pip install -r requirements.txt
    copy .env.example .env          (macOS/Linux: cp .env.example .env)   then edit DB_PASSWORD
    streamlit run app.py
Open http://localhost:8501

## 3. Demo data highlights
- Customer 8 (Emre Celik) has 3 unpaid sessions -> starting a session returns BR-04.
- Technician 1 has 5 open tickets -> a 6th assignment returns BR-11.
- Charger 12 has five low reviews -> listed in `v_low_rated_chargers`.
- Faulty chargers (2, 12, 16) cannot start a session -> BR-01.
- Station 5 (150 kW limit): start chargers 17 and 18 (60 kW each), then 19 (50 kW) -> BR-07.

## Repository layout
    sql/   DDL, routines and triggers, seed data, queries, security, lock demo, verification
    app/   Streamlit source code, requirements.txt, .env.example
    docs/  ERD (erd-final.png), AI audit transcript
