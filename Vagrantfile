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
