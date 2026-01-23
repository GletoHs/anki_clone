import csv
from io import StringIO
from core.db import connect, init_db


class Repo:
    def __init__(self):
        self.conn = connect()
        init_db(self.conn)

    def deck_overview(self):
        return self.conn.execute("""
            SELECT
              d.id,
              d.name,
              d.group_path,
              COALESCE(SUM(CASE WHEN r.due <= datetime('now') THEN 1 ELSE 0 END), 0) AS due_count,
              COALESCE(SUM(CASE WHEN r.interval_days = 0 THEN 1 ELSE 0 END), 0) AS new_count
            FROM decks d
            LEFT JOIN cards c ON c.deck_id = d.id
            LEFT JOIN reviews r ON r.card_id = c.id
            GROUP BY d.id
            ORDER BY
              CASE WHEN d.group_path = '' THEN 0 ELSE 1 END,
              d.group_path,
              d.name
        """).fetchall()

    def list_groups(self):
        return self.conn.execute("""
            SELECT DISTINCT group_path
            FROM decks
            WHERE group_path <> ''
            ORDER BY group_path
        """).fetchall()

    def create_deck(self, name: str, group_path: str = ""):
        name = (name or "").strip()
        group_path = (group_path or "").strip().strip("/")
        if not name:
            return
        self.conn.execute(
            "INSERT INTO decks(name, group_path) VALUES (?, ?)",
            (name, group_path)
        )
        self.conn.commit()

    def rename_deck(self, deck_id: int, new_name: str):
        new_name = (new_name or "").strip()
        if not new_name:
            return
        self.conn.execute(
            "UPDATE decks SET name=? WHERE id=?",
            (new_name, deck_id)
        )
        self.conn.commit()

    def set_deck_group(self, deck_id: int, group_path: str):
        group_path = (group_path or "").strip().strip("/")
        self.conn.execute(
            "UPDATE decks SET group_path=? WHERE id=?",
            (group_path, deck_id)
        )
        self.conn.commit()

    def delete_deck(self, deck_id: int):
        self.conn.execute("DELETE FROM decks WHERE id=?", (deck_id,))
        self.conn.commit()

    def list_cards(self, deck_id: int, query: str = "", tag: str = ""):
        query = (query or "").strip()
        tag = (tag or "").strip()

        sql = "SELECT id, front, back, tags FROM cards WHERE deck_id=?"
        params = [deck_id]

        if query:
            sql += " AND (front LIKE ? OR back LIKE ? OR tags LIKE ?)"
            q = f"%{query}%"
            params.extend([q, q, q])

        if tag:
            sql += " AND (tags = ? OR tags LIKE ? OR tags LIKE ? OR tags LIKE ?)"
            params.extend([tag, f"{tag},%", f"%,{tag}", f"%,{tag},%"])

        sql += " ORDER BY id DESC"
        return self.conn.execute(sql, tuple(params)).fetchall()

    def create_card(self, deck_id: int, front: str, back: str, tags: str = ""):
        front = (front or "").strip()
        back = (back or "").strip()
        tags = (tags or "").strip()
        if not front or not back:
            return

        cur = self.conn.cursor()
        cur.execute(
            "INSERT INTO cards(deck_id, front, back, tags) VALUES (?, ?, ?, ?)",
            (deck_id, front, back, tags)
        )
        card_id = cur.lastrowid

        cur.execute("""
            INSERT OR REPLACE INTO reviews(card_id, due, interval_days, ease, reps, lapses, learning_step)
            VALUES (?, datetime('now'), 0, 2.5, 0, 0, 0)
        """, (card_id,))
        self.conn.commit()

    def update_card(self, card_id: int, front: str, back: str, tags: str = ""):
        front = (front or "").strip()
        back = (back or "").strip()
        tags = (tags or "").strip()
        if not front or not back:
            return
        self.conn.execute(
            "UPDATE cards SET front=?, back=?, tags=? WHERE id=?",
            (front, back, tags, card_id)
        )
        self.conn.commit()

    def delete_card(self, card_id: int):
        self.conn.execute("DELETE FROM cards WHERE id=?", (card_id,))
        self.conn.commit()

    def export_deck_csv(self, deck_id: int) -> str:
        rows = self.conn.execute(
            "SELECT front, back, tags FROM cards WHERE deck_id=? ORDER BY id ASC",
            (deck_id,)
        ).fetchall()

        out = StringIO()
        writer = csv.writer(out)
        writer.writerow(["front", "back", "tags"])
        for r in rows:
            writer.writerow([r["front"], r["back"], r["tags"]])
        return out.getvalue()

    def import_deck_csv(self, deck_id: int, csv_text: str) -> int:
        csv_text = (csv_text or "").strip()
        if not csv_text:
            return 0

        f = StringIO(csv_text)
        reader = csv.reader(f)
        imported = 0

        first = next(reader, None)
        if first is None:
            return 0

        def is_header(row):
            r = [c.strip().lower() for c in row]
            return "front" in r and "back" in r

        rows_iter = reader
        if not is_header(first):
            rows_iter = [first] + list(reader)

        for row in rows_iter:
            if not row:
                continue
            front = row[0].strip() if len(row) > 0 else ""
            back = row[1].strip() if len(row) > 1 else ""
            tags = row[2].strip() if len(row) > 2 else ""
            if front and back:
                self.create_card(deck_id, front, back, tags)
                imported += 1

        return imported

    def due_cards(self, deck_id: int):
        return self.conn.execute("""
            SELECT c.id, c.front, c.back, c.tags,
                   r.due, r.interval_days, r.ease, r.reps, r.lapses, r.learning_step
            FROM cards c
            JOIN reviews r ON r.card_id = c.id
            WHERE c.deck_id = ? AND r.due <= datetime('now')
            ORDER BY r.due ASC
        """, (deck_id,)).fetchall()

    def new_cards(self, deck_id: int, limit: int = 20):
        return self.conn.execute("""
            SELECT c.id, c.front, c.back, c.tags,
                   r.due, r.interval_days, r.ease, r.reps, r.lapses, r.learning_step
            FROM cards c
            JOIN reviews r ON r.card_id = c.id
            WHERE c.deck_id = ? AND r.interval_days = 0
            ORDER BY c.id ASC
            LIMIT ?
        """, (deck_id, limit)).fetchall()

    def apply_review(self, card_id: int, rating: int):
        row = self.conn.execute("""
            SELECT interval_days, ease, reps, lapses, learning_step
            FROM reviews WHERE card_id=?
        """, (card_id,)).fetchone()

        if row is None:
            self.conn.execute("""
                INSERT OR REPLACE INTO reviews(card_id, due, interval_days, ease, reps, lapses, learning_step)
                VALUES (?, datetime('now'), 0, 2.5, 0, 0, 0)
            """, (card_id,))
            self.conn.commit()
            row = self.conn.execute("""
                SELECT interval_days, ease, reps, lapses, learning_step
                FROM reviews WHERE card_id=?
            """, (card_id,)).fetchone()

        interval = int(row["interval_days"])
        ease = float(row["ease"])
        reps = int(row["reps"])
        lapses = int(row["lapses"])
        learning_step = int(row["learning_step"])

        is_learning = (interval == 0)
        due_offset = "+0 minutes"

        if rating == 0:
            lapses += 1
            reps = 0
            ease = max(1.3, ease - 0.2)
            due_offset = "+10 minutes"
            if is_learning:
                learning_step = 0
        else:
            reps += 1

            if is_learning:
                if rating == 1:
                    ease = max(1.3, ease - 0.15)
                    interval = 1
                    due_offset = "+1 days"
                elif rating == 2:
                    interval = 1
                    due_offset = "+1 days"
                else:
                    ease = ease + 0.1
                    interval = 4
                    due_offset = "+4 days"
                learning_step = 1
            else:
                if rating == 1:
                    ease = max(1.3, ease - 0.15)
                    mult = 1.2
                elif rating == 2:
                    mult = ease
                else:
                    ease = ease + 0.1
                    mult = ease + 0.15

                interval = int(round(max(1, interval * mult)))
                due_offset = f"+{interval} days"

        self.conn.execute("""
            UPDATE reviews
            SET due = datetime('now', ?),
                interval_days = ?,
                ease = ?,
                reps = ?,
                lapses = ?,
                learning_step = ?
            WHERE card_id = ?
        """, (due_offset, interval, ease, reps, lapses, learning_step, card_id))

        self.conn.execute("""
            INSERT INTO review_log(card_id, rating) VALUES (?, ?)
        """, (card_id, rating))

        self.conn.commit()

    def today_review_count(self) -> int:
        row = self.conn.execute("""
            SELECT COUNT(*) AS c
            FROM review_log
            WHERE date(ts) = date('now', 'localtime')
        """).fetchone()
        return int(row["c"]) if row else 0

