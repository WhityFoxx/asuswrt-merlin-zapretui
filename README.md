# ZapretUI Classic 1.0.2 для Asuswrt-Merlin

Ветка `classic` устанавливает [Zapret 1 v72.13](https://github.com/bol-van/zapret/releases/tag/v72.13) с движком `nfqws`. В [main](https://github.com/WhityFoxx/asuswrt-merlin-zapretui/tree/main) остаётся Zapret 2.

## Обновление Classic 1.0.0–1.0.1 и переход с ZapretUI 0.3.x

В 1.0.2 защитная метка nfqws и правило исключения из очереди используют один бит `0x20000000`. На тестовом RT-AX58U трафик из LAN уже имел прежний бит `0x40000000`. Поэтому правила пропускали его мимо nfqws. Обновление не меняет метки Xray и не отключает ускорение роутера.

В EXP и EXP + Discord разрешённые записи speedtest.net используют отдельное правило TLS. В режиме Hostlist only добавьте `speedtest.net` в Included, если нужен и сам домен. Запись `www.speedtest.net` покрывает только эту ветвь. Успешный ответ корневого домена не гарантирует доступ к www или серверам измерения скорости.

Закройте старую вкладку панели и выполните в SSH на роутере под администратором. Нужны ARMv7 или ARM64, Merlin с поддержкой дополнений, включённые пользовательские скрипты JFFS, Entware на USB, iptables с NFQUEUE и connbytes. Установщик проверяет наличие 512 КиБ на JFFS и 10 МиБ на /opt. Работает без mktemp.

```sh
curl -q -fsSL https://raw.githubusercontent.com/WhityFoxx/asuswrt-merlin-zapretui/classic-v1.0.2/install.sh | sh
```

Команда загружает установщик из тега. Он сверяет SHA-256 архива до распаковки. Для проверки только загрузки и хеша используйте `sh -s -- --check` вместо `sh` в конце команды.

1. Установщик проверяет новый движок до остановки старого. При наличии сторонней установки Zapret переход прерывается.
2. Установщик снимает регистрацию управляемой панели, останавливает её движок и сохраняет старые файлы в отдельном каталоге `/opt/share/zapretui-backup.*` на USB. Точный путь появится в терминале. Там находятся `gui`, `engine` и `status`.
3. Переносятся WAN и списки user, exclude и auto. При обновлении Classic сохраняются режим и профиль. При переходе с Zapret 2 стартовый режим — Hostlist only, профиль General. Старые правила Lua остаются в резервной копии. При ошибке перехода установщик пытается восстановить прежнюю версию. Не отключайте питание или USB во время установки.
4. Если старый движок работал, установщик запускает Classic. Иначе откройте **VPN → Zapret 1**, обновите страницу с Ctrl+F5, проверьте Domains → Included и нажмите Start. После перезагрузки роутера запустите движок вручную.

![Панель стратегий](dist/Flowseal.png)

## Возможности и ограничения

- 22 профиля на основе [Flowseal 1.10.4](https://github.com/Flowseal/zapret-discord-youtube/tree/176f56dc3f11ce5915c26abcdde903f93d835b64). Перенесены параметры HTTP, TLS и QUIC для Linux. Списки сайтов задаёт владелец роутера. Правила WinDivert, игровые фильтры, внешние наборы IP и автоматическое обновление файлов из Windows не используются.
- Дополнительные порты Discord включаются отдельно. UDP 19294–19344 и 50000–50100 для Discord и STUN работают без доменного фильтра. По умолчанию обрабатываются TCP 80/443 и UDP 443 для General.
- Редактор поддерживает формат NFQWS_OPT, который генерируют элементы формы, и идентификаторы профилей. Панель проверяет диапазоны и не запускает введённые команды. Сохранённые в браузере профили разделены по движкам.
- Вставка списков, импорт и экспорт TXT, исключения, режимы фильтрации, статистика памяти и очереди. До 256 доменов на одну вставку, до 63 символов в записи.
- Только IPv4. Используются очередь 300 и собственные цепочки zuc_post и zuc_pre. При запуске включается счётчик nf_conntrack_acct, если он отключён. Правила Xray установщик не редактирует. Совместное использование обоих сервисов зависит от маршрутизации.
- Веб-интерфейс использует штатный механизм дополнений Merlin. Статус и домены доступны через /user/zapretui/state.json, поэтому ограничьте доступ к панели роутера доверенными устройствами.
- Протестированы разбор параметров в эмуляторах ARM, интерфейс в Chromium и миграция на стенде с BusyBox. Доступность сайтов зависит от провайдера. Работа на физическом RT-AX58U требует проверки.

## Диагностика

```sh
/opt/share/zapretui/launcher.sh status && echo OK
cat /proc/net/netfilter/nfnetlink_queue
iptables -t mangle -nvL zuc_post
tail -n 25 /tmp/zapretui/service.log
```

Для отключения и снятия регистрации используйте `/jffs/addons/zapretui/zapretui.sh uninstall`. Команда сохраняет файлы и списки. Не ставьте Zapret 2 поверх файлов Classic.

## Сборка

`python build.py` создаёт архив, установщик и автономное превью из локальных файлов. В vendor находятся только нужные данные и бинарные файлы ARM. См. лицензии [bol-van](vendor/LICENSE-zapret.txt) и [Flowseal](vendor/LICENSE-Flowseal.txt).

Для повторного импорта из исходных выпусков поместите [архив Zapret](https://github.com/bol-van/zapret/releases/download/v72.13/zapret-v72.13.tar.gz) в .work/z.tgz и [архив Flowseal](https://codeload.github.com/Flowseal/zapret-discord-youtube/zip/refs/tags/1.10.4) в .work/f.zip и выполните `python import_vendor.py` с Python 3.11+. Проверяются хеши обоих архивов.

Тесты браузера требуют Playwright с Chromium. Для тестов Linux нужны unshare с пользовательскими пространствами имён, статические busybox, qemu-arm-static и qemu-aarch64-static в .work. Запускайте их от обычного пользователя.

```sh
node tests/ui.cjs
node tests/merlin.cjs
bash tests/arm.sh .work
git show v0.3.4:dist/zapretui-0.3.4.tar.gz > .work/old.tgz
git show classic-v1.0.1:dist/zapretui-1.0.1.tar.gz > .work/classic101.tgz
bash tests/migration.sh .work/busybox .work/old.tgz .work/classic101.tgz
```
