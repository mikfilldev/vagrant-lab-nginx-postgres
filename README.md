# Vagrant Lab — Nginx + PostgreSQL + DNS

Три віртуальні машини: **web1** (Nginx + dashboard), **db1** (PostgreSQL), **dns** (BIND на Oracle Linux).

Домен: `*.lab.vbox` | DNS: `192.168.56.5` (BIND на Oracle Linux 10, додається автоматично)

---

## Структура проекту

```
Vagrant Lab/
├── Vagrantfile
├── web/
│   ├── index.html
│   ├── style.css
│   └── script.js
├── scripts/
│   ├── generate-password.py
│   ├── setup-bind.sh
│   ├── setup-dns.sh
│   ├── setup-nginx.sh
│   └── setup-postgres.sh
├── secrets/
│   └── pg_password.txt
└── README.md
```

---

## Вибір Vagrant box

| Box | Версія | Пакети | Особливості |
|-----|--------|--------|-------------|
| `ubuntu/jammy64` | 22.04 LTS | nginx 1.18, pg 14 | Офіційний від Canonical, найстабільніший, але застарілий |
| **`bento/ubuntu-24.04`** | **24.04 LTS** | **nginx 1.24, pg 16** | **Від Bento (Chef). Свіжі пакети, мінімум зайвого. Найкращий вибір** |
| `generic/ubuntu2404` | 24.04 LTS | те саме | Ще «худіший», може потребувати доналаштування |

**Рекомендація:** `bento/ubuntu-24.04`

---

## 1. Встановити Vagrant

```powershell
winget install Hashicorp.Vagrant
```

Або завантажити з https://www.vagrantup.com/downloads

---

## 2. Генератор пароля для PostgreSQL

`scripts/generate-password.py`:

```python
import secrets
import string

password = secrets.token_urlsafe(20)

with open("secrets/pg_password.txt", "w") as f:
    f.write(password)

print(f"Password: {password}")
print(f"Saved to secrets/pg_password.txt")
```

```bash
mkdir -p secrets
python3 scripts/generate-password.py
```

---

## 3. DNS сервер (BIND на Oracle Linux 10)

Скрипт `scripts/setup-bind.sh` встановлює BIND на Oracle Linux 10 та налаштовує:

- Forward zone `lab.vbox`
- Reverse zone `56.168.192.in-addr.arpa`

### Записи зони

| Ім'я | IP |
|------|----|
| `dns.lab.vbox` | `192.168.56.5` |
| `web1.lab.vbox` | `192.168.56.11` |
| `db1.lab.vbox` | `192.168.56.12` |

### `/etc/named.conf`

```nginx
options {
    listen-on port 53 { any; };
    allow-query     { any; };
    recursion yes;
    forwarders      { 8.8.8.8; 1.1.1.1; };
};

zone "lab.vbox" IN {
    type master;
    file "lab.vbox.zone";
};

zone "56.168.192.in-addr.arpa" IN {
    type master;
    file "56.168.192.zone";
};
```

### Zone file: `/var/named/lab.vbox.zone`

```bind
$TTL 86400
@   IN  SOA dns.lab.vbox. admin.lab.vbox. (
        2025051701
        3600
        900
        604800
        86400 )
    IN  NS  dns.lab.vbox.

dns     IN  A   192.168.56.5
web1    IN  A   192.168.56.11
db1     IN  A   192.168.56.12
```

### Zone file: `/var/named/56.168.192.zone`

```bind
$TTL 86400
@   IN  SOA dns.lab.vbox. admin.lab.vbox. (
        2025051701
        3600
        900
        604800
        86400 )
    IN  NS  dns.lab.vbox.

5   IN  PTR dns.lab.vbox.
11  IN  PTR web1.lab.vbox.
12  IN  PTR db1.lab.vbox.
```

### Розбір zone file

- **`$TTL 1D`** — час життя записів за замовчуванням (1 день)
- **`@`** — скорочення для поточної зони (`lab.vbox.`)
- **`IN`** — клас запису (Internet)
- **`SOA (Start of Authority)`** — головний запис зони:
  - `dns.lab.vbox.` — primary DNS сервер (MNAME)
  - `admin.lab.vbox.` — email адміністратора
  - serial — номер версії (інкрементити при кожній зміні)
  - refresh — як часто перевіряти оновлення
  - retry — як часто повторювати при невдачі
  - expire — через скільки slave перестає відповідати
  - minimum — TTL для негативних відповідей
- **`NS`** — DNS сервер для зони
- **`A`** — мапить ім'я в IPv4
- **`PTR`** — зворотній запис (IP → ім'я)

**Важливо:** FQDN завжди закінчуються крапкою! `dns.lab.vbox.` — правильно.

### Перевірка

```bash
sudo named-checkconf
sudo named-checkzone lab.vbox /var/named/lab.vbox.zone
sudo systemctl enable --now named
```

### Client setup (на кожній VM)

`scripts/setup-dns.sh`:

```bash
#!/bin/bash
resolvectl dns eth1 192.168.56.5
resolvectl domain eth1 lab.vbox
```

---

## 4. Nginx сервер (web1)

`scripts/setup-nginx.sh` встановлює nginx та копіює `web/` до `/var/www/html/`.

### Web Dashboard

Сторінка `http://web1.lab.vbox` з трьома картками статусу:

- **WEB** — перевірка nginx (GET `/`)
- **DB** — перевірка PostgreSQL через health-сервер на `192.168.56.12:8080`
- **DNS** — перевірка резолвінгу через `http://db1.lab.vbox:8080`

Оновлення кожні 10 секунд. Індикатори: зелений (online), жовтий (checking), червоний (offline).

---

## 5. PostgreSQL сервер (db1)

`scripts/setup-postgres.sh` встановлює PostgreSQL, створює користувача `labuser` та базу `labdb`.

Додатково запускає health-сервер на Python (порт 8080), який:
- Відповідає JSON зі статусом PostgreSQL
- Має CORS для запитів з web1
- Перевіряє `pg_isready`

```bash
sudo -u postgres psql -c "\l labdb"
```

---

## 6. Vagrantfile

Vagrantfile автоматично перевіряє доступність DNS на `192.168.56.5:53`:
- Якщо DNS **не відповідає** — створює VM `dns` з Oracle Linux 10 та BIND
- Якщо DNS **працює** — пропускає створення

```ruby
require 'socket'

$dns_available = false
begin
  Socket.tcp("192.168.56.5", 53, connect_timeout: 2) { $dns_available = true }
rescue
  $dns_available = false
end

Vagrant.configure("2") do |config|
  config.vm.box = "bento/ubuntu-24.04"
  pg_password = File.read("secrets/pg_password.txt").strip rescue "changeme"

  unless $dns_available
    config.vm.define "dns" do |dns|
      dns.vm.box = "oraclelinux/10"
      dns.vm.box_url = "https://oracle.github.io/vagrant-projects/boxes/oraclelinux/10.json"
      dns.vm.hostname = "dns"
      dns.vm.network "private_network", ip: "192.168.56.5"
      dns.vm.provider "virtualbox" do |vb|
        vb.memory = 512
        vb.cpus = 1
      end
      dns.vm.provision "shell", path: "scripts/setup-bind.sh"
    end
  end

  config.vm.define "web1" do |web|
    web.vm.hostname = "web1"
    web.vm.network "private_network", ip: "192.168.56.11"
    web.vm.provider "virtualbox" do |vb|
      vb.memory = 1024
      vb.cpus = 1
    end
    web.vm.provision "shell", path: "scripts/setup-dns.sh"
    web.vm.provision "shell", path: "scripts/setup-nginx.sh"
  end

  config.vm.define "db1" do |db|
    db.vm.hostname = "db1"
    db.vm.network "private_network", ip: "192.168.56.12"
    db.vm.provider "virtualbox" do |vb|
      vb.memory = 1024
      vb.cpus = 1
    end
    db.vm.provision "shell", path: "scripts/setup-dns.sh"
    db.vm.provision "shell", path: "scripts/setup-postgres.sh",
      args: [pg_password]
  end
end
```

---

## 7. .gitignore

```gitignore
secrets/
.vagrant/
*.retry
```

---

## 8. Запуск

```bash
# Згенерувати пароль
python3 scripts/generate-password.py

# Запустити VMs
vagrant up

# Перевірити web1
vagrant ssh web1
curl localhost

# Перевірити db1
vagrant ssh db1
sudo -u postgres psql -c "\l labdb"

# Відкрити дашборд у браузері
# http://web1.lab.vbox  (або http://192.168.56.11)
```

---

## Vagrant команди

| Команда | Дія |
|---------|------|
| `vagrant up` | Запустити всі VM |
| `vagrant ssh web1` | SSH до web1 |
| `vagrant halt` | Зупинити всі VM |
| `vagrant destroy` | Видалити всі VM |
| `vagrant status` | Статус VM |
