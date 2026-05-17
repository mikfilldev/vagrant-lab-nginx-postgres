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

# Listen on localhost + private network
PG_CONF=$(find /etc/postgresql -name postgresql.conf | head -1)
sed -i "s/^#listen_addresses = 'localhost'/listen_addresses = 'localhost,192.168.56.12'/" "$PG_CONF"

# Allow connections from lab network
PG_HBA=$(find /etc/postgresql -name pg_hba.conf | head -1)
echo "host labdb labuser 192.168.56.0/24 md5" >> "$PG_HBA"

systemctl restart postgresql

cat > /usr/local/bin/health-server.py << 'PYEOF'
#!/usr/bin/env python3
import http.server, json, subprocess

class HealthHandler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        pg_status = subprocess.run(
            ["pg_isready", "-q"], capture_output=True
        ).returncode == 0
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps({
            "status": "online" if pg_status else "degraded",
            "service": "postgresql",
            "host": "db1.lab.vbox",
            "pg_ready": pg_status,
        }).encode())

    def log_message(self, *a): pass

http.server.HTTPServer(("0.0.0.0", 8080), HealthHandler).serve_forever()
PYEOF

chmod +x /usr/local/bin/health-server.py
nohup python3 /usr/local/bin/health-server.py > /var/log/health-server.log 2>&1 &

echo "PostgreSQL ready: user=labuser, db=labdb"
