import sqlite3

from fastapi import FastAPI
from fastapi.responses import PlainTextResponse

from checker import DB_PATH

app = FastAPI()


@app.get("/health")
def health():
    return {"status": "ok", "version": "auto"}


@app.get("/status")
def status():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    rows = conn.execute("""
        SELECT url, status, code, response_time, checked_at
        FROM checks
        WHERE id IN (SELECT MAX(id) FROM checks GROUP BY url)
    """).fetchall()
    conn.close()
    return [dict(row) for row in rows]


@app.get("/metrics", response_class=PlainTextResponse)
def metrics():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    rows = conn.execute("""
        SELECT url, status, response_time
        FROM checks
        WHERE id IN (SELECT MAX(id) FROM checks GROUP BY url)
    """).fetchall()
    conn.close()

    lines = [
        "# HELP site_up 1 if the site is up, 0 if down",
        "# TYPE site_up gauge",
    ]
    for row in rows:
        value = 1 if row["status"] == "UP" else 0
        lines.append(f'site_up{{url="{row["url"]}"}} {value}')

    lines += [
        "# HELP site_response_seconds Response time of the last check",
        "# TYPE site_response_seconds gauge",
    ]
    for row in rows:
        if row["response_time"] is not None:
            lines.append(f'site_response_seconds{{url="{row["url"]}"}} {row["response_time"]}')

    return "\n".join(lines) + "\n"