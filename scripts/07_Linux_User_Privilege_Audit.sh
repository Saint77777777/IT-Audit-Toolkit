#!/usr/bin/env bash
# =============================================================================
# 模块 07：Linux 用户与 sudo 权限审计（V2.0）
#
# 只读检查：
#   1. 本地用户信息（/etc/passwd）
#   2. UID 0 账号
#   3. sudo / wheel / admin 组成员
#   4. sudoers 授权配置（只读）
#   5. 认证日志异常分析（按天数严格过滤）
#
# 用法：
#   bash 07_Linux_User_Privilege_Audit.sh [输出目录] [天数]
#
# 输出：
#   Linux_User_Audit_<时间戳>.log        —— 完整审计报告（可读）
#   Linux_Privileged_Accounts_<时间戳>.csv —— 全部本地账号 + 权限标记
#   Linux_Sudoers_<时间戳>.log           —— sudoers 授权配置
#   Linux_Auth_Anomaly_<时间戳>.log      —— 认证异常统计
#
# 说明：脚本只读取系统信息，不修改任何账号、组或 sudoers 配置。
#       读取 sudoers 需要root权限：直接以 root 运行，或配置免密 sudo。
# =============================================================================

set -u

OUTPUT_DIR="${1:-$HOME/IT-Audit-Toolkit/reports/linux_logs}"
DAYS="${2:-7}"

mkdir -p "$OUTPUT_DIR"

TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
START_DATE=$(date -d "$DAYS days ago" +"%Y-%m-%d")
HOSTNAME=$(hostname)

USER_REPORT="$OUTPUT_DIR/Linux_User_Audit_${TIMESTAMP}.log"
PRIV_CSV="$OUTPUT_DIR/Linux_Privileged_Accounts_${TIMESTAMP}.csv"
SUDOERS_REPORT="$OUTPUT_DIR/Linux_Sudoers_${TIMESTAMP}.log"
ANOMALY_REPORT="$OUTPUT_DIR/Linux_Auth_Anomaly_${TIMESTAMP}.log"

# ---------- 1. 用户清单与权限标记 ----------

# sudo 组候选：sudo / wheel / admin（存在哪个算哪个）
PRIV_GROUPS=""
for g in sudo wheel admin; do
    if getent group "$g" >/dev/null 2>&1; then
        PRIV_GROUPS="$PRIV_GROUPS $g"
    fi
done

# sudoers 内容（只读）：优先 root，其次免密 sudo，否则跳过
SUDOERS_CONTENT=""
if [ "$(id -u)" -eq 0 ]; then
    SUDOERS_CONTENT=$(cat /etc/sudoers /etc/sudoers.d/* 2>/dev/null)
elif sudo -n cat /etc/sudoers >/dev/null 2>&1; then
    SUDOERS_CONTENT=$(sudo -n cat /etc/sudoers /etc/sudoers.d/* 2>/dev/null)
fi

is_in_priv_group() {
    _user="$1"
    for g in $PRIV_GROUPS; do
        _members=$(getent group "$g" | cut -d: -f4)
        case ",$_members," in
            *",$_user,"*) return 0 ;;
        esac
    done
    return 1
}

is_in_sudoers() {
    _user="$1"
    [ -n "$SUDOERS_CONTENT" ] && printf '%s\n' "$SUDOERS_CONTENT" | grep -Eq "(^|[^A-Za-z0-9_])$_user([^A-Za-z0-9_]|$)"
}

# CSV 表头
echo "UserName,UID,GID,Home,Shell,IsUID0,InPrivilegedGroup,SudoersMatch,PrivilegeSource,Notes" > "$PRIV_CSV"

UID0_COUNT=0
PRIV_COUNT=0
TOTAL_USERS=0

while IFS=: read -r U_NAME U_PASS U_UID U_GID U_GECOS U_HOME U_SHELL; do
    TOTAL_USERS=$((TOTAL_USERS + 1))

    IS_UID0="False"
    IN_PRIV="False"
    IN_SUDOERS="False"
    PRIV_SOURCE="-"
    NOTE="-"

    if [ "$U_UID" -eq 0 ]; then
        IS_UID0="True"
        UID0_COUNT=$((UID0_COUNT + 1))
        PRIV_SOURCE="UID 0"
    fi

    if is_in_priv_group "$U_NAME"; then
        IN_PRIV="True"
        case "$PRIV_SOURCE" in
            "-") PRIV_SOURCE="sudo 组" ;;
            *)   PRIV_SOURCE="$PRIV_SOURCE + sudo 组" ;;
        esac
    fi

    if is_in_sudoers "$U_NAME"; then
        IN_SUDOERS="True"
        case "$PRIV_SOURCE" in
            "-") PRIV_SOURCE="sudoers" ;;
            *)   PRIV_SOURCE="$PRIV_SOURCE + sudoers" ;;
        esac
    fi

    if [ "$IS_UID0" = "True" ] || [ "$IN_PRIV" = "True" ] || [ "$IN_SUDOERS" = "True" ]; then
        PRIV_COUNT=$((PRIV_COUNT + 1))
    fi

    case "$U_SHELL" in
        */nologin|*/false) NOTE="服务账号（无登录 shell）" ;;
        /bin/bash|/bin/zsh|/bin/sh) NOTE="交互登录账号" ;;
    esac
    [ "$U_NAME" = "root" ] && NOTE="系统超级用户"

    echo "$U_NAME,$U_UID,$U_GID,$U_HOME,$U_SHELL,$IS_UID0,$IN_PRIV,$IN_SUDOERS,$PRIV_SOURCE,$NOTE" >> "$PRIV_CSV"

done < /etc/passwd

# ---------- 2. 认证日志异常分析（严格按天数过滤） ----------

# auth.log 有两种时间格式：
#   新（Ubuntu 20.04+）：2026-12-26T16:22:11.155879+08:00 ...
#   旧（syslog）：        Dec 26 16:22:11 ...
# 新格式按前 10 个字符（日期）字符串比较；旧格式补年份后比较（月份大于当前月视为去年）。
FILTER_AUTH_LOG='
function monthnum(m) { return (index("JanFebMarAprMayJunJulAugSepOctNovDec", m) - 1) / 3 + 1 }
BEGIN { split(STARTDATE, sd, "-") }
{
    ts = substr($0, 1, 10)
    if (ts ~ /^[0-9][0-9][0-9][0-9]-/) {
        if (ts >= STARTDATE) print
    } else {
        mm = monthnum($1)
        if (mm == 0) next
        yy = CURYEAR
        if (mm > CURMONTH) yy = CURYEAR - 1
        line = sprintf("%04d-%02d-%02d", yy, mm, $2)
        if (line >= STARTDATE) print
    }
}
'

AUTH_SOURCE=""
AUTH_LINES=""

if [ -f /var/log/auth.log ]; then
    AUTH_SOURCE="/var/log/auth.log"
    AUTH_LINES=$(cat /var/log/auth.log 2>/dev/null | awk -v STARTDATE="$START_DATE" -v CURYEAR="$(date +%Y)" -v CURMONTH="$(date +%-m)" "$FILTER_AUTH_LOG")
elif command -v journalctl >/dev/null 2>&1; then
    AUTH_SOURCE="journalctl"
    AUTH_LINES=$(journalctl --since "$START_DATE" --no-pager 2>/dev/null)
else
    AUTH_SOURCE="无可用日志源"
fi

{
    echo "===== Linux Authentication Anomaly Summary ====="
    echo "Hostname: $HOSTNAME"
    echo "Source: $AUTH_SOURCE"
    echo "Start date: $START_DATE"
    echo ""
    echo "--- Failed password (per target user) ---"
    if [ -n "$AUTH_LINES" ]; then
        printf '%s\n' "$AUTH_LINES" | grep "Failed password for" \
            | sed -E 's/.*Failed password for (invalid user )?([^ ]+).*/\2/' \
            | sort | uniq -c | sort -rn
    else
        echo "(no records)"
    fi
    echo ""
    echo "--- Failed password (per source IP) ---"
    if [ -n "$AUTH_LINES" ]; then
        printf '%s\n' "$AUTH_LINES" | grep "Failed password for" \
            | sed -E 's/.*from ([^ ]+).*/\1/' \
            | sort | uniq -c | sort -rn
    else
        echo "(no records)"
    fi
    echo ""
    echo "--- Accepted logins for root / UID 0 accounts ---"
    if [ -n "$AUTH_LINES" ]; then
        printf '%s\n' "$AUTH_LINES" | grep -E "Accepted[^ ]* for root" || echo "(none)"
    else
        echo "(no records)"
    fi
    echo ""
    echo "--- Invalid user attempts ---"
    if [ -n "$AUTH_LINES" ]; then
        printf '%s\n' "$AUTH_LINES" | grep -c "invalid user" || true
    else
        echo "(no records)"
    fi
} > "$ANOMALY_REPORT"

# ---------- 3. sudoers 配置 ----------

{
    echo "===== sudoers configuration (read-only) ====="
    echo "Hostname: $HOSTNAME"
    echo "Collection time: $(date)"
    echo ""
    if [ -n "$SUDOERS_CONTENT" ]; then
        printf '%s\n' "$SUDOERS_CONTENT" | grep -Ev '^[[:space:]]*(#|$)'
    else
        echo "(无法读取 sudoers：需要 root 或免密 sudo；不影响其他检查)"
    fi
} > "$SUDOERS_REPORT"

# ---------- 4. 汇总报告 ----------

{
    echo "===== Linux User & Privilege Audit ====="
    echo "Hostname: $HOSTNAME"
    echo "Collection time: $(date)"
    echo "Start date: $START_DATE"
    echo ""
    echo "--- Local user inventory ---"
    echo "Total local users: $TOTAL_USERS"
    echo "UID 0 accounts: $UID0_COUNT"
    echo "Privileged accounts (UID0 / sudo group / sudoers): $PRIV_COUNT"
    echo ""
    echo "--- UID 0 accounts ---"
    awk -F: '$3 == 0 {print $1" (uid="$3", shell="$7")"}' /etc/passwd
    echo ""
    echo "--- sudo / privileged group members ---"
    for g in $PRIV_GROUPS; do
        echo "group $g: $(getent group "$g" | cut -d: -f4 | tr ',' ' ')"
    done
    echo ""
    echo "--- Privileged accounts detail ---"
    awk -F, 'NR==1 || $6=="True" || $7=="True" || $8=="True"' "$PRIV_CSV" | column -t -s','
    echo ""
    echo "Files:"
    echo "  Privileged accounts CSV: $PRIV_CSV"
    echo "  sudoers config:          $SUDOERS_REPORT"
    echo "  auth anomaly summary:    $ANOMALY_REPORT"
} > "$USER_REPORT"

# ---------- 控制台摘要 ----------

echo ""
echo "===== Linux User & Privilege Audit Summary ====="
echo "Hostname: $HOSTNAME"
echo "Start date: $START_DATE"
echo "Total local users: $TOTAL_USERS"
echo "UID 0 accounts: $UID0_COUNT"
echo "Privileged accounts: $PRIV_COUNT"
echo ""
echo "Main report:  $USER_REPORT"
echo "Priv CSV:     $PRIV_CSV"
echo "sudoers:      $SUDOERS_REPORT"
echo "auth anomaly: $ANOMALY_REPORT"
echo ""
echo "Collection completed."
