## Local DNS Server (BIND) — lab.vbox

### 1. Встановити пакети

```bash
sudo dnf install -y bind bind-utils
sudo hostnamectl set-hostname dns.lab.vbox
```

### 2. Налаштувати `/etc/named.conf`

```nginx
options {
    listen-on port 53 { 127.0.0.1; 192.168.56.5; };
    listen-on-v6 port 53 { none; };
    allow-query     { localhost; 192.168.56.0/24; };
    recursion yes;
    forwarders      { 8.8.8.8; };
    dnssec-validation no;
};

zone "lab.vbox" IN {
    type master;
    file "lab.vbox.zone";
    allow-update { none; };
};
```

### 3. Створити зону `/var/named/lab.vbox.zone`

```bind
$TTL 1D
@       IN SOA  dns.lab.vbox. admin.lab.vbox. (
                2026051701      ; serial
                1D              ; refresh
                1H              ; retry
                1W              ; expire
                3H )            ; minimum

@       IN      NS      dns.lab.vbox.
dns     IN      A       192.168.56.5
srv1    IN      A       192.168.56.11
srv2    IN      A       192.168.56.12
```

**Розбір zone file:**

- **`$TTL 1D`** — час життя записів за замовчуванням (1 день). Скільки клієнти кешують відповіді перед повторним запитом.

- **`@`** — скорочення для поточної зони (тобто `lab.vbox.`)

- **`IN`** — клас запису (Internet)

- **`SOA (Start of Authority)`** — головний запис зони, обов'язковий:
  - `dns.lab.vbox.` — primary DNS сервер (MNAME)
  - `admin.lab.vbox.` — email адміністратора (перша крапка замінюється на `@` → admin@lab.vbox)
  - `2026051701` — **serial**: номер версії. Інкрементити при кожній зміні зони
  - `1D` — **refresh**: як часто slave сервери мають перевіряти оновлення
  - `1H` — **retry**: як часто повторювати при невдалій спробі оновлення
  - `1W` — **expire**: через скільки slave перестає відповідати, якщо не оновився
  - `3H` — **minimum**: TTL для негативних відповідей (NXDOMAIN)

- **`NS (Name Server)`** — вказує який DNS сервер обслуговує цю зону

- **`A (Address)`** — мапить ім'я хоста в IPv4 адресу

**Важливо:** FQDN (повні імена) завжди закінчуються крапкою!  
`dns.lab.vbox.` (з крапкою) — абсолютне ім'я.  
Без крапки BIND допише назву зони, отримаєш `dns.lab.vbox.lab.vbox.`

### 4. Права доступу + перевірка

```bash
sudo chown named:named /var/named/lab.vbox.zone
sudo restorecon -v /var/named/lab.vbox.zone
sudo named-checkconf
sudo named-checkzone lab.vbox /var/named/lab.vbox.zone
```

### 5. Firewall

```bash
sudo firewall-cmd --add-service=dns --permanent
sudo firewall-cmd --reload
```

### 6. Запустити named

```bash
sudo systemctl enable --now named
sudo systemctl status named
```

### 7. Перевірити

```bash
dig dns.lab.vbox @192.168.56.5
nslookup srv1.lab.vbox 192.168.56.5
```

### 8. Client setup (для інших VM)

```bash
sudo nmcli con mod enp0s3 ipv4.dns 192.168.56.5
sudo nmcli con up enp0s3
```
