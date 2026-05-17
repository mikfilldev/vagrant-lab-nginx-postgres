#!/bin/bash
apt-get update
apt-get install -y nginx

cp -r /vagrant/web/* /var/www/html/

systemctl enable --now nginx
