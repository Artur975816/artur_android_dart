"""Read-only monitor for the Windows LAN demo."""
import os
import sqlite3
import tkinter as tk
from contextlib import closing
from pathlib import Path
from time import strftime
from tkinter import ttk

database = Path(os.environ["LOCALAPPDATA"]) / "GadgetStoreLan" / "orders.sqlite3"
views = [
    ("Заказы", ("№", "Покупатель", "Сумма, $", "Продавец", "Курьер", "Статус"),
     """SELECT rowid, buyer, printf('%.2f', json_extract(data,'$.total')),
               coalesce(seller,'—'), coalesce(courier,'—'),
               CASE WHEN json_extract(data,'$.completedAt') IS NOT NULL THEN 'Доставлен'
                    WHEN courier IS NULL THEN 'Ждёт курьера' ELSE 'В пути' END
        FROM orders ORDER BY rowid DESC"""),
    ("Правки продавцов", ("ID", "Товар", "Цена, $", "Остаток", "Продавец"),
     """SELECT product_id, json_extract(data,'$.title'),
               printf('%.2f', json_extract(data,'$.price')),
               json_extract(data,'$.stock'), seller FROM catalog ORDER BY product_id"""),
    ("Пользователи", ("ID", "Имя", "Роль"),
     "SELECT id, name, role FROM users ORDER BY id"),
]


def main():
    window = tk.Tk()
    window.title("Gadget Store · SQLite")
    window.geometry("920x430")
    window.minsize(640, 300)
    ttk.Label(window, text="База магазина", font=("Segoe UI", 17, "bold")).pack(
        anchor="w", padx=18, pady=(14, 4))
    ttk.Label(window, text=str(database)).pack(anchor="w", padx=18)
    tabs = ttk.Notebook(window)
    tabs.pack(fill="both", expand=True, padx=18, pady=12)
    status = ttk.Label(window)
    status.pack(anchor="w", padx=18, pady=(0, 12))
    tables = []
    for title, columns, _ in views:
        frame = ttk.Frame(tabs)
        tabs.add(frame, text=title)
        table = ttk.Treeview(frame, columns=columns, show="headings")
        for column in columns:
            table.heading(column, text=column)
            table.column(column, width=210 if column == "Товар" else 95, anchor="center")
        scroll = ttk.Scrollbar(frame, command=table.yview)
        table.configure(yscrollcommand=scroll.set)
        scroll.pack(side="right", fill="y")
        table.pack(fill="both", expand=True)
        tables.append(table)

    previous = {}

    def refresh():
        try:
            with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True,
                                         timeout=0.2)) as connection:
                connection.execute("BEGIN")
                for index, (title, _, query) in enumerate(views):
                    rows = connection.execute(query).fetchall()
                    if previous.get(index) == rows:
                        continue
                    previous[index] = rows
                    table = tables[index]
                    table.delete(*table.get_children())
                    for row in rows:
                        table.insert("", "end", values=row)
                    tabs.tab(index, text=f"{title} ({len(rows)})")
            status.configure(text=f"Только чтение   ·   Обновлено в {strftime('%H:%M:%S')}")
        except sqlite3.Error as error:
            status.configure(text=f"Ошибка чтения базы — {error}")
        window.after(2000, refresh)

    refresh()
    window.mainloop()


if __name__ == "__main__":
    main()
