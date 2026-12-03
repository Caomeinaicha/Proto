```bash
#!/bin/bash
# Debian SSH 登录 Telegram 通知
set -e

if [ "$EUID" -ne 0 ]; then
    echo "请使用 root 权限运行"
    exit 1
fi

PAM="/etc/pam.d/sshd"
SCRIPT="/usr/local/bin/telegram-ssh-login.sh"

echo "================================"
echo "     Telegram SSH 登录监控"
echo "================================"

read -rp "Telegram Bot Token: " BOT_TOKEN
read -rp "Telegram Chat ID: " CHAT_ID
read -rp "服务器名称: " SERVER_NAME

if [[ -z "$BOT_TOKEN" || -z "$CHAT_ID" || -z "$SERVER_NAME" ]]; then
    echo "配置不能为空"
    exit 1
fi

if [ ! -f "$PAM" ]; then
    echo "未找到 SSH PAM 配置文件"
    exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
    apt-get update -qq
    apt-get install -y -qq curl
fi

# 备份 PAM 配置
cp -n "$PAM" "${PAM}.telegram.bak"

# 写入监控脚本
cat > "$SCRIPT" <<'EOF'
#!/bin/bash

[ "$PAM_TYPE" = "open_session" ] || exit 0

BOT_TOKEN="__BOT_TOKEN__"
CHAT_ID="__CHAT_ID__"
SERVER_NAME="__SERVER_NAME__"

USER_NAME="${PAM_USER:-unknown}"
LOGIN_IP="${PAM_RHOST:-unknown}"
LOGIN_TIME="$(date '+%Y-%m-%d %H:%M:%S')"

MSG="🔐 SSH 登录提醒

服务器：${SERVER_NAME}
用户：${USER_NAME}
登录 IP：${LOGIN_IP}
登录方式：SSH
登录时间：${LOGIN_TIME}"

curl -fsS --max-time 8 \
    "https://api.telegram.org/bot${BOT_TOKEN}/sendMessage" \
    --data-urlencode "chat_id=${CHAT_ID}" \
    --data-urlencode "text=${MSG}" \
    >/dev/null 2>&1

exit 0
EOF

# 写入配置
sed -i \
    -e "s|__BOT_TOKEN__|$BOT_TOKEN|g" \
    -e "s|__CHAT_ID__|$CHAT_ID|g" \
    -e "s|__SERVER_NAME__|$SERVER_NAME|g" \
    "$SCRIPT"

chmod 700 "$SCRIPT"

# 添加 PAM 监控规则
if ! grep -qF "$SCRIPT" "$PAM"; then
    echo "session optional pam_exec.so $SCRIPT" >> "$PAM"
fi

# 测试 Telegram
if curl -fsS --max-time 10 \
    "https://api.telegram.org/bot${BOT_TOKEN}/sendMessage" \
    --data-urlencode "chat_id=${CHAT_ID}" \
    --data-urlencode "text=✅ ${SERVER_NAME} SSH 登录监控安装成功" \
    >/dev/null; then
    echo ""
    echo "安装成功！Telegram 测试通知已发送。"
else
    echo ""
    echo "Telegram 测试失败，请检查 Token、Chat ID 和网络。"
    exit 1
fi

echo "服务器：${SERVER_NAME}"
echo "监控范围：所有 SSH 成功登录"
echo "通知方式：Telegram"
```