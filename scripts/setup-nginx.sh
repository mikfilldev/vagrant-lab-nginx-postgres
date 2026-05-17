#!/bin/bash
apt-get update
apt-get install -y nginx openssl

# Self-signed cert for *.lab.vbox
mkdir -p /etc/nginx/ssl
openssl req -x509 -nodes -days 3650 -newkey rsa:2048 \
  -keyout /etc/nginx/ssl/lab.key \
  -out /etc/nginx/ssl/lab.crt \
  -subj "/CN=*.lab.vbox/O=Vagrant Lab/C=UA" \
  -addext "subjectAltName=DNS:*.lab.vbox,DNS:web1.lab.vbox,DNS:db1.lab.vbox,DNS:dns.lab.vbox"

cat > /etc/nginx/sites-available/default << 'NGINX'
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;
    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl default_server;
    listen [::]:443 ssl default_server;
    server_name _;

    ssl_certificate     /etc/nginx/ssl/lab.crt;
    ssl_certificate_key /etc/nginx/ssl/lab.key;

    root /var/www/html;
    index index.html;

    location / {
        try_files $uri $uri/ =404;
    }

    location /api/health/db {
        proxy_pass http://192.168.56.12:8080/;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }

    location /api/health/dns {
        resolver 192.168.56.5 valid=10s;
        set $dns_target http://db1.lab.vbox:8080/;
        proxy_pass $dns_target;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }

    location /api/health/sys {
        proxy_pass http://192.168.56.12:8081/;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }
}
NGINX

cp -r /vagrant/web/* /var/www/html/

systemctl enable nginx
nginx -t && systemctl reload nginx || systemctl start nginx
