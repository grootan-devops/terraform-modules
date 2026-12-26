#!/bin/bash
set -euo pipefail

dnf install -y amazon-efs-utils
mkdir -p /labels /opt/labels
echo "${file_system}:/ /labels efs _netdev,tls,accesspoint=${access_point} 0 0" >> /etc/fstab
mount /labels

cat > /etc/systemd/system/labels.service <<'UNIT'
[Unit]
Description=Label program
After=network-online.target remote-fs.target
Wants=network-online.target

[Service]
Environment=LABELS_FOLDER=/labels PORT=${port}
ExecStartPre=/usr/bin/aws s3 cp s3://${bucket}/code/servers/labels.py /opt/labels/labels.py --region ${region}
ExecStart=/usr/bin/python3 /opt/labels/labels.py
Restart=always
RestartSec=60

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable --now labels
