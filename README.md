# Gadget Store

[Технический отчёт](gadget_store/docs/project/README.md) · [Все файлы](gadget_store/docs/project/Files.md) · [Построчный разбор](gadget_store/docs/project/Code.html) · [Презентация на 8 слайдов](gadget_store/docs/project/Gadget-Store.pptx)

Учебный магазин техники на Flutter. Покупатель собирает корзину, продавец обновляет цены и остатки, курьер видит новые заказы и подтверждает доставку. Для совместной демонстрации достаточно компьютера с Python и устройств в одной локальной сети.

<p>
  <img src="gadget_store/docs/login.png" width="30%" alt="Вход и демо-режим">
  <img src="gadget_store/docs/catalog.png" width="30%" alt="Каталог с поиском и фильтрами">
  <img src="gadget_store/docs/cart.png" width="30%" alt="Корзина с подсчётом суммы">
</p>

## Переносной комплект

В готовом ZIP распакуйте папку целиком и откройте **START.cmd**. Инструкции находятся в [START_HERE.txt](START_HERE.txt). Встроенный Python, собранный веб-клиент и APK входят в переносной архив. В Git хранятся исходники. При запуске из Git команда START.cmd использует установленные Flutter и Python для первой сборки.

Для переноса истории из ZIP на другой ноутбук откройте PowerShell в распакованной папке и выполните команды ниже. Они создадут отдельную рабочую папку рядом с комплектом. Для отправки нужна авторизация GitHub.

```powershell
git clone -b 36 .\transfer\branch-36.bundle ..\Store-source
cd ..\Store-source
git remote set-url origin https://github.com/Artur975816/artur_android_dart.git
git push -u origin 36
```

## Быстрый запуск на одном устройстве

```sh
cd gadget_store
flutter pub get
flutter run
```

На экране входа нажмите «Демо для покупателя». Для загрузки каталога требуется интернет.

- [Инструкция, зависимости и запуск трёх ролей](gadget_store/README.md)
- [Сценарий защиты и ответы с привязкой к коду](gadget_store/docs/defense.md)
- [Точка входа](gadget_store/lib/main.dart) · [Тесты Flutter](gadget_store/test) · [Сервер SQLite](gadget_store/tools/lan_server.py)
