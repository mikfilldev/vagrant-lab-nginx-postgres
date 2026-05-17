# Vagrant Lab — Nginx + PostgreSQL + DNS

Three virtual machines: **web1** (Nginx + dashboard), **db1** (PostgreSQL), **dns** (BIND on Oracle Linux).

Domain: `*.lab.vbox` | DNS: `192.168.56.5` (BIND on Oracle Linux 10, provisioned automatically)

---

## Project Structure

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

## Vagrant Box Selection

| Box | Version | Packages | Notes |
|-----|---------|----------|-------|
| `ubuntu/jammy64` | 22.04 LTS | nginx 1.18, pg 14 | Official Canonical, most stable but outdated |
| **`bento/ubuntu-24.04`** | **24.04 LTS** | **nginx 1.24, pg 16** | **From Bento (Chef). Fresh packages, minimal bloat. Recommended** |
| `generic/ubuntu2404` | 24.04 LTS | same | Leaner, may need extra config |

**Recommendation:** `bento/ubuntu-24.04`

---

## 1. Install Vagrant

```powershell
winget install Hashicorp.Vagrant
```

Or download from https://www.vagrantup.com/downloads

---

## 2. PostgreSQL Password Generator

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

## 3. DNS Server (BIND on Oracle Linux 10)

The `scripts/setup-bind.sh` script installs BIND on Oracle Linux 10 and configures:

- Forward zone `lab.vbox`
- Reverse zone `56.168.192.in-addr.arpa`

### Zone Records

| Name | IP |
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

### Zone File Reference

- **`$TTL 1D`** — default record TTL (1 day)
- **`@`** — shorthand for current zone (`lab.vbox.`)
- **`IN`** — record class (Internet)
- **`SOA (Start of Authority)`** — the main zone record:
  - `dns.lab.vbox.` — primary DNS server (MNAME)
  - `admin.lab.vbox.` — admin email
  - serial — version number (increment on every change)
  - refresh — how often to check for updates
  - retry — how often to retry on failure
  - expire — when slave stops answering if not updated
  - minimum — TTL for negative responses
- **`NS`** — name server for the zone
- **`A`** — maps hostname to IPv4
- **`PTR`** — reverse record (IP → name)

**Important:** FQDNs must end with a dot! `dns.lab.vbox.` is correct.

### Verification

```bash
sudo named-checkconf
sudo named-checkzone lab.vbox /var/named/lab.vbox.zone
sudo systemctl enable --now named
```

### Client Setup (on each VM)

`scripts/setup-dns.sh`:

```bash
#!/bin/bash
resolvectl dns eth1 192.168.56.5
resolvectl domain eth1 lab.vbox
```

---

## 4. Nginx Server (web1)

`scripts/setup-nginx.sh` installs nginx, generates a self-signed SSL cert for `*.lab.vbox`, and copies the `web/` directory to `/var/www/html/`.

### HTTPS

- HTTP (80) redirects to HTTPS (443), blocking direct HTTP access
- Self-signed certificate valid for 10 years at `/etc/nginx/ssl/lab.crt`

### Reverse Proxy for Health Checks

To avoid mixed-content issues (HTTPS page → HTTP fetch), nginx proxies all internal requests:

| Browser URL | Upstream | Service |
|-------------|----------|---------|
| `https://web1.lab.vbox/api/health/db` | `http://192.168.56.12:8080/` | DB health check |
| `https://web1.lab.vbox/api/health/dns` | `http://db1.lab.vbox:8080/` (via BIND) | DNS resolution check |
| `https://web1.lab.vbox/api/health/web-metrics` | `http://127.0.0.1:8082/` | web1 system metrics |
| `https://web1.lab.vbox/api/health/db-metrics` | `http://192.168.56.12:8081/` | db1 system + PG metrics |
| `https://web1.lab.vbox/api/health/dns-metrics` | `http://192.168.56.5:8083/` | dns system + BIND metrics |

```nginx
location /api/health/db      { proxy_pass http://192.168.56.12:8080/; }
location /api/health/web-metrics { proxy_pass http://127.0.0.1:8082/; }
location /api/health/db-metrics  { proxy_pass http://192.168.56.12:8081/; }
location /api/health/dns-metrics  {
    resolver 192.168.56.5;
    set $target http://192.168.56.5:8083/;
    proxy_pass $target;
}
```

### Web Dashboard

Open `https://web1.lab.vbox` (or `http://web1.lab.vbox` — redirects to HTTPS) to see a live dashboard with three status cards, each containing system metrics:

- **WEB** — nginx status + RAM/disk/CPU metrics from web1
- **DB** — PostgreSQL status + RAM/disk/CPU/PG metrics from db1
- **DNS** — DNS resolution + RAM/disk/CPU/BIND metrics from dns

Auto-refreshes every 10 seconds. Indicators: green (online), yellow (checking), red (offline).

### Accept the Self-Signed Certificate

Since the certificate is self-signed, your browser will show a warning:

- **Chrome/Edge:** click "Advanced" → "Proceed to web1.lab.vbox (unsafe)"
- **Firefox:** click "Accept the Risk and Continue"

---

## 5. PostgreSQL Server (db1)

`scripts/setup-postgres.sh` installs PostgreSQL, creates user `labuser` and database `labdb`.

It also launches two Python servers:
- **health-server** (port 8080) — returns `{"status":"online","pg_ready":true}` used by WEB card
- **metrics-server** (port 8081) — returns RAM, disk, CPU, PG connections, process count used by DB card

```bash
sudo -u postgres psql -c "\l labdb"
```

### 5.1 Connecting to PostgreSQL from Outside

PostgreSQL listens on `localhost` + `192.168.56.12` (private network only — no port forwarding, no `*`).

#### SSH Bastion Tunnel (from host)

Use `db1` as a jump host:

```bash
# Create a tunnel: host:5433 → db1:localhost:5432
vagrant ssh db1 -- -L 5433:localhost:5432
```

Keep the tunnel open, then in another terminal:

```bash
psql -h localhost -p 5433 -U labuser -d labdb
```

#### Direct from web1 via private network

Since `pg_hba.conf` allows the `192.168.56.0/24` subnet, `web1` can connect directly:

```bash
vagrant ssh web1
psql -h db1.lab.vbox -U labuser labdb
```

#### Why this approach?

| Aspect | Production pattern | Our setup |
|--------|-------------------|-----------|
| No `0.0.0.0` | ✅ | ✅ `localhost,192.168.56.12` |
| No port forward | ✅ | ✅ |
| SSH bastion | ✅ | ✅ `vagrant ssh db1 -L` |
| Network auth | ✅ | ✅ `pg_hba.conf` subnet rule |
| Encrypted in transit | ✅ (TLS) | ⚠️ lab only, no TLS |

---

## 6. Vagrantfile

The Vagrantfile always provisions the `dns` VM with Oracle Linux 10 + BIND

```ruby
Vagrant.configure("2") do |config|
  config.vm.box = "bento/ubuntu-24.04"
  pg_password = File.read("secrets/pg_password.txt").strip rescue "changeme"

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

## 8. Quick Start

```bash
# Generate PostgreSQL password
python3 scripts/generate-password.py

# Start all VMs
vagrant up

# Check web1
vagrant ssh web1
curl localhost

# Check db1
vagrant ssh db1
sudo -u postgres psql -c "\l labdb"

# Open dashboard in browser
# http://web1.lab.vbox  (or http://192.168.56.11)
```

### Host Machine DNS

For the browser to resolve `web1.lab.vbox`, `db1.lab.vbox`, and `dns.lab.vbox` without a local DNS server, add these entries to `C:\Windows\System32\drivers\etc\hosts` (run Notepad as Administrator):

```
192.168.56.5  dns.lab.vbox
192.168.56.11 web1.lab.vbox
192.168.56.12 db1.lab.vbox
```

---

## 9. Verification & Debugging

### 9.1 VM Status

```bash
vagrant status
```

Expected: `web1` running, `db1` running. `dns` running if DNS server was not available before `vagrant up`.

### 9.2 DNS Resolution

```bash
vagrant ssh web1
ping -c1 web1.lab.vbox       # → 192.168.56.11
ping -c1 db1.lab.vbox        # → 192.168.56.12
ping -c1 google.com          # external resolution via forwarders
```

### 9.3 Nginx Check

```bash
vagrant ssh web1
curl -s http://localhost/ | head -10   # should return HTML dashboard
curl -s -o /dev/null -w "%{http_code}" http://localhost/  # → 200
```

### 9.4 Web Dashboard in Browser

- Open `https://web1.lab.vbox` (or `http://web1.lab.vbox` — redirected to HTTPS)
- Accept the self-signed certificate warning in the browser
- You should see 3 cards: WEB (nginx metrics), DB (PG metrics), DNS (BIND metrics)
- All cards should turn green within 10 seconds, metrics should populate

### 9.5 PostgreSQL Check

```bash
vagrant ssh db1
sudo -u postgres psql -c "\l labdb"   # database should exist
sudo -u postgres psql -c "\du"        # user labuser should exist
```

### 9.6 Health-Server Check (from web1)

```bash
vagrant ssh web1
curl -s http://192.168.56.12:8080/ | python3 -m json.tool
```

Expected output:
```json
{
    "status": "online",
    "service": "postgresql",
    "host": "db1.lab.vbox",
    "pg_ready": true
}
```

### 9.7 Browser Shows "Offline" on DB/DNS Cards

If the dashboard shows DB/DNS as Offline, causes can be:

- **Mixed content:** page loaded over HTTPS but JS fetches `http://...` — browser blocks it. Fix: use nginx proxy paths (`/api/health/db`, `/api/health/dns`) as already configured.
- **Self-signed cert not accepted:** some browsers may block fetch if cert is not trusted.
- **VM not running:** check `vagrant status`

After any script change, update the files on web1:

```bash
vagrant ssh web1
sudo cp /vagrant/web/script.js /var/www/html/
```

Then hard-reload the browser page (Ctrl+F5).

### 9.8 Logs

```bash
vagrant ssh web1   && sudo journalctl -u nginx --no-pager -n 20
vagrant ssh db1    && cat /var/log/health-server.log
vagrant ssh dns    && sudo journalctl -u named --no-pager -n 20
```

---

## 10. Troubleshooting & Known Issues

### 10.1 Vagrant Box Not Found (404)

```
The box 'ubuntu/noble64' could not be found or could not be accessed in the remote catalog.
```

**Cause:** Canonical stopped publishing official Vagrant boxes starting from Ubuntu 24.04 (Noble).

**Diagnosis:**

```bash
vagrant status
vagrant box list
```

**Fix:** Use `bento/ubuntu-24.04` (maintained by Chef/Bento).

### 10.2 Vagrantfile Syntax Error

```
Vagrantfile:XX: syntax error, unexpected end
```

**Cause:** Extra or missing `end` in Ruby blocks. Each `do` needs a matching `end`.

**Diagnosis:**

```bash
grep -n "^end$" Vagrantfile
# Count do..end pairs
grep -c " do " Vagrantfile
grep -c "^end$" Vagrantfile
```

**Typical fix:** Remove leftover `end` from a removed `unless`/`if` block.

### 10.3 nginx Not Listening on Port 443

**Diagnosis:**

```bash
vagrant ssh web1
sudo ss -tlnp | grep -E '443|80|8080'
sudo nginx -t
sudo journalctl -u nginx --no-pager -n 20 --no-hostname
```

**Fixes:**
- If 443 missing: `sudo nginx -t && sudo systemctl reload nginx`
- If config error: read the `nginx -t` output and fix the exact line

### 10.4 Dashboard Shows "Error 0" for DB/DNS

**Cause:** `mode: 'no-cors'` in `fetch()` — browser blocks reading the response status.

**Diagnosis:**

```bash
vagrant ssh web1
curl -s http://127.0.0.1:8080/    # should return JSON
# Check script.js for 'no-cors'
grep -n 'no-cors' web/script.js
```

**Fix:** Remove `mode: 'no-cors'` from `fetch()` calls in `web/script.js`.

### 10.5 Dashboard Shows "Offline" After Enabling HTTPS

**Cause:** Mixed Content — browser blocks HTTP fetches from an HTTPS page.

**Diagnosis:** Open browser DevTools (F12) → Console → look for `Mixed Content` errors.

```
Console: Mixed Content: The page at 'https://...' was loaded over HTTPS,
but requested an insecure resource 'http://...'
```

**Fix:** All internal API calls go through nginx reverse proxy (`/api/health/*`) — same-origin, no mixed content.

### 10.6 "Address already in use" on vagrant provision

```
OSError: [Errno 98] Address already in use
```

**Cause:** Old Python metrics/health server still running on the port, new instance can't bind.

**Diagnosis:**

```bash
vagrant ssh web1
ps aux | grep metrics-
cat /var/log/metrics-web.log   # will show the error
```

**Manual fix:**

```bash
sudo pkill -f metrics-web.py 2>/dev/null; sleep 1
sudo nohup python3 /usr/local/bin/metrics-web.py > /var/log/metrics-web.log 2>&1 &
```

**Automatic fix:** `vagrant provision web1` (scripts now include `pkill -f` before launch).

### 10.7 Metrics Show "?" (nginx_conn)

**Cause:** Python metrics server fetches `nginx_status` URL, but HTTP → 301 → HTTPS → SSL error with self-signed cert.

**Diagnosis:**

```bash
vagrant ssh web1
curl -s http://127.0.0.1:8080/nginx_status
# Expected: "Active connections: 1 server accepts handled requests"
curl -s http://127.0.0.1:8082/ | python3 -m json.tool
# Expected: { "nginx_conn": 1, ... }
```

**Fix:** `stub_status` listens on a separate port (`127.0.0.1:8080`) without SSL — no redirect, no cert issue.

### 10.8 Metrics Show "?" (pg_connections)

**Cause:** `psql -U postgres` run from `root` fails peer authentication (root ≠ postgres).

**Diagnosis:**

```bash
vagrant ssh db1
sudo -u postgres psql -Atc "SELECT count(*) FROM pg_stat_activity"
# Expected: a number
curl -s http://127.0.0.1:8081/ | python3 -m json.tool
```

**Fix:** Use `sudo -u postgres psql` in the Python subprocess call.

### 10.9 DNS Resolution Issues

**Diagnosis:**

```bash
vagrant ssh web1
resolvectl dns eth1          # should show 192.168.56.5
resolvectl domain eth1       # should show lab.vbox
ping -c1 web1.lab.vbox       # → 192.168.56.11
ping -c1 db1.lab.vbox        # → 192.168.56.12
dig db1.lab.vbox @192.168.56.5 +short   # → 192.168.56.12
nslookup db1.lab.vbox 192.168.56.5
```

**Fix:** Ensure `setup-dns.sh` ran on each VM, or re-run: `vagrant provision web1 db1`.

### 10.10 Self-Signed Certificate Warning

This is expected in a lab environment. The certificate is self-signed and not trusted by any CA.

**Browser:**
- **Chrome/Edge:** click `Advanced` → `Proceed to web1.lab.vbox (unsafe)`
- **Firefox:** click `Accept the Risk and Continue`

**Permanent fix (add cert to trusted store on Windows):**

```bash
vagrant ssh web1
sudo cat /etc/nginx/ssl/lab.crt   # copy the output
```

Save as `lab.crt`, then as Administrator:

```powershell
certutil -addstore Root lab.crt
```

### 10.11 VM Not Reachable (Ping / HTTP Timeout)

**Cause:** Windows Firewall blocks ICMP (ping) and may block traffic on the VirtualBox Host-Only network.

**Diagnosis:**

```powershell
Test-Connection 192.168.56.11 -Count 2
ping 192.168.56.11
curl -s http://192.168.56.11/ -o /dev/null -w "%{http_code}"
```

**Fix — allow ICMP (PowerShell as Administrator):**

```powershell
New-NetFirewallRule -DisplayName "ICMP allow for VMs" -Protocol ICMPv4 -Enabled True
```

If HTTP still fails, ensure the VirtualBox Host-Only adapter is set to a **Private** network profile:

```powershell
Get-NetConnectionProfile -InterfaceAlias "VirtualBox*"
Set-NetConnectionProfile -InterfaceAlias "VirtualBox*" -NetworkCategory Private
```

---

## Vagrant Commands

| Command | Action |
|---------|--------|
| `vagrant up` | Start all VMs |
| `vagrant ssh web1` | SSH to web1 |
| `vagrant halt` | Stop all VMs |
| `vagrant destroy` | Remove all VMs |
| `vagrant status` | VM status |

---

## Git Remote

```bash
git remote add origin git@github.com:mikfilldev/vagrant-lab-nginx-postgres.git
```
