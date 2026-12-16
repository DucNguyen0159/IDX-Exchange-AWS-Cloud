import os

import pymysql
from flask import Flask, jsonify, request

app = Flask(__name__)

# Same three handbook rows the CSV used to hold. Inserted once if the table is empty,
# because RDS is private and this laptop cannot reach it to load them by hand.
SAMPLE_ROWS = [
    ("R100234", "Sacramento", "3", "2.0", "1450", "450000", "Active"),
    ("R100235", "Fresno", "4", "2.5", "1900", "395000", "Active"),
    ("R100236", "Sacramento", "2", "1.0", "900", "299000", "Pending"),
]

def connect():
    return pymysql.connect(
        host=os.environ["DB_HOST"],
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASSWORD"],
        database=os.environ["DB_NAME"],
        cursorclass=pymysql.cursors.DictCursor,
        autocommit=True,
        connect_timeout=5,
    )

def init_db():
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                CREATE TABLE IF NOT EXISTS properties (
                    L_ListingID VARCHAR(32) PRIMARY KEY,
                    L_City VARCHAR(64),
                    L_Keyword2 VARCHAR(16),
                    LM_Dec_3 VARCHAR(16),
                    LM_Int2_3 VARCHAR(16),
                    L_SystemPrice VARCHAR(16),
                    L_Status VARCHAR(32)
                )
                """
            )
            cur.execute("SELECT COUNT(*) AS n FROM properties")
            if cur.fetchone()["n"] == 0:
                cur.executemany(
                    """
                    INSERT IGNORE INTO properties
                        (L_ListingID, L_City, L_Keyword2, LM_Dec_3, LM_Int2_3, L_SystemPrice, L_Status)
                    VALUES (%s, %s, %s, %s, %s, %s, %s)
                    """,
                    SAMPLE_ROWS,
                )

def load_properties():
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT L_ListingID, L_City, L_Keyword2, LM_Dec_3, LM_Int2_3, L_SystemPrice, L_Status
                FROM properties
                """
            )
            return cur.fetchall()

@app.route("/health")
def health():
    return jsonify(status="ok", version="1.3")

@app.route("/properties")
def list_properties():
    city = request.args.get("city")
    rows = load_properties()
    if city:
        rows = [r for r in rows if r.get("L_City", "").lower() == city.lower()]
    return jsonify(rows[:50])

@app.route("/properties/<listing_id>")
def get_property(listing_id):
    rows = load_properties()
    match = next((r for r in rows if r.get("L_ListingID") == listing_id), None)
    if not match:
        return jsonify(error="not found"), 404
    return jsonify(match)

# Lab 11.1: Fargate has no shell for `stress`; this burns CPU so the CloudWatch alarm can fire.
@app.route("/stress")
def stress():
    import time
    seconds = min(float(request.args.get("seconds", 8)), 30)
    end = time.time() + seconds
    n = 0
    while time.time() < end:
        n += 1
    return jsonify(status="ok", seconds=seconds, loops=n)

if __name__ == "__main__":
    init_db()
    app.run(host="0.0.0.0", port=8080)
