## Vagrant — два Ubuntu сервери (Nginx + PostgreSQL)

Домен: `*.lab.vbox` | DNS: `192.168.56.5` (BIND на Oracle Linux)

---

### Структура проекту

```
Vagrant Lab/
├── Vagrantfile
├── scripts/
│   ├── generate-password.py
│   ├── setup-dns.sh
│   ├── setup-nginx.sh
│   └── setup-postgres.sh
└── secrets/
    └── pg_password.txt
```

---

### Вибір Vagrant box

| Box | Версія | Пакети | Особливості |
|-----|--------|--------|-------------|
| `ubuntu/jammy64` | 22.04 LTS | nginx 1.18, pg 14 | Офіційний від Canonical, найстабільніший, але застарілий |
| **`bento/ubuntu-24.04`** | **24.04 LTS** | **nginx 1.24, pg 16** | **Від Bento (Chef). Свіжі пакети, мінімум зайвого. Найкращий вибір** |
| `generic/ubuntu2404` | 24.04 LTS | те саме | Ще «худіший», може потребувати доналаштування |

**Рекомендація:** `bento/ubuntu-24.04`

---

### 1. Встановити Vagrant

```powershell
# PowerShell (Administrator)
winget install Hashicorp.Vagrant
```

Або завантажити з https://www.vagrantup.com/downloads

---

### 2. Генератор пароля для PostgreSQL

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

### 3. Налаштування DNS на кожній VM

`scripts/setup-dns.sh`:

```bash
#!/bin/bash
resolvectl dns eth1 192.168.56.5
resolvectl domain eth1 lab.vbox
```

---

### 4. Nginx сервер (srv1)

`scripts/setup-nginx.sh`:

```bash
#!/bin/bash
apt-get update
apt-get install -y nginx

cat > /var/www/html/index.html <<EOF
<!DOCTYPE html>
<html>
<head><title>srv1.lab.vbox</title></head>
<body>
<h1>srv1.lab.vbox — Nginx Server</h1>
<p>IP: 192.168.56.11</p>
</body>
</html>
EOF

systemctl enable --now nginx
```

---

### 5. PostgreSQL сервер (srv2)

`scripts/setup-postgres.sh`:

```bash
#!/bin/bash
PASSWORD=$1

apt-get update
apt-get install -y postgresql

systemctl enable --now postgresql

sudo -u postgres psql <<SQL
CREATE USER labuser WITH PASSWORD '${PASSWORD}';
CREATE DATABASE labdb OWNER labuser;
GRANT ALL PRIVILEGES ON DATABASE labdb TO labuser;
SQL

echo "PostgreSQL ready: user=labuser, db=labdb"
```

---

### 6. Vagrantfile

```ruby
Vagrant.configure("2") do |config|
  config.vm.box = "bento/ubuntu-24.04"

  # Read PostgreSQL password
  pg_password = File.read("secrets/pg_password.txt").strip rescue "changeme"

  # --- srv1: Nginx ---
  config.vm.define "srv1" do |srv|
    srv.vm.hostname = "srv1"
    srv.vm.network "private_network", ip: "192.168.56.11"
    srv.vm.provider "virtualbox" do |vb|
      vb.memory = 1024
      vb.cpus = 1
    end
    srv.vm.provision "shell", path: "scripts/setup-dns.sh"
    srv.vm.provision "shell", path: "scripts/setup-nginx.sh"
  end

  # --- srv2: PostgreSQL ---
  config.vm.define "srv2" do |srv|
    srv.vm.hostname = "srv2"
    srv.vm.network "private_network", ip: "192.168.56.12"
    srv.vm.provider "virtualbox" do |vb|
      vb.memory = 1024
      vb.cpus = 1
    end
    srv.vm.provision "shell", path: "scripts/setup-dns.sh"
    srv.vm.provision "shell", path: "scripts/setup-postgres.sh",
      args: [pg_password]
  end
end
```

---

### 7. .gitignore

```gitignore
secrets/
.vagrant/
*.retry
```

---

### 8. Запуск

```bash
# Згенерувати пароль
python3 scripts/generate-password.py

# Запустити VMs
vagrant up

# Перевірити
vagrant ssh srv1
curl localhost

vagrant ssh srv2
sudo -u postgres psql -c "\l labdb"
```

---

### Vagrant команди

| Команда | Дія |
|---------|------|
| `vagrant up` | Запустити всі VM |
| `vagrant ssh srv1` | SSH до srv1 |
| `vagrant halt` | Зупинити всі VM |
| `vagrant destroy` | Видалити всі VM |
| `vagrant status` | Статус VM |
