#cloud-config
write_files:
  - path: /etc/rancher/k3s/config.yaml
    permissions: "0644"
    content: |
      write-kubeconfig-mode: "0644"
      tls-san:
        - "${k3s_api_dns}.${domain}"
      cluster-init: true
      cluster-cidr: 10.42.0.0/16
      service-cidr: 10.43.0.0/16
      disable-cloud-controller: false
      disable-network-policy: false
      flannel-backend: vxlan
      disable:
        - traefik
        - metrics-server
        - servicelb
      secrets-encryption: true
      kube-controller-manager-arg:
        - "bind-address=${server_ip}"
        - 'terminated-pod-gc-threshold=10'
      kube-proxy-arg:
        - "metrics-bind-address=${server_ip}"
      kube-scheduler-arg:
        - "bind-address=${server_ip}"
      kube-apiserver-arg:
        - "enable-admission-plugins=NodeRestriction"
        - "kubelet-preferred-address-types=InternalIP,ExternalIP,Hostname"
      kubelet-arg:
        - 'streaming-connection-idle-timeout=5m'
        - "tls-cipher-suites=TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384,TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384,TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256,TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305,TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305"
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
      ExecStart=/usr/bin/firewall-cmd --permanent --add-port=10250/tcp
      ExecStart=/usr/bin/firewall-cmd --permanent --add-port=51820/udp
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
  - echo "Descobrindo IP interno e atualizando configuração..."
  - INTERNAL_IP=$(hostname -I | awk '{print $1}')
  - sed -i "s/bind-address=0.0.0.0/bind-address=$INTERNAL_IP/g" /etc/rancher/k3s/config.yaml
  - echo "IP interno configurado - $INTERNAL_IP"
  - echo "Aguardando package manager terminar..."
  - while pgrep -x "dnf|yum" > /dev/null; do echo "Aguardando package manager..."; sleep 5; done
  - echo "Instalando K3s..."
  - for i in {1..3}; do curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="v1.32.0+k3s1" sh - | tee /var/log/k3s-install.log && break || (echo "Erro na instalação K3s, tentativa $i/3"; sleep 30); done
