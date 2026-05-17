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
