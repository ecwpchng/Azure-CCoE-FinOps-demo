from fastapi import FastAPI
import os, psycopg2
from psycopg2.extras import RealDictCursor

DB_HOST = os.getenv("DB_HOST")
DB_NAME = os.getenv("DB_NAME", "appdb")
DB_USER = os.getenv("DB_USER")
DB_PASS = os.getenv("DB_PASS")

app = FastAPI(title="AKS FastAPI DB Demo")

def get_conn():
    return psycopg2.connect(
        host=DB_HOST, dbname=DB_NAME, user=DB_USER, password=DB_PASS, connect_timeout=5
    )

@app.get("/health")
def health():
    return {"status": "ok"}

@app.get("/customers")
def customers():
    with get_conn() as conn:
        with conn.cursor(cursor_factory=RealDictCursor) as cur:
            cur.execute("SELECT id, name, tier FROM customers ORDER BY id;")
            rows = cur.fetchall()
    return {"count": len(rows), "items": rows}
