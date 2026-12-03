
#!/bin/bash

# SSH 登录 Telegram 通知安装脚本

set -e

if [ "$EUID" -ne 0 ]; then
    echo "请使用 root 运行"
    exit 1
fi

read -r -p "Bot Token: " BOT_TOKEN
read -r -p "Chat ID: " CHAT_ID
read -r -p "服务器名称: " SERVER_NAME

HOOK="/usr/local/bin/telegram-ssh-login.sh"

# 创建登录通知脚本
cat > "$HOOK" <<EOF
#!/bin/bash

[ "\${PAM_TYPE:-}" = "open_session" ] || exit 0

BOT_TOKEN='$BOT_TOKEN'
CHAT_ID='$CHAT_ID'
SERVER_NAME='$SERVER_NAME'

MSG="SSH 登录通知

服务器：\${SERVER_NAME}
用户：\${PAM_USER:-unknown}
登录 IP：\${PAM_RHOST:-unknown}
登录时间：\$(date '+%Y-%m-%d %H:%M:%S')"

curl -fsS --max-time 10 \
    "https://api.telegram.org/bot\${BOT_TOKEN}/sendMessage" \
    --data-urlencode "chat_id=\${CHAT_ID}" \
    --data-urlencode "text=\${MSG}" \
    >/dev/null 2>&1 &

exit 0
EOF

chmod 700 "$HOOK"

# 配置 PAM
echo "session optional pam_exec.so $HOOK" >> /etc/pam.d/sshd

echo "SSH Telegram 登录通知安装完成"
