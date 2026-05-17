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
