"""Serve the LAN demo and its shared orders. Use test credentials only."""
import argparse
import hashlib
import hmac
import json
from contextlib import closing
from datetime import datetime, timezone
import secrets
import sqlite3
import ipaddress
import socket
import time
import threading
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROLES = {"Customer", "Seller", "Courier"}


def digest(password, salt):
    return hashlib.pbkdf2_hmac("sha256", password.encode(), bytes.fromhex(salt), 200_000).hex()


def unread_message(db, order, user):
    if user['role'] == 'Courier' and order['courier'] != user['username']:
        return None
    row = db.execute("""
        SELECT id, sender, body, count(*) OVER () AS unread
        FROM messages WHERE order_id=? AND sender<>?
        AND id>coalesce((SELECT last_id FROM chat_reads WHERE order_id=? AND owner=?),0)
        ORDER BY id DESC LIMIT 1""",
        (order['id'], user['username'], order['id'], user['id'])).fetchone()
    return dict(row) if row else None


def store_addresses():
    addresses = {ipaddress.ip_address(row[4][0]) for row in
                 socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET)}
    return [str(ip) for ip in sorted(addresses, reverse=True)
            if ip.is_private and not (ip.is_loopback or ip.is_link_local or ip.is_unspecified)]


class Handler(SimpleHTTPRequestHandler):
    def _reply(self, status, data):
        body = json.dumps(data).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/api/share-hosts" and ipaddress.ip_address(self.client_address[0]).is_loopback:
            return self._reply(200, {"hosts": store_addresses()})
        if not self.path.startswith("/api/"):
            return super().do_GET()
        self._api()

    def do_POST(self):
        self._api()

    def _api(self):
        try:
            size = int(self.headers.get("Content-Length", 0))
            if not 0 <= size <= 500_000:
                return self._reply(413, {"error": "Request too large"})
            data = json.loads(self.rfile.read(size)) if size else {}
            if not isinstance(data, dict):
                raise ValueError()
            with closing(sqlite3.connect(self.server.database)) as db, db:
                db.row_factory = sqlite3.Row
                db.execute("BEGIN IMMEDIATE")
                status, response = self.dispatch(db, data)
            self._reply(status, response)
        except (ValueError, TypeError, KeyError, OverflowError):
            self._reply(400, {"error": "Invalid request"})
        except sqlite3.Error:
            self._reply(503, {"error": "Database unavailable"})

    def dispatch(self, db, data):
        path = self.path
        if self.command == "POST" and path in {"/api/register", "/api/login"}:
            username = str(data["username"]).strip().lower()
            password = str(data["password"])
            if not 3 <= len(username) <= 80 or not 6 <= len(password) <= 128:
                return 400, {"error": "Check username and password length"}
            row = db.execute("SELECT * FROM users WHERE username=?", (username,)).fetchone()
            if path.endswith("register"):
                role = data["role"]
                if row or role not in ROLES:
                    return 409, {"error": "Username already exists or role is invalid"}
                salt = secrets.token_hex(24)
                db.execute("INSERT INTO users(username, salt, hash, role, name, email) VALUES (?,?,?,?,?,?)",
                           (username, salt, digest(password, salt), role,
                            str(data["name"])[:120], str(data["email"])[:120]))
                return 201, {}
            if not row or not hmac.compare_digest(row["hash"], digest(password, row["salt"])):
                return 401, {"error": "Invalid username or password"}
            token = secrets.token_urlsafe(32)
            db.execute("INSERT INTO sessions VALUES (?,?,?)", (token, row["id"], time.time() + 86400))
            return 200, {"token": token, "user": {"id": row["id"], "username": row["username"],
                         "firstName": row["name"], "email": row["email"], "role": row["role"]}}
        if path == "/api/catalog" and self.command == "GET":
            rows = db.execute("SELECT seller, data FROM catalog ORDER BY product_id")
            return 200, {"products": [
                {"seller": row["seller"], "product": json.loads(row["data"])}
                for row in rows
            ]}
        token = self.headers.get("Authorization", "").removeprefix("Bearer ")
        user = db.execute("""SELECT users.* FROM sessions JOIN users ON users.id=sessions.owner
                             WHERE token=? AND expires>?""", (token, time.time())).fetchone()
        if not user:
            return 401, {"error": "Log in again"}
        if path == "/api/catalog" and self.command == "POST":
            if user["role"] != "Seller":
                return 403, {"error": "Seller role required"}
            product = data["product"]
            product_id, price = product["id"], product["price"]
            if type(product_id) is not int or type(price) not in (int, float) or not 0 <= price <= 1_000_000:
                raise ValueError()
            if product_id <= 0 or type(product["stock"]) is not int or product["stock"] < 0:
                raise ValueError()
            if not isinstance(product["title"], str) or not product["title"].strip():
                raise ValueError()
            for key in ("brand", "category", "description", "thumbnail"):
                if not isinstance(product.get(key, ""), str):
                    raise ValueError()
            if type(product.get("rating", 0)) not in (int, float) or type(product.get("reviewCount", 0)) is not int:
                raise ValueError()
            seller = user["username"]
            owner = db.execute("SELECT seller FROM catalog WHERE product_id=?", (product_id,)).fetchone()
            if owner and owner["seller"] != seller:
                return 409, {"error": "Product belongs to another seller"}
            db.execute("""INSERT INTO catalog VALUES (?,?,?)
                          ON CONFLICT(product_id) DO UPDATE SET data=excluded.data""",
                       (product_id, seller, json.dumps(product)))
            return 200, {}
        if path == "/api/logout" and self.command == "POST":
            db.execute("DELETE FROM sessions WHERE token=?", (token,))
            return 200, {}
        if path == "/api/wallet" and user["role"] == "Customer":
            if self.command == "POST":
                amount = data["cents"]
                if type(amount) is not int or not 100 <= amount <= 100_000:
                    raise ValueError()
                db.execute("UPDATE users SET balance=balance+? WHERE id=?", (amount, user["id"]))
            balance = db.execute("SELECT balance, bonus FROM users WHERE id=?", (user["id"],)).fetchone()
            used = db.execute("SELECT code FROM coupons WHERE owner=?", (user["id"],))
            return 200, {"balance": balance[0], "bonus": balance[1], "used": [row[0] for row in used]}
        if path == "/api/bonus" and self.command == "POST" and user["role"] == "Customer":
            reward = data["reward"]
            if not isinstance(reward, str) or not 1 <= len(reward) <= 100:
                raise ValueError()
            inserted = db.execute("INSERT OR IGNORE INTO rewards VALUES (?,?)", (user["id"], reward))
            if inserted.rowcount:
                db.execute("UPDATE users SET bonus=bonus+1000 WHERE id=?", (user["id"],))
            return 200, {"bonus": db.execute("SELECT bonus FROM users WHERE id=?", (user["id"],)).fetchone()[0]}
        if path == "/api/reviews" and self.command == "GET":
            rows = db.execute("""SELECT reviews.stars, reviews.comment, reviews.target, orders.data
                FROM reviews JOIN orders ON orders.id=reviews.order_id
                WHERE (reviews.target='courier' AND orders.courier=?)
                   OR (reviews.target='seller' AND orders.seller=?)
                ORDER BY reviews.updated DESC LIMIT 100""", (user["username"], user["username"]))
            return 200, {"reviews": [{"stars": row[0], "comment": row[1], "target": row[2],
                                       "summary": json.loads(row[3])["summary"]} for row in rows]}
        if path == "/api/reviews" and self.command == "POST" and user["role"] == "Customer":
            row = db.execute("SELECT * FROM orders WHERE id=? AND buyer=?", (data["id"], user["id"])).fetchone()
            if not row:
                return 404, {"error": "Order missing"}
            order = json.loads(row["data"])
            if not order.get("completedAt"):
                return 409, {"error": "Отзывы доступны после подтверждения доставки"}
            target = data.get("target")
            stars, comment = data.get("stars"), data.get("comment")
            if (target not in ("courier", "seller") or (target == "courier" and not row[target])
                    or type(stars) is not int or not 1 <= stars <= 5
                    or not isinstance(comment, str) or len(comment.strip()) > 500):
                return 400, {"error": "Выберите оценку от 1 до 5"}
            db.execute("""INSERT INTO reviews VALUES (?,?,?,?,?)
                ON CONFLICT(order_id,target) DO UPDATE SET stars=excluded.stars,
                comment=excluded.comment,updated=excluded.updated""",
                (row["id"], target, stars, comment.strip(), time.time()))
            if target == "courier":
                db.execute("UPDATE orders SET rating=? WHERE id=?", (stars, row["id"]))
            return 200, {}
        if path == "/api/sellers" and self.command == "GET":
            return 200, {"sellers": [row[0] for row in db.execute("SELECT username FROM users WHERE role='Seller' ORDER BY username")]}
        if path in {"/api/chat", "/api/delivered", "/api/invite-seller"} and self.command == "POST":
            row = db.execute("SELECT * FROM orders WHERE id=?", (data["id"],)).fetchone()
            if not row:
                return 404, {"error": "Order missing"}
            buyer = user["id"] == row["buyer"]
            courier = user["username"] == row["courier"]
            seller = user["username"] == row["seller"]
            if path == "/api/invite-seller":
                selected = db.execute("SELECT username FROM users WHERE username=? AND role='Seller'", (data["seller"],)).fetchone()
                if not buyer or not selected or row["seller"] is not None or json.loads(row["data"]).get("completedAt"):
                    return 403, {"error": "Seller unavailable"}
                db.execute("UPDATE orders SET seller=? WHERE id=?", (selected[0], row["id"]))
                return 200, {}
            if path == "/api/chat":
                if not (buyer or courier or seller):
                    return 403, {"error": "Access denied"}
                message = data.get("message")
                if message is not None:
                    if not isinstance(message, str) or not 1 <= len(message.strip()) <= 500:
                        raise ValueError()
                    db.execute("INSERT INTO messages(order_id,sender,body) VALUES (?,?,?)",
                               (row["id"], user["username"], message.strip()))
                rows = db.execute("SELECT id,sender,body FROM messages WHERE order_id=? ORDER BY id DESC LIMIT 100", (row["id"],)).fetchall()
                if rows and data.get("visible") is True:
                    db.execute("""INSERT INTO chat_reads(order_id,owner,last_id) VALUES(?,?,?)
                        ON CONFLICT(order_id,owner) DO UPDATE SET last_id=max(last_id,excluded.last_id)""",
                        (row["id"], user["id"], rows[0]["id"]))
                return 200, {"messages": [dict(msg) for msg in reversed(rows)], "seller": row["seller"],
                             "completed": bool(json.loads(row["data"]).get("completedAt"))}
            if not courier:
                return 403, {"error": "Only the assigned courier can complete delivery"}
            order = json.loads(row["data"])
            if order.get("completedAt") is None:
                now = datetime.now(timezone.utc)
                elapsed = (now - datetime.fromisoformat(order["startedAt"])).total_seconds()
                refund = round(order.get("paidCents", round(order["total"] * 100)) * 0.20) if elapsed > order.get("etaSeconds", 400) else 0
                order.update(completedAt=now.isoformat(), refundCents=refund, manualDelivery=True)
                db.execute("UPDATE orders SET data=? WHERE id=?", (json.dumps(order), row["id"]))
                if refund:
                    db.execute("UPDATE users SET balance=balance+? WHERE id=?", (refund, row["buyer"]))
            return 200, {}
        if path == "/api/orders" and self.command == "GET":
            if user["role"] == "Courier":
                rows = db.execute("SELECT * FROM orders WHERE courier IS NULL OR courier=?", (user["username"],))
            elif user["role"] == "Seller":
                rows = db.execute("SELECT * FROM orders WHERE seller=?", (user["username"],))
            else:
                rows = db.execute("SELECT * FROM orders WHERE buyer=?", (user["id"],))
            return 200, {"orders": [{"id": r["id"], "order": json.loads(r["data"]),
                                     "incoming": unread_message(db, r, user),
                                     "courier": r["courier"], "seller": r["seller"], "rating": r["rating"],
                                     "reviews": {review["target"]: {"stars": review["stars"], "comment": review["comment"]}
                                                 for review in db.execute("SELECT target,stars,comment FROM reviews WHERE order_id=?", (r["id"],))}
                                     } for r in rows]}
        if path == "/api/orders" and self.command == "POST" and user["role"] == "Customer":
            order = data["order"]
            if not isinstance(order["route"], list) or not 2 <= len(order["route"]) <= 12000:
                raise ValueError()
            if not isinstance(order["address"], str) or not 1 <= len(order["address"]) <= 160:
                raise ValueError()
            order_id = f'{user["id"]}:{order["arrival"]}'
            if db.execute("SELECT 1 FROM orders WHERE id=?", (order_id,)).fetchone():
                return 201, {}
            total = round(float(order["total"]) * 100)
            if not 0 <= total <= 100_000_000:
                raise ValueError()
            items = data.get("items", [])
            if not isinstance(items, list) or not 1 <= len(items) <= 200:
                raise ValueError()
            sellers = set()
            seen = set()
            subtotal = 0
            updates = []
            for item in items:
                if not isinstance(item, dict) or type(item.get("id")) is not int:
                    raise ValueError()
                if item["id"] in seen or type(item["quantity"]) is not int or item["quantity"] <= 0:
                    raise ValueError()
                seen.add(item["id"])
                if type(item["price"]) not in (int, float) or not 0 <= item["price"] <= 1_000_000:
                    raise ValueError()
                subtotal += item["price"] * item["quantity"]
                product = db.execute("SELECT seller, data FROM catalog WHERE product_id=?",
                                     (item["id"],)).fetchone()
                if product:
                    current = json.loads(product["data"])
                    if item["price"] != current["price"]:
                        return 409, {"error": "Цена изменилась. Вернитесь в корзину и проверьте сумму."}
                    if item["quantity"] > current["stock"]:
                        return 409, {"error": "Недостаточно товара. Проверьте количество в корзине."}
                    current["stock"] -= item["quantity"]
                    updates.append((json.dumps(current), item["id"]))
                    sellers.add(product["seller"])
            if round(subtotal * 100) != total:
                return 409, {"error": "Сумма заказа изменилась. Проверьте корзину."}
            seller = next(iter(sellers)) if len(sellers) == 1 else None
            code = str(data.get("code", "")).strip().upper()
            discounts = {"ARTUR20": 20, "WELCOME10": 10}
            if code and (code not in discounts or db.execute(
                    "SELECT 1 FROM coupons WHERE owner=? AND code=?", (user["id"], code)).fetchone()):
                return 400, {"error": "Промокод недействителен или уже использован"}
            paid = total - total * discounts.get(code, 0) // 100
            if data.get("wallet") is True:
                bonus = min(user["bonus"], paid)
                cash = paid - bonus
                if user["balance"] < cash:
                    return 409, {"error": "Недостаточно средств. Пополните кошелёк в профиле"}
                db.execute("UPDATE users SET balance=balance-?, bonus=bonus-? WHERE id=?", (cash, bonus, user["id"]))
            if code:
                db.execute("INSERT INTO coupons VALUES (?,?)", (user["id"], code))
            db.executemany("UPDATE catalog SET data=? WHERE product_id=?", updates)
            order.update(startedAt=None, awaitingCourier=True, manualDelivery=True,
                         etaSeconds=max(1, min(400, int(order.get("etaSeconds", 400)))),
                         paidCents=paid, total=paid / 100)
            db.execute("INSERT INTO orders(id,buyer,data,seller) VALUES (?,?,?,?)",
                       (order_id, user["id"], json.dumps(order), seller))
            return 201, {}
        if path == "/api/claim" and self.command == "POST" and user["role"] == "Courier":
            row = db.execute("SELECT * FROM orders WHERE id=?", (data["id"],)).fetchone()
            if not row or row["courier"] is not None:
                return 409, {"error": "Order already assigned"}
            order = json.loads(row["data"])
            order["startedAt"] = datetime.now(timezone.utc).isoformat()
            order["manualDelivery"] = True
            db.execute("UPDATE orders SET courier=?, data=? WHERE id=?",
                       (user["username"], json.dumps(order), row["id"]))
            return 200, {}
        if path == "/api/rate" and self.command == "POST" and user["role"] == "Customer":
            stars = data["stars"]
            if type(stars) is not int or not 1 <= stars <= 5:
                raise ValueError()
            row = db.execute("SELECT data FROM orders WHERE id=? AND buyer=? AND courier IS NOT NULL", (data["id"], user["id"])).fetchone()
            if not row or (json.loads(row[0]).get("manualDelivery") and not json.loads(row[0]).get("completedAt")):
                return 409, {"error": "Order has not been completed"}
            db.execute("UPDATE orders SET rating=? WHERE id=? AND buyer=? AND courier IS NOT NULL",
                       (stars, data["id"], user["id"]))
            return 200, {}
        return 404, {"error": "Unknown endpoint"}


def initialize(database):
    database.parent.mkdir(parents=True, exist_ok=True)
    with closing(sqlite3.connect(database)) as db, db:
        db.executescript("""
          CREATE TABLE IF NOT EXISTS users(id INTEGER PRIMARY KEY, username TEXT UNIQUE,
              salt TEXT, hash TEXT, role TEXT, name TEXT, email TEXT);
          CREATE TABLE IF NOT EXISTS sessions(token TEXT PRIMARY KEY, owner INTEGER, expires REAL);
          CREATE TABLE IF NOT EXISTS orders(id TEXT PRIMARY KEY, buyer INTEGER, data TEXT,
              courier TEXT, rating INTEGER);
        """)
        db.executescript("""
          CREATE TABLE IF NOT EXISTS reviews(order_id TEXT, target TEXT, stars INTEGER,
              comment TEXT, updated REAL, PRIMARY KEY(order_id,target));
          CREATE TABLE IF NOT EXISTS coupons(owner INTEGER, code TEXT, PRIMARY KEY(owner,code));
          CREATE TABLE IF NOT EXISTS rewards(owner INTEGER, code TEXT, PRIMARY KEY(owner,code));
          CREATE TABLE IF NOT EXISTS catalog(product_id INTEGER PRIMARY KEY, seller TEXT NOT NULL, data TEXT NOT NULL);
          CREATE TABLE IF NOT EXISTS messages(id INTEGER PRIMARY KEY, order_id TEXT, sender TEXT, body TEXT);
          CREATE INDEX IF NOT EXISTS messages_by_order ON messages(order_id,id);
          CREATE TABLE IF NOT EXISTS chat_reads(order_id TEXT, owner INTEGER, last_id INTEGER,
              PRIMARY KEY(order_id,owner));
        """)
        for table, column, definition in (
            ("users", "balance", "INTEGER NOT NULL DEFAULT 0"),
            ("users", "bonus", "INTEGER NOT NULL DEFAULT 0"),
            ("orders", "seller", "TEXT"),
        ):
            if column not in {row[1] for row in db.execute(f"PRAGMA table_info({table})")}:
                db.execute(f"ALTER TABLE {table} ADD COLUMN {column} {definition}")
        db.execute("INSERT OR IGNORE INTO users(username,salt,hash,role,name,email) VALUES (?,?,?,?,?,?)",
                   ("student@narxoz.kz", "ad12bdc161250673", digest("123456", "ad12bdc161250673"),
                    "Customer", "Student", "student@narxoz.kz"))


def discovery():
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        try:
            sock.bind(("", 8083))
        except OSError:
            print("Discovery unavailable. Enter the PC address manually.", flush=True)
            return
        while True:
            try:
                message, peer = sock.recvfrom(64)
                if message == b"FIND_GADGET_STORE_36" and ipaddress.ip_address(peer[0]).is_private:
                    sock.sendto(b"GADGET_STORE_36", peer)
            except ConnectionResetError:
                continue


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--bind", default="127.0.0.1")
    parser.add_argument("--open-browser", action="store_true")
    parser.add_argument("--port", default=8082, type=int)
    parser.add_argument("--database", required=True, type=Path)
    args = parser.parse_args()
    initialize(args.database)
    root = Path(__file__).resolve().parents[1] / "build" / "web"
    if not (root / "index.html").is_file():
        parser.error(f"Missing web build at {root}")
    with ThreadingHTTPServer((args.bind, args.port), partial(Handler, directory=str(root))) as server:
        server.database = args.database
        if args.bind == "0.0.0.0" and args.port == 8082:
            threading.Thread(target=discovery, daemon=True).start()
        print(f"PC: http://127.0.0.1:{args.port}/Artur777/", flush=True)
        for address in store_addresses():
            print(f"Phone: http://{address}:{args.port}/Artur777/", flush=True)
        print("APK: Find server or enter the IPv4 shown above. Keep this window open.", flush=True)
        if args.open_browser:
            import webbrowser
            webbrowser.open(f"http://127.0.0.1:{args.port}/")
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
