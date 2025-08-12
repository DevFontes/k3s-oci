#cloud-config
write_files:
  - path: /etc/rancher/k3s/config.yaml
    permissions: "0644"
    content: |
      # Configurações válidas apenas para workers
  - path: /etc/systemd/system/k3s-firewall.service
    permissions: "0644"
    content: |
      [Unit]
      Description=Configure firewall for K3s
      After=firewalld.service
      Wants=network-online.target
      After=network-online.target

      [Service]
      Type=oneshot
      RemainAfterExit=yes
      ExecStart=/usr/bin/firewall-cmd --permanent --add-port=8472/udp
      ExecStart=/usr/bin/firewall-cmd --permanent --add-port=10250/tcp
      ExecStart=/usr/bin/firewall-cmd --reload

      [Install]
      WantedBy=multi-user.target

runcmd:
  - swapoff -a
  - sed -i.bak '/ swap / s/^/#/' /etc/fstab
  - sudo sed -i 's/GRUB_CMDLINE_LINUX="/GRUB_CMDLINE_LINUX="cgroup_enable=cpuset cgroup_enable=memory cgroup_memory=1 /' /etc/default/grub
  - sudo grub2-mkconfig -o /boot/grub2/grub.cfg
  - sudo systemctl enable firewalld
  - sudo systemctl start firewalld
  - sudo systemctl daemon-reload
  - sudo systemctl enable k3s-firewall.service
  - sudo systemctl start k3s-firewall.service
  - echo "Aguardando 600 segundos para cluster estar completamente estável..."
  - sleep 600
  - echo "Testando conectividade com server K3s..."
  - for i in {1..60}; do curl -skf https://${server_ip}:6443/ping && echo 'Server K3s ready!' && break || (echo 'Aguardando server... tentativa '$i'/60'; sleep 10); done
  - echo "Testando se cluster está ready para workers..."
  - curl -k -s https://${server_ip}:6443/readyz || (echo 'Cluster não está ready, aguardando mais...'; sleep 120)
  - echo "Worker fazendo join no cluster..."
  - curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="v1.32.0+k3s1" K3S_URL="https://${server_ip}:6443" K3S_TOKEN="${k3s_token}" sh - | tee /var/log/k3s-worker-install.log