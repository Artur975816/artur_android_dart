# Gadget Store

Учебный магазин техники на Flutter. Покупатель собирает корзину, продавец обновляет цены и остатки, курьер видит новые заказы и подтверждает доставку. Для совместной демонстрации достаточно компьютера с Python и устройств в одной локальной сети.

<p>
  <img src="gadget_store/docs/login.png" width="30%" alt="Вход и демо-режим">
  <img src="gadget_store/docs/catalog.png" width="30%" alt="Каталог с поиском и фильтрами">
  <img src="gadget_store/docs/cart.png" width="30%" alt="Корзина с подсчётом суммы">
</p>

## Быстрый запуск

```sh
cd gadget_store
flutter pub get
flutter run
```

На экране входа нажмите «Демо для покупателя». Для загрузки каталога требуется интернет.

- [Инструкция, зависимости и запуск трёх ролей](gadget_store/README.md)
- [Сценарий защиты и ответы с привязкой к коду](gadget_store/docs/defense.md)
- [Точка входа](gadget_store/lib/main.dart) · [Тесты Flutter](gadget_store/test) · [Сервер SQLite](gadget_store/tools/lan_server.py)
