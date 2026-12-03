
#!/bin/bash
# Debian SSH Telegram Login Monitor

set -Eeuo pipefail

PAM="/etc/pam.d/sshd"
HOOK="/usr/local/bin/telegram-ssh-login.sh"
BACKUP="/etc/pam.d/sshd.telegram.bak"

echo "================================"
echo "    VPS SSH 登录 Telegram 通知"
echo "================================"
echo

if [ "$EUID" -ne 0 ]; then
    echo "请使用 root 运行"
    exit 1
fi

if [ ! -f "$PAM" ]; then
    echo "错误：找不到 $PAM"
    exit 1
fi

if [ ! -t 0 ]; then
    echo "错误：请在交互式终端运行"
    exit 1
fi

read -r -p "Telegram Bot Token: " BOT_TOKEN
read -r -p "Telegram Chat ID: " CHAT_ID
read -r -p "服务器名称: " SERVER_NAME

if [[ -z "$BOT_TOKEN" || -z "$CHAT_ID" || -z "$SERVER_NAME" ]]; then
    echo "错误：配置不能为空"
    exit 1
fi

# 安装 curl
if ! command -v curl >/dev/null 2>&1; then
    echo "正在安装 curl..."
    apt-get update -qq
    apt-get install -y -qq curl
fi

# 测试 Telegram
echo
echo "正在测试 Telegram..."

RESPONSE=$(curl -sS --fail --max-time 15 \
    "https://api.telegram.org/bot${BOT_TOKEN}/sendMessage" \
    --data-urlencode "chat_id=${CHAT_ID}" \
    --data-urlencode "text=VPS ${SERVER_NAME} 登录监控测试成功" || true)

if ! grep -q '"ok"[[:space:]]*:[[:space:]]*true' <<< "$RESPONSE"; then
    echo "Telegram 测试失败，请检查 Token、Chat ID 或网络"
    exit 1
fi

echo "Telegram 测试成功"

# 备份 PAM
if [ ! -f "$BACKUP" ]; then
    cp -p "$PAM" "$BACKUP"
fi

# 生成 SSH 登录通知脚本
{
    printf '#!/bin/bash\n'
    printf 'BOT_TOKEN=%q\n' "$BOT_TOKEN"
    printf 'CHAT_ID=%q\n' "$CHAT_ID"
    printf 'SERVER_NAME=%q\n' "$SERVER_NAME"

    cat <<'EOF'

[ "${PAM_TYPE:-}" = "open_session" ] || exit 0

USER_NAME="${PAM_USER:-unknown}"
LOGIN_IP="${PAM_RHOST:-unknown}"
LOGIN_TIME="$(date '+%Y-%m-%d %H:%M:%S')"

MSG="🔐 VPS SSH 登录提醒

服务器：${SERVER_NAME}
用户：${USER_NAME}
登录 IP：${LOGIN_IP}
登录方式：SSH
登录时间：${LOGIN_TIME}"

# 异步发送通知
nohup curl -fsS --max-time 10 \
    "https://api.telegram.org/bot${BOT_TOKEN}/sendMessage" \
    --data-urlencode "chat_id=${CHAT_ID}" \
    --data-urlencode "text=${MSG}" \
    >/dev/null 2>&1 </dev/null &

exit 0
EOF
} > "$HOOK"

chmod 700 "$HOOK"

# 添加 PAM 规则，避免重复
if ! grep -qF "$HOOK" "$PAM"; then
    echo "session optional pam_exec.so $HOOK" >> "$PAM"
fi

echo
echo "================================"
echo "       安装成功"
echo "================================"
echo "服务器：$SERVER_NAME"
echo "监控：SSH 成功登录"
echo "通知：Telegram"
echo "状态：已启用"
echo
echo "请另开 SSH 连接测试通知。"
