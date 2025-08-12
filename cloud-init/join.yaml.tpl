#cloud-config
write_files:
  - path: /etc/rancher/k3s/config.yaml
    permissions: "0644"
    content: |
      flannel-backend: vxlan
      secrets-encryption: true
      disable-cloud-controller: false
      disable-network-policy: false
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
      ExecStart=/usr/bin/firewall-cmd --permanent --add-port=6443/tcp
      ExecStart=/usr/bin/firewall-cmd --permanent --add-port=2379/tcp
      ExecStart=/usr/bin/firewall-cmd --permanent --add-port=2380/tcp
      ExecStart=/usr/bin/firewall-cmd --permanent --add-port=8472/udp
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
  - echo "Aguardando ${join_delay} segundos antes de tentar join..."
  - sleep ${join_delay}
  - echo "Testando conectividade com server K3s..."
  - for i in {1..60}; do curl -skf https://${server_ip}:6443/ping && echo 'Server K3s ready!' && break || (echo 'Aguardando server... tentativa '$i'/60'; sleep 10); done
  - echo "Testando se server está aceitando joins..."
  - curl -k -s https://${server_ip}:6443/readyz || (echo 'Server não está ready, aguardando mais...'; sleep 60)
  - echo "Fazendo join no cluster..."
  - curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="v1.32.0+k3s1" INSTALL_K3S_EXEC="server --server https://${server_ip}:6443 --token ${k3s_token} --tls-san ${k3s_api_dns}.${domain}" sh - | tee /var/log/k3s-join-install.log
