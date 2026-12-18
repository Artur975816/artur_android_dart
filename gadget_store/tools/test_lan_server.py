"""Exercise three independent sessions without touching the user's database."""
import json
import tempfile
import threading
import unittest
from http.client import HTTPConnection
from pathlib import Path

from lan_server import Handler, ThreadingHTTPServer, initialize


class StoreFlow(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.addCleanup(server.server_close)
        self.address = server.server_address
        server.database = Path(folder.name) / "test.sqlite3"
        initialize(server.database)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(server.shutdown)

    def request(self, path, token="", body=None, status=200):
        conn = HTTPConnection(*self.address, timeout=5)
        try:
            conn.request("GET" if body is None else "POST", "/api/" + path,
                         None if body is None else json.dumps(body),
                         {"Authorization": "Bearer " + token})
            response = conn.getresponse()
            data = json.loads(response.read())
            self.assertEqual(response.status, status, data)
            return data
        finally:
            conn.close()

    def account(self, role):
        credentials = dict(username=role.lower(), password="example")
        self.request("register", body=dict(credentials, name=role, email="", role=role), status=201)
        return self.request("login", body=credentials)["token"]

    def test_checkout_to_review(self):
        self.assertIsInstance(self.request("share-hosts")["hosts"], list)
        seller, buyer, courier = map(self.account, ("Seller", "Customer", "Courier"))
        phone = dict(id=121, price=25.5, stock=2, title="Phone")
        self.request("catalog", courier, {"product": phone}, 403)
        self.request("catalog", seller, {"product": phone})
        self.assertEqual(self.request("catalog")["products"][0]["product"], phone)
        order = dict(summary="Phone", total=25.5, route=[[1, 2], [3, 4]], schematic=True,
                     arrival="2026-05-01T12:00:00", address="Demo")
        line = dict(id=121, quantity=1, price=20)
        payload = dict(order=order, items=[line])
        self.request("orders", buyer, payload, 409)
        line.update(price=25.5, quantity=3)
        self.request("orders", buyer, payload, 409)
        line.update(quantity=1)
        order.update(total=1)
        self.request("orders", buyer, payload, 409)
        order.update(total=25.5)
        self.request("orders", buyer, dict(payload, wallet=True), 409)
        self.assertFalse(self.request("orders", courier)["orders"])
        self.request("wallet", buyer, {"cents": 2000})
        self.request("bonus", buyer, {"reward": "demo:10"})
        self.assertEqual(self.request("wallet", buyer)["bonus"], 1000)
        for _ in range(2):
            self.request("orders", buyer, dict(payload, wallet=True), 201)
        self.assertEqual(self.request("wallet", buyer)["balance"], 450)
        self.assertEqual(self.request("wallet", buyer)["bonus"], 0)
        self.assertEqual(self.request("catalog")["products"][0]["product"]["stock"], 1)
        orders = self.request("orders", courier)["orders"]
        self.assertEqual(len(orders), 1)
        ref = dict(id=orders[0]["id"])
        self.assertEqual(self.request("orders", seller)["orders"], orders)
        self.request("chat", buyer, dict(ref, message="Hello"))
        def incoming(token):
            return self.request("orders", token)["orders"][0]["incoming"]
        self.assertIsNone(incoming(courier))
        self.assertIsNone(incoming(buyer))
        self.assertEqual(incoming(seller)["sender"], "customer")
        self.request("claim", courier, ref)
        self.request("claim", courier, ref, 409)
        self.assertEqual(incoming(courier)["unread"], 1)
        self.assertEqual(self.request("chat", courier, dict(ref, visible=True))["messages"][0]["body"], "Hello")
        self.assertIsNone(incoming(courier))
        self.request("chat", courier, dict(ref, message="Here"))
        self.assertEqual(incoming(seller)["unread"], 2)
        self.assertEqual(incoming(buyer)["sender"], "courier")
        self.request("chat", seller, dict(ref, message="Ready", visible=True))
        self.assertEqual(incoming(buyer)["sender"], "seller")
        self.assertIsNone(incoming(seller))
        self.request("reviews", buyer, dict(ref, target="seller", stars=4, comment=""), 409)
        self.request("delivered", seller, ref, 403)
        self.request("delivered", courier, ref)
        self.assertTrue(self.request("orders", buyer)["orders"][0]["order"]["completedAt"])
        self.request("reviews", buyer, dict(ref, target="courier", stars=5, comment="Спасибо"))
        self.assertEqual(self.request("reviews", courier)["reviews"][0]["stars"], 5)
        self.request("reviews", buyer, dict(ref, target="seller", stars=4, comment=""))
        self.assertEqual(self.request("reviews", seller)["reviews"][0]["stars"], 4)
        self.request("logout", courier, {})
        self.request("orders", courier, status=401)


if __name__ == "__main__":
    unittest.main()
