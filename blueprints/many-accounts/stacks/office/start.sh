#!/bin/bash
set -euo pipefail

mkdir -p /opt/office
cat > /opt/office/office.py <<'PROGRAM'
${program}
PROGRAM

cat > /etc/systemd/system/office.service <<'UNIT'
[Unit]
Description=Back office
After=network-online.target

[Service]
DynamicUser=yes
Environment=PORT=${port}
ExecStart=/usr/bin/python3 /opt/office/office.py
Restart=always

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable --now office
