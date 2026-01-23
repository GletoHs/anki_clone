import os
import sqlite3
from pathlib import Path

APP_NAME = "Oboeru"


def _data_dir() -> Path:
    base = os.environ.get("LOCALAPPDATA") or os.environ.get("APPDATA") or str(Path.home())
    p = Path(base) / APP_NAME
    p.mkdir(parents=True, exist_ok=True)
    return p


DB_PATH = _data_dir() / "app.db"


def _migrate_legacy_db_if_needed():
    if DB_PATH.exists():
        return

    legacy = Path(__file__).resolve().parent.parent / "data" / "app.db"
    if legacy.exists():
        try:
            DB_PATH.write_bytes(legacy.read_bytes())
        except Exception:
            pass


def connect():
    _migrate_legacy_db_if_needed()
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON;")
    return conn


def _has_column(conn, table: str, column: str) -> bool:
    rows = conn.execute(f"PRAGMA table_info({table})").fetchall()
    return any(r["name"] == column for r in rows)


def init_db(conn):
    cur = conn.cursor()

    cur.execute("""
        CREATE TABLE IF NOT EXISTS decks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            group_path TEXT NOT NULL DEFAULT '',
            created_at TEXT NOT NULL DEFAULT (datetime('now'))
        )
    """)

    decks_cols = conn.execute("PRAGMA table_info(decks)").fetchall()
    decks_sql = conn.execute("SELECT sql FROM sqlite_master WHERE type='table' AND name='decks'").fetchone()

    needs_rebuild = False
    if decks_sql and decks_sql["sql"]:
        sql_text = decks_sql["sql"]
        # old schema had "name TEXT NOT NULL UNIQUE" (global unique)
        if "name TEXT NOT NULL UNIQUE" in sql_text:
            needs_rebuild = True
        # missing composite unique
        if "UNIQUE" not in sql_text or "group_path" not in sql_text:
            # might be older variants; if it doesn't contain the composite constraint we want, rebuild
            if "UNIQUE(group_path, name)" not in sql_text.replace(" ", ""):
                needs_rebuild = True

    if needs_rebuild:
        cur.execute("""
            CREATE TABLE decks_new (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                group_path TEXT NOT NULL DEFAULT '',
                created_at TEXT NOT NULL DEFAULT (datetime('now')),
                UNIQUE(group_path, name)
            )
        """)
        cur.execute("""
            INSERT INTO decks_new (id, name, group_path, created_at)
            SELECT id, name,
                   COALESCE(group_path, ''),
                   created_at
            FROM decks
        """)
        cur.execute("DROP TABLE decks")
        cur.execute("ALTER TABLE decks_new RENAME TO decks")

    cur.execute("""
        CREATE UNIQUE INDEX IF NOT EXISTS idx_decks_group_name
        ON decks (group_path, name)
    """)

    cur.execute("""
        CREATE TABLE IF NOT EXISTS cards (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            deck_id INTEGER NOT NULL,
            front TEXT NOT NULL,
            back TEXT NOT NULL,
            tags TEXT NOT NULL DEFAULT '',
            created_at TEXT NOT NULL DEFAULT (datetime('now')),
            FOREIGN KEY(deck_id) REFERENCES decks(id) ON DELETE CASCADE
        )
    """)

    cur.execute("""
        CREATE TABLE IF NOT EXISTS reviews (
            card_id INTEGER PRIMARY KEY,
            due TEXT NOT NULL,
            interval_days INTEGER NOT NULL,
            ease REAL NOT NULL,
            reps INTEGER NOT NULL,
            lapses INTEGER NOT NULL,
            learning_step INTEGER NOT NULL DEFAULT 0,
            FOREIGN KEY(card_id) REFERENCES cards(id) ON DELETE CASCADE
        )
    """)

    cur.execute("""
        CREATE TABLE IF NOT EXISTS review_log (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            card_id INTEGER NOT NULL,
            rating INTEGER NOT NULL,
            ts TEXT NOT NULL DEFAULT (datetime('now')),
            FOREIGN KEY(card_id) REFERENCES cards(id) ON DELETE CASCADE
        )
    """)

    cur.execute("""
        CREATE TABLE IF NOT EXISTS settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
        )
    """)

    conn.commit()

