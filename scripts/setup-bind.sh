#!/bin/bash

dnf install -y bind bind-utils

cat > /etc/named.conf << 'EOF'
options {
    listen-on port 53 { any; };
    listen-on-v6 port 53 { none; };
    directory       "/var/named";
    dump-file       "/var/named/data/cache_dump.db";
    statistics-file "/var/named/data/named_stats.txt";
    allow-query     { any; };
    recursion yes;
    forwarders { 8.8.8.8; 1.1.1.1; };
};

zone "lab.vbox" IN {
    type master;
    file "lab.vbox.zone";
};

zone "56.168.192.in-addr.arpa" IN {
    type master;
    file "56.168.192.zone";
};
EOF

cat > /var/named/lab.vbox.zone << 'EOF'
$TTL 86400
@   IN  SOA dns.lab.vbox. admin.lab.vbox. (
        2025051701
        3600
        900
        604800
        86400 )
    IN  NS  dns.lab.vbox.

dns     IN  A   192.168.56.5
srv1    IN  A   192.168.56.11
srv2    IN  A   192.168.56.12
EOF

cat > /var/named/56.168.192.zone << 'EOF'
$TTL 86400
@   IN  SOA dns.lab.vbox. admin.lab.vbox. (
        2025051701
        3600
        900
        604800
        86400 )
    IN  NS  dns.lab.vbox.

5   IN  PTR dns.lab.vbox.
11  IN  PTR srv1.lab.vbox.
12  IN  PTR srv2.lab.vbox.
EOF

chown -R named:named /var/named
chmod 640 /var/named/lab.vbox.zone /var/named/56.168.192.zone

firewall-cmd --add-service=dns --permanent
firewall-cmd --reload

systemctl enable --now named

echo "BIND DNS server ready"
