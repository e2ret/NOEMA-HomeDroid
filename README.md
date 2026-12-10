# Установка NOEMA RNSGate FULL в HomeDroid

На обычном Linux шлюз ставится так: клон [NOEMA-RNSGate-FULL](https://github.com/e2ret/NOEMA-RNSGate-FULL), затем `sudo bash install.sh`. Этот текст про телефон с [HomeDroid](https://github.com/sudiptacmd/homedroid). Там Alpine сидит в proot. Нет root Android, нет systemd, нет apt. `install.sh` вызывает apt и systemctl и на этом телефоне обрывается.

Проверено 9 декабря 2026: HomeDroid, Alpine 3.24.2, Python 3.14.11, RNS 1.6.2, lxmf 1.3.2, nomadnet 1.5.2, lxst 0.6.1. Панель отвечает на порту 8081. Клон с GitHub на тот момент был 1.2.2. Номер версии панель читает из `dashboard/app.py`, жёлтый значок обновления считает коммиты позади `origin/main`.

qBittorrent в этот Alpine не ставить: у него тот же порт 8081, что и у панели.

## Два шелла

SSH HomeDroid слушает порт 8022.

```bash
ssh -p 8022 USER@PHONE
```

Приглашение после входа принадлежит Android, пользователь приложения HomeDroid. Команда `alpine` открывает proot. У этого proot в аргументах стоит `--kill-on-exit`: когда команда `alpine -c '...'` заканчивается, она убивает процессы, которые сама запустила. Ставить файлы так можно. Оставлять панель так нельзя.

Долгий процесс запускает `scripts/start-noema.sh` с приглашения SSH, снаружи `alpine`. Скрипт берёт `libproot.so` из карт памяти процесса HomeDroid (`/data/app/dev.homedroid-.../lib/arm64`; после обновления приложения хеш в этом пути меняется). Уже открытая сессия `alpine` для этого не нужна. Свой proot скрипт поднимает без `--kill-on-exit` и вешает отдельный каталог на `/dev/shm`.

## Закинуть скрипты

С Mac, из каталога этого репозитория. Каталог на телефоне это корень Alpine, его видно с Android-шелла.

```bash
ssh -p 8022 USER@PHONE 'mkdir -p /data/user/0/dev.homedroid/files/alpine/root/noema-homedroid'
for f in configure.sh noema-bg.sh patch-dashboard.py start-noema.sh noema-stop.sh; do
  ssh -p 8022 USER@PHONE "cat > /data/user/0/dev.homedroid/files/alpine/root/noema-homedroid/$f" < "scripts/$f"
done
```

## Поставить файлы

В том же SSH:

```text
alpine
```

В приглашении Alpine:

```sh
apk add --no-cache git
git clone https://github.com/e2ret/NOEMA-RNSGate-FULL.git /root/NOEMA-RNSGate-FULL
sh /root/noema-homedroid/configure.sh
exit
```

`configure.sh` доставляет пакеты Alpine (`bash`, `python3`, `py3-pip`, `py3-virtualenv`, `i2pd`, `mosquitto`, `ffmpeg`), собирает `.venv` и ставит в него `rns`, `lxmf`, `lxmfy`, `flask`, `paho-mqtt`, `nomadnet`, `pytz`, `requests`, `geopy`, `pexpect`, `maxminddb`, `waitress`, каталог `noema-voice` и `lxst>=0.6.1` с `numpy` и `psutil`. `bleak` ставится отдельно: на Alpine колесо может не собраться, остальная установка от этого не зависит.

Дальше скрипт раскладывает то, без чего процессы не стартуют:

| Файл | Зачем |
|---|---|
| `/root/.reticulum/config` | AutoInterface, TCP `0.0.0.0:4242`, одна секция `[stamps]` |
| `/etc/noema/bridge.cfg` | мост LXMF на mosquitto `127.0.0.1:1883`, пользователь и пароль пустые |
| `/var/lib/i2pd/tunnels.conf` | серверный туннель `reticulum` на `127.0.0.1:4242` |
| `/root/rBrowser` | копия каталога из клона, waitress слушает 5000 |
| `/etc/reticulum/wardrive_bot.json`, `wardrive_map.json` | сборщик и карта, карта на `0.0.0.0:5001` |
| `/root/dashboard/noema-radio/settings.json` | `url` пустой, станция молчит |
| `/root/dashboard/noema-voice-server.json` | конфиг голосовых комнат из репозитория |
| `/root/noema-bg.sh` | один супервизор на все процессы |

Если `/root/.reticulum/config` уже есть, скрипт не переписывает интерфейсы. Секцию `[stamps]` он заменяет на одну. Вторая секция `[stamps]` в том же файле ломает разбор: RNS пишет `Could not parse the configuration`.

Значения марок: `destination_value = 25`, `destination_cost = 23.5`, `pr_value = 15.8`, `pr_cost = 15.8`. Это дефолт RNS 1.6.2. Узел со значением 8 сосед, у которого порог 23.5, не принимает.

`patch-dashboard.py` правит пять мест в `dashboard/app.py`. BusyBox `hostname` не знает ключ `-I`, а `sh()` панели склеивает stderr в плашку IP, поэтому адрес берётся через UDP `connect` на `10.255.255.255:1` и `getsockname`. Статусы сервисов, i2pd и nomadnet без `systemctl` читаются из `ps`. Память считается как `MemTotal` минус `MemAvailable`. Колонка `used` у `free` прибавляет кэш: на телефоне с 3.5 ГБ это рисовало 96%, когда свободно оставалось около 1.1 ГБ. Кнопки start/stop на странице по-прежнему зовут `systemctl` и здесь ничего не переключают. Включение делает `start-noema.sh`.

`start-noema.sh` не подменяет `/proc/meminfo`. Файл, который HomeDroid подсовывает вместо него, застывший: на проверенном телефоне в нём навсегда было 1536 МБ available. Живая цифра в тот момент была около 1.1 ГБ свободно, занято около 2.5 ГБ из 3.5. Плашка CPU остаётся 0: Android не отдаёт этому приложению `/proc/stat`. Диск 11% это те же 5.0 ГБ из 44.8 ГБ, что HomeDroid показывает на карточке Storage.

## Запустить

Сессия `alpine` закрыта. Приглашение снова Android (`$`). Скрипт не смотрит, запущен ли proot HomeDroid.

```sh
sh /data/user/0/dev.homedroid/files/alpine/root/noema-homedroid/start-noema.sh
```

Скрипт молча выходит, если `sh /root/noema-bg.sh` уже есть в `ps`. Повторный запуск плодит второй i2pd и второй mosquitto.

`/dev` в proot это devfs Android. `mkdir /dev/shm` там отвечает `Permission denied`. Скрипт создаёт `/data/user/0/dev.homedroid/files/alpine/root/shm` с режимом `1777` и биндит его на `/dev/shm`. На Python 3.14 RNS 1.6.2 включает `USE_WORKER_MANAGER`. Воркеры марок берут `multiprocessing` SemLock, а ему нужен этот каталог. В обычной сессии `alpine` каталога нет, и первый анонс падает с `FileNotFoundError`.

`noema-bg.sh` поднимает процессы в таком порядке: i2pd без `--daemon` (с `--daemon` и `&` процесс отваливается вместе с оболочкой), mosquitto на 1883, панель, ожидание `http://127.0.0.1:8081/api/version` до 90 секунд, nomadnet, мост, voice, rbrowser, wardrive bot, карта, radio. Панель должна подняться первой: она держит экземпляр Reticulum, остальные подключаются к нему как клиенты.

Первый старт несколько минут грузит CPU. Это генерация марок, не зависание. В логе панели будет строка про `systemctl`: бинарника нет, процесс от этого не умирает. `install.sh` на старте ещё зовёт `systemctl restart dashboard`. Здесь эта строка тоже появится и тоже ничего не остановит.

Проверка из новой сессии `alpine`:

```sh
python3 -c 'import urllib.request; print(urllib.request.urlopen("http://127.0.0.1:8081/api/version", timeout=5).read().decode()); print(urllib.request.urlopen("http://127.0.0.1:8081/api/services", timeout=5).read().decode())'
```

Первый запуск `start-noema.sh` копирует себя в домашний каталог SSH как `noema-start.sh`, а `noema-stop.sh` рядом как `noema-stop.sh`. Дальше хватает коротких команд.

Остановка, с того же приглашения Android:

```sh
sh noema-stop.sh
```

Скрипт гасит proot, в чьей команде есть `noema-bg.sh`, и процессы панели, моста, nomadnet, voice, rbrowser, wardrive, radio, i2pd и mosquitto. Proot с `--kill-on-exit` и proot с `filex` не трогает: это SSH и файлы HomeDroid.

## Перезагрузка телефона

После выключения телефона NOEMA не стартует. Карточки NOEMA в списке модулей HomeDroid нет: этот список зашит в APK.

Дождитесь, пока откроется приложение HomeDroid. С компьютера:

```sh
ssh -p 8022 USER@PHONE
sh noema-start.sh
```

Без компьютера откройте на телефоне Chrome и адрес `http://127.0.0.1:8800`. Страница **Terminal & SSH**. Нажмите **Phone shell**, затем **Connect**. Приглашение должно быть `$`.

```sh
sh noema-start.sh
```

Приглашение `localhost:~#` это Alpine. В ней этого файла нет, и `exit` закрывает терминал. Кнопка **Alpine Linux** для запуска не нужна. Страница Files скрипт тоже не запускает, только скачивает.

Кнопку панели внутри приложения HomeDroid не нажимайте. Без пакета Android System WebView это окно белое, хотя сервер отвечает. Панель NOEMA тоже открывайте в Chrome: `http://127.0.0.1:8081` или `http://PHONE:8081`. Страница тёмная, около 637 КБ. Белый экран в окне HomeDroid означает, что открылся WebView, а не Chrome.

В браузере, подставив LAN-адрес телефона:

| Что | Куда |
|---|---|
| панель | `http://PHONE:8081` |
| rbrowser | `http://PHONE:5000` |
| карта wardrive | `http://PHONE:5001` |
| Reticulum TCP | `PHONE:4242` |
| консоль i2pd | `http://127.0.0.1:7070` только внутри Alpine |
| MQTT моста | `127.0.0.1:1883` только внутри Alpine |

Радио после старта пишет `off air: no source set`. Поток появится, когда в `/root/dashboard/noema-radio/settings.json` заполнен `url`. ffmpeg уже стоит пакетом Alpine. Чтобы процесс перечитал файл: `sh noema-stop.sh`, затем `sh noema-start.sh`.

Второй `python3 dashboard/app.py` не запускать. Порт 8081 занят, а скрипт супервизора при своём старте посылает SIGTERM уже сидящей панели. Если панель была открыта в переднем плане в `alpine`, эта сессия получит `Received SIGTERM` и вернётся в приглашение. Живая панель при этом та, что в фоне.

## Что этот способ не поднимает

RNode по USB. В proot без root свисток не становится последовательным портом панели. Для радиоузла с RNode остаётся Linux и `install.sh`.

Каталог SDR `lorarx` тоже не собирается: ему нужен `build-essential` и `make`, которых в этой установке нет. Вкладка спектра без этого не показывает пакеты.

Мост говорит с mosquitto на самом телефоне. Брокер Home Assistant подставляется правкой `host`, `username` и `password` в `/etc/noema/bridge.cfg`, затем тем же перезапуском proot.
