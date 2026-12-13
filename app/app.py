"""ChargeGrid - Streamlit client for the chargegrid MySQL database (Lab 3)."""
import hashlib
import os
import secrets

import mysql.connector
import pandas as pd
import streamlit as st
from dotenv import load_dotenv

load_dotenv()
st.set_page_config(page_title="ChargeGrid", layout="wide")

# MySQL error number -> friendly text. 1644 (trigger/procedure SIGNAL, "BR-xx: ...") is shown as is.
FRIENDLY = {
    1062: "Duplicate value: e-mail / plate / serial / token already exists, or this vehicle or charger already has an active session.",
    1451: "Cannot delete: other records depend on this one (audit retention). Archive it instead.",
    1452: "Invalid reference: the related record does not exist.",
    3819: "A value violates a database CHECK constraint (range, rating, dates, meter).",
    1205: "The record is locked by another user. Please retry.",
    1213: "Deadlock detected. Please retry.",
    1142: "Permission denied for this operation (least-privilege account).",
}


# ----------------------------------------------------------------- database helpers
def connect():
    conn = mysql.connector.connect(
        host=os.getenv("DB_HOST", "localhost"), port=int(os.getenv("DB_PORT", "3306")),
        user=os.getenv("DB_USER", "root"), password=os.getenv("DB_PASSWORD", ""),
        database=os.getenv("DB_NAME", "chargegrid"), autocommit=True)
    cur = conn.cursor()
    cur.execute("SET time_zone = '+03:00'")   # Europe/Istanbul: needed for peak / off-peak tariff hours
    cur.close()
    return conn


def df(sql, params=()):
    conn = connect()
    try:
        cur = conn.cursor(dictionary=True)
        cur.execute(sql, params)
        return pd.DataFrame(cur.fetchall())
    finally:
        conn.close()


def run(sql, params=()):
    conn = connect()
    try:
        cur = conn.cursor()
        cur.execute(sql, params)
        cur.close()
        return True, "OK"
    except mysql.connector.Error as e:
        return False, FRIENDLY.get(e.errno) or e.msg
    finally:
        conn.close()


def call(proc, args):
    conn = connect()
    try:
        cur = conn.cursor()
        res = cur.callproc(proc, args)
        cur.close()
        return True, res
    except mysql.connector.Error as e:
        return False, FRIENDLY.get(e.errno) or e.msg
    finally:
        conn.close()


def show(result, ok_text="Done."):
    ok, msg = result
    if ok:
        st.success(ok_text)
    else:
        st.error(msg)


def pick(label, sql, idc, lblc, key, params=()):
    d = df(sql, params)
    if d.empty:
        st.info(f"{label}: no rows available")
        return None
    ids = d[idc].astype(int).tolist()
    names = dict(zip(ids, d[lblc].astype(str)))
    return st.selectbox(label, ids, format_func=lambda k: names[k], key=key)


def hash_pw(pw):
    salt = secrets.token_hex(16)
    return f"pbkdf2${salt}${hashlib.pbkdf2_hmac('sha256', pw.encode(), salt.encode(), 200_000).hex()}"


CUSTOMERS = "SELECT customer_id, CONCAT(customer_id,' - ',full_name) AS lbl FROM customers ORDER BY customer_id"


# ----------------------------------------------------------------- pages
def page_dashboard():
    st.header("Network dashboard (reads the views)")
    c = st.columns(4)
    c[0].metric("Chargers available", int(df("SELECT COUNT(*) FROM chargers WHERE status='Available'").iloc[0, 0]))
    c[1].metric("Chargers faulty", int(df("SELECT COUNT(*) FROM chargers WHERE status='Faulty'").iloc[0, 0]))
    c[2].metric("SLA breaches", int(df("SELECT COUNT(*) FROM v_sla_breaches").iloc[0, 0]))
    c[3].metric("Customers blocked (3+ unpaid)", int(df("SELECT COUNT(*) FROM v_unpaid_by_customer WHERE unpaid_count>=3").iloc[0, 0]))
    st.subheader("Revenue per month (Paid)")
    rev = df("""SELECT DATE_FORMAT(s.start_time,'%Y-%m') AS month, ROUND(SUM(p.amount),2) AS revenue
                FROM payments p JOIN charging_sessions s ON s.session_id = p.session_id
                WHERE p.status='Paid' GROUP BY DATE_FORMAT(s.start_time,'%Y-%m') ORDER BY month""")
    if not rev.empty:
        rev["revenue"] = rev["revenue"].astype(float)
        st.bar_chart(rev.set_index("month"))
    l, r = st.columns(2)
    l.subheader("Station load (v_station_load)")
    l.dataframe(df("SELECT * FROM v_station_load"))
    r.subheader("Low-rated chargers (v_low_rated_chargers)")
    r.dataframe(df("SELECT * FROM v_low_rated_chargers"))
    st.subheader("SLA breaches (v_sla_breaches)")
    st.dataframe(df("SELECT * FROM v_sla_breaches"))
    st.subheader("Unpaid sessions per customer")
    st.dataframe(df("SELECT * FROM v_unpaid_by_customer ORDER BY unpaid_count DESC"))


def page_customers():
    st.header("Customers (CRUD, PII masked)")
    st.dataframe(df("SELECT * FROM v_customers_masked ORDER BY customer_id"))
    t1, t2, t3 = st.tabs(["Create", "Update", "Delete"])
    with t1:
        with st.form("new_customer"):
            name = st.text_input("Full name")
            email = st.text_input("E-mail")
            phone = st.text_input("Phone (optional)")
            pw = st.text_input("Password", type="password")
            if st.form_submit_button("Register"):
                show(run("INSERT INTO customers (full_name,email,password_hash,phone) VALUES (%s,%s,%s,%s)",
                         (name, email, hash_pw(pw), phone or None)), "Customer registered.")
    with t2:
        cid = pick("Customer", CUSTOMERS, "customer_id", "lbl", "cu_upd")
        phone = st.text_input("New phone", key="np")
        if cid and st.button("Update phone"):
            show(run("UPDATE customers SET phone=%s WHERE customer_id=%s", (phone or None, cid)), "Phone updated.")
    with t3:
        cid = pick("Customer", CUSTOMERS, "customer_id", "lbl", "cu_del")
        if cid and st.button("Delete customer"):
            show(run("DELETE FROM customers WHERE customer_id=%s", (cid,)), "Customer deleted.")


def page_vehicles():
    st.header("Vehicles (CRUD)")
    st.dataframe(df("""SELECT v.vehicle_id, cu.full_name, v.license_plate, v.make, v.model, v.battery_kwh, ct.code AS inlet
                       FROM vehicles v JOIN customers cu ON cu.customer_id=v.customer_id
                       JOIN connector_types ct ON ct.connector_type_id=v.connector_type_id ORDER BY v.vehicle_id"""))
    t1, t2 = st.tabs(["Add", "Delete"])
    with t1:
        cid = pick("Owner", CUSTOMERS, "customer_id", "lbl", "veh_owner")
        ctid = pick("Inlet connector", "SELECT connector_type_id, code FROM connector_types", "connector_type_id", "code", "veh_conn")
        plate = st.text_input("License plate")
        make = st.text_input("Make")
        model = st.text_input("Model")
        batt = st.number_input("Battery (kWh)", value=60.0, step=0.1)
        if cid and ctid and st.button("Add vehicle"):
            show(run("INSERT INTO vehicles (customer_id,connector_type_id,license_plate,make,model,battery_kwh) VALUES (%s,%s,%s,%s,%s,%s)",
                     (cid, ctid, plate, make, model, batt)), "Vehicle added.")
    with t2:
        vid = pick("Vehicle", "SELECT vehicle_id, CONCAT(vehicle_id,' - ',license_plate) AS lbl FROM vehicles", "vehicle_id", "lbl", "veh_del")
        if vid and st.button("Delete vehicle"):
            show(run("DELETE FROM vehicles WHERE vehicle_id=%s", (vid,)), "Vehicle deleted.")


def page_sessions():
    st.header("Charger finder and charging sessions")
    types = df("SELECT code FROM charging_types")["code"].tolist()
    f1, f2 = st.columns(2)
    sel_t = f1.multiselect("Charging type", types, default=types)
    sel_s = f2.multiselect("Status", ["Available", "InUse", "Faulty", "Offline"], default=["Available"])
    if sel_t and sel_s:
        pt = ",".join(["%s"] * len(sel_t))
        ps = ",".join(["%s"] * len(sel_s))
        st.dataframe(df(f"""SELECT c.charger_id, st.name AS station, st.city, ct.code AS type, ctr.code AS connector,
                                   c.power_kw, c.status, r.avg_rating
                            FROM chargers c JOIN stations st ON st.station_id=c.station_id
                            JOIN charging_types ct ON ct.charging_type_id=c.charging_type_id
                            JOIN connector_types ctr ON ctr.connector_type_id=c.connector_type_id
                            LEFT JOIN v_charger_rating r ON r.charger_id=c.charger_id
                            WHERE ct.code IN ({pt}) AND c.status IN ({ps}) ORDER BY st.name, c.power_kw""",
                        tuple(sel_t + sel_s)))
    st.subheader("Start a session (sp_start_session)")
    veh = pick("Vehicle", """SELECT v.vehicle_id, CONCAT(v.license_plate,' - ',cu.full_name) AS lbl FROM vehicles v
                             JOIN customers cu ON cu.customer_id=v.customer_id ORDER BY v.vehicle_id""", "vehicle_id", "lbl", "s_veh")
    chg = pick("Charger", "SELECT charger_id, CONCAT(serial_no,' [',status,', ',power_kw,' kW]') AS lbl FROM chargers ORDER BY charger_id",
               "charger_id", "lbl", "s_chg")
    if veh and chg:
        last = df("SELECT COALESCE(MAX(meter_end_kwh),1000) AS m FROM charging_sessions WHERE charger_id=%s", (chg,)).iloc[0, 0]
        meter = st.number_input("Meter start (kWh)", value=float(last), format="%.3f")
        if st.button("Start session"):
            show(call("sp_start_session", (veh, chg, meter, 0)), "Session started: charger is now InUse.")
    st.subheader("Stop a session (sp_stop_session)")
    sid = pick("Active session", """SELECT s.session_id, CONCAT('#',s.session_id,' ',v.license_plate,' on ',c.serial_no) AS lbl
                                    FROM charging_sessions s JOIN vehicles v ON v.vehicle_id=s.vehicle_id
                                    JOIN chargers c ON c.charger_id=s.charger_id WHERE s.status='Active'""", "session_id", "lbl", "s_act")
    if sid:
        m0 = float(df("SELECT meter_start_kwh FROM charging_sessions WHERE session_id=%s", (sid,)).iloc[0, 0])
        m1 = st.number_input("Meter end (kWh)", value=m0 + 10.0, format="%.3f")
        if st.button("Stop session"):
            show(call("sp_stop_session", (sid, m1)), "Session completed: a Pending invoice was created.")
    st.subheader("Latest sessions (with cost from v_session_cost)")
    st.dataframe(df("""SELECT s.session_id, v.license_plate, c.serial_no, s.start_time, s.status, sc.energy_kwh, sc.session_cost
                       FROM charging_sessions s JOIN vehicles v ON v.vehicle_id=s.vehicle_id
                       JOIN chargers c ON c.charger_id=s.charger_id
                       LEFT JOIN v_session_cost sc ON sc.session_id=s.session_id
                       ORDER BY s.session_id DESC LIMIT 20"""))


def page_payments():
    st.header("Payments and invoices")
    cid = pick("Customer", CUSTOMERS, "customer_id", "lbl", "pay_cust")
    if not cid:
        return
    st.dataframe(df("""SELECT invoice_no, issued_at, status, gross_total, net_amount, vat_amount
                       FROM v_invoice WHERE customer_id=%s ORDER BY payment_id DESC""", (cid,)))
    pid = pick("Unpaid invoice", """SELECT p.payment_id, CONCAT(p.invoice_no,' - ',p.amount,' TRY (',p.status,')') AS lbl
                                    FROM payments p JOIN charging_sessions s ON s.session_id=p.session_id
                                    JOIN vehicles v ON v.vehicle_id=s.vehicle_id
                                    WHERE v.customer_id=%s AND p.status IN ('Pending','Failed') ORDER BY p.payment_id""",
               "payment_id", "lbl", "pay_inv", (cid,))
    any_owner = st.checkbox("BR-15 test: allow ANY customer's payment method")
    q = "SELECT payment_method_id, CONCAT(customer_id,' / ',provider,' ',COALESCE(CONCAT('**** ',last4),'(wallet)')) AS lbl FROM payment_methods WHERE is_active=1"
    pm = pick("Payment method", q if any_owner else q + " AND customer_id=%s", "payment_method_id", "lbl", "pay_pm",
              () if any_owner else (cid,))
    if pid and pm and st.button("Pay (sp_pay_payment)"):
        show(call("sp_pay_payment", (pid, pm)), "Payment completed.")
    with st.expander("Add a payment method (BR-14: at most 3 active)"):
        prov = st.text_input("Provider", "Visa")
        token = st.text_input("Gateway token", "tok_new_0001")
        last4 = st.text_input("Last 4 digits", "1111")
        exp = st.date_input("Expiry date")
        if st.button("Add method"):
            show(run("""INSERT INTO payment_methods (customer_id,method_type,provider,gateway_token,last4,expiry_date,is_default,is_active)
                        VALUES (%s,'Card',%s,%s,%s,%s,0,1)""", (cid, prov, token, last4, exp)), "Method added.")


def page_reviews():
    st.header("Reviews")
    cid = pick("Customer", CUSTOMERS, "customer_id", "lbl", "rv_cust")
    sid = pick("Completed session without a review", """SELECT s.session_id, CONCAT('#',s.session_id,' ',c.serial_no,' ',s.start_time) AS lbl
                   FROM charging_sessions s JOIN vehicles v ON v.vehicle_id=s.vehicle_id
                   JOIN chargers c ON c.charger_id=s.charger_id
                   LEFT JOIN reviews r ON r.session_id=s.session_id
                   WHERE v.customer_id=%s AND s.status='Completed' AND r.review_id IS NULL ORDER BY s.start_time DESC""",
               "session_id", "lbl", "rv_sess", (cid,)) if cid else None
    rating = st.slider("Rating", 1, 5, 5)
    comment = st.text_area("Comment (required for 1 or 2 stars)")
    if cid and sid and st.button("Submit review (sp_submit_review)"):
        show(call("sp_submit_review", (cid, sid, rating, comment)), "Review published.")
    st.dataframe(df("""SELECT r.review_id, c.serial_no, r.rating, r.comment, r.status, r.created_at
                       FROM reviews r JOIN charging_sessions s ON s.session_id=r.session_id
                       JOIN chargers c ON c.charger_id=s.charger_id ORDER BY r.review_id DESC LIMIT 30"""))
    rid = pick("Moderate review", "SELECT review_id, CONCAT('#',review_id,' (',rating,' stars)') AS lbl FROM reviews WHERE status='Published'",
               "review_id", "lbl", "rv_hide")
    if rid and st.button("Hide review"):
        show(run("UPDATE reviews SET status='Hidden' WHERE review_id=%s", (rid,)), "Review hidden.")


ORDER = ["Open", "Assigned", "InProgress", "Resolved", "Closed"]


def page_tickets():
    st.header("Maintenance tickets")
    st.dataframe(df("""SELECT t.ticket_id, c.serial_no, t.priority, t.status, te.full_name AS technician,
                              t.opened_at, t.assigned_at, t.resolved_at
                       FROM maintenance_tickets t JOIN chargers c ON c.charger_id=t.charger_id
                       LEFT JOIN technicians te ON te.technician_id=t.technician_id ORDER BY t.ticket_id DESC"""))
    a, b, c3 = st.tabs(["Open ticket", "Assign technician", "Change status"])
    with a:
        chg = pick("Charger", "SELECT charger_id, CONCAT(serial_no,' [',status,']') AS lbl FROM chargers", "charger_id", "lbl", "tk_chg")
        prio = st.selectbox("Priority", ["Low", "Medium", "High", "Critical"])
        desc = st.text_area("Description")
        if chg and st.button("Open ticket"):
            show(run("INSERT INTO maintenance_tickets (charger_id,priority,description) VALUES (%s,%s,%s)", (chg, prio, desc)),
                 "Ticket opened (High/Critical sets the charger to Faulty).")
    with b:
        tid = pick("Open ticket", "SELECT ticket_id, CONCAT('#',ticket_id,' ',priority) AS lbl FROM maintenance_tickets WHERE status='Open'",
                   "ticket_id", "lbl", "tk_open")
        tech = pick("Technician", "SELECT technician_id, CONCAT(full_name, IF(is_active,'',' (inactive)')) AS lbl FROM technicians",
                    "technician_id", "lbl", "tk_tech")
        if tid and tech and st.button("Assign"):
            show(run("UPDATE maintenance_tickets SET status='Assigned', technician_id=%s WHERE ticket_id=%s", (tech, tid)), "Technician assigned.")
    with c3:
        tid = pick("Ticket", "SELECT ticket_id, CONCAT('#',ticket_id,' ',status) AS lbl FROM maintenance_tickets WHERE status NOT IN ('Open','Closed')",
                   "ticket_id", "lbl", "tk_adv")
        if tid:
            cur = df("SELECT status FROM maintenance_tickets WHERE ticket_id=%s", (tid,)).iloc[0, 0]
            new = st.selectbox("New status (try skipping a step to see BR-10)", ORDER, index=min(ORDER.index(cur) + 1, 4))
            if st.button("Change status"):
                show(run("UPDATE maintenance_tickets SET status=%s WHERE ticket_id=%s", (new, tid)), "Status changed.")


def page_network():
    st.header("Network management")
    st.dataframe(df("SELECT * FROM stations ORDER BY station_id"))
    t1, t2, t3 = st.tabs(["Add station", "Delete station", "Add charger"])
    with t1:
        name = st.text_input("Station name")
        addr = st.text_input("Address")
        city = st.text_input("City")
        cap = st.number_input("Max capacity (kW)", value=200.0, step=10.0)
        if st.button("Add station"):
            show(run("INSERT INTO stations (name,address,city,max_capacity_kw) VALUES (%s,%s,%s,%s)", (name, addr, city, cap)), "Station added.")
    with t2:
        sid = pick("Station", "SELECT station_id, CONCAT(station_id,' - ',name) AS lbl FROM stations", "station_id", "lbl", "st_del")
        if sid and st.button("Delete station"):
            show(run("DELETE FROM stations WHERE station_id=%s", (sid,)), "Station deleted.")
    with t3:
        sid = pick("Station", "SELECT station_id, name FROM stations", "station_id", "name", "ch_st")
        ctid = pick("Charging type", "SELECT charging_type_id, CONCAT(code,' (',min_power_kw,'-',max_power_kw,' kW)') AS lbl FROM charging_types",
                    "charging_type_id", "lbl", "ch_ct")
        coid = pick("Connector", "SELECT connector_type_id, code FROM connector_types", "connector_type_id", "code", "ch_co")
        serial = st.text_input("Serial number")
        power = st.number_input("Power (kW)", value=7.4, step=0.1)
        if sid and ctid and coid and st.button("Add charger"):
            show(run("""INSERT INTO chargers (station_id,charging_type_id,connector_type_id,serial_no,power_kw,installed_on)
                        VALUES (%s,%s,%s,%s,%s,CURDATE())""", (sid, ctid, coid, serial, power)), "Charger added (BR-13 validated).")


VIEWS = ["v_session_cost", "v_invoice", "v_unpaid_by_customer", "v_station_load", "v_sla_breaches", "v_charger_rating",
         "v_low_rated_chargers", "v_customers_masked", "v_payment_methods_masked"]


def page_audit():
    st.header("Audit and views")
    name = st.selectbox("View", VIEWS)          # whitelist: safe to place in SQL
    st.dataframe(df(f"SELECT * FROM {name}"))
    st.subheader("status_log (append-only)")
    st.dataframe(df("SELECT * FROM status_log ORDER BY log_id DESC LIMIT 50"))


PAGES = {"Dashboard": page_dashboard, "Customers": page_customers, "Vehicles": page_vehicles,
         "Chargers and sessions": page_sessions, "Payments": page_payments, "Reviews": page_reviews,
         "Maintenance": page_tickets, "Network": page_network, "Audit and views": page_audit}

st.sidebar.title("ChargeGrid")
choice = st.sidebar.radio("Menu", list(PAGES))
try:
    PAGES[choice]()
except mysql.connector.Error as err:
    st.error(f"Database problem: {err}")