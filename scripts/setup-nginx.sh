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
