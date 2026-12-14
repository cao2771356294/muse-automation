#!/usr/bin/env bash
# Oracle Always Free A1 抢机脚本 - 2 OCPU / 12GB
# 用法: 在挂机服务器上跑, 填好 .env 后执行 ./oci-a1-retry.sh
# 抢到即停, OCID 写到 a1-retry.ok, 日志写到 a1-retry.log
set -u
export PATH="$HOME/oci-venv/bin:/usr/local/bin:$PATH"
cd "$(dirname "$0")"

# --- 读配置 ---
if [ -f .env ]; then set -a; . ./.env; set +a; fi

REGION="${REGION:-}"
TENANCY_OCID="${TENANCY_OCID:-}"
COMPARTMENT_ID="${COMPARTMENT_ID:-${TENANCY_OCID:-}}"
SUBNET_OCID="${SUBNET_OCID:-}"
IMAGE_OCID="${IMAGE_OCID:-}"
SSH_PUBKEY_FILE="${SSH_PUBKEY_FILE:-$HOME/.ssh/id_ed25519.pub}"
DISPLAY_NAME="${DISPLAY_NAME:-a1-free}"
OCPUS="${OCPUS:-2}"
MEMORY_GB="${MEMORY_GB:-12}"
BOOT_GB="${BOOT_GB:-150}"
SLEEP_SEC="${SLEEP_SEC:-90}"
LOG_FILE="${LOG_FILE:-./a1-retry.log}"

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG_FILE"; }

for v in REGION TENANCY_OCID SUBNET_OCID; do
  if [ -z "${!v:-}" ]; then echo "缺少 $v, 先填 .env (照 .env.example)"; exit 1; fi
done
if [ ! -f "$SSH_PUBKEY_FILE" ]; then echo "找不到 SSH 公钥: $SSH_PUBKEY_FILE, 先 ssh-keygen -t ed25519"; exit 1; fi
export OCI_CLI_REGION="$REGION"

# --- 1. 先查配额, available=0 就别白跑 ---
log "查 A1 配额 (2核12G)..."
AD_LIST=$(oci iam availability-domain list --compartment-id "$TENANCY_OCID" --query 'data[].name' --raw-output 2>&1)
log "可用区: $AD_LIST"
FIRST_AD=$(echo "$AD_LIST" | head -n1 | tr -d '[]" ,')
if [ -n "$FIRST_AD" ]; then
  oci limits resource-availability get --compartment-id "$TENANCY_OCID" \
    --service-name compute --limit-name standard-a1-core-count \
    --availability-domain "$FIRST_AD" \
    --query 'data.{available:available,used:used}' 2>&1 | tee -a "$LOG_FILE"
fi

# --- 2. 没给镜像就自动找 Ubuntu 24.04 ARM 最新镜像 ---
if [ -z "$IMAGE_OCID" ]; then
  log "自动找 Ubuntu 24.04 ARM 镜像..."
  IMAGE_OCID=$(oci compute image list --compartment-id "$TENANCY_OCID" \
    --operating-system "Canonical Ubuntu" --operating-system-version "24.04" \
    --shape VM.Standard.A1.Flex --sort-by TIMECREATED \
    --query 'data[0].id' --raw-output 2>&1)
  log "镜像: $IMAGE_OCID"
fi
if [ -z "$IMAGE_OCID" ] || echo "$IMAGE_OCID" | grep -qi error; then
  log "拿不到镜像 ID, 在控制台 Compute > Images 里复制 Ubuntu 24.04 ARM 的 OCID 填进 .env"; exit 1
fi

# AD 轮换
mapfile -t ADS < <(echo "$AD_LIST" | tr -d '[]" ,' | tr ',' '\n' | grep -v '^$')
if [ ${#ADS[@]} -eq 0 ]; then ADS=("$FIRST_AD"); fi

# --- 3. 轮询抢机 ---
n=0
while true; do
  n=$((n+1))
  AD="${ADS[$(( (n-1) % ${#ADS[@]} ))]}"
  log "第 $n 次尝试, AD=$AD, 2核12G..."
  OUT=$(oci compute instance launch \
    --compartment-id "$COMPARTMENT_ID" \
    --availability-domain "$AD" \
    --display-name "$DISPLAY_NAME" \
    --shape VM.Standard.A1.Flex \
    --shape-config "{\"ocpus\":$OCPUS,\"memoryInGBs\":$MEMORY_GB}" \
    --image-id "$IMAGE_OCID" \
    --subnet-id "$SUBNET_OCID" \
    --assign-public-ip true \
    --boot-volume-size-in-gbs "$BOOT_GB" \
    --ssh-authorized-keys-file "$SSH_PUBKEY_FILE" 2>&1)
  echo "$OUT" >> "$LOG_FILE"

  if echo "$OUT" | grep -q 'ocid1.instance'; then
    OCID=$(echo "$OUT" | grep -o 'ocid1\.instance[^\"]*' | head -n1)
    log "创建返回 OCID: $OCID, 等实例进入 RUNNING 再确认..."
    RUNNING=0
    STATE=""
    for i in $(seq 1 30); do
      STATE=$(oci compute instance get --instance-id "$OCID" --query 'data."lifecycle-state"' --raw-output 2>/dev/null)
      log "实例状态: ${STATE:-未知} (第 $i/30 次检查)"
      if [ "$STATE" = "RUNNING" ]; then RUNNING=1; break; fi
      if [ "$STATE" = "TERMINATED" ] || [ "$STATE" = "TERMINATING" ]; then break; fi
      sleep 20
    done
    if [ "$RUNNING" = "1" ]; then
      log "抢到了! 实例已 RUNNING, OCID: $OCID"
      echo "$OCID" > ./a1-retry.ok
      echo "$OUT" > ./a1-retry.success.json
      exit 0
    fi
    log "实例创建后未进入 RUNNING (最后状态: ${STATE:-未知}), 继续抢"
    sleep "$SLEEP_SEC"
    continue
  fi

  # 4xx 配置错就停, 别死循环: 认证失败 / 配额超限 / 参数错
  if echo "$OUT" | grep -qi 'NotAuthenticated\|InvalidParameter\|LimitExceeded\|BadRequest'; then
    log "配置错误, 停了, 看日志: $OUT"
    exit 2
  fi

  # 429 限流多等 5 分钟, Out of host capacity / 500 / 超时都是等下次
  if echo "$OUT" | grep -qi 'TooManyRequests\|429'; then
    log "被限流 429, 睡 300 秒"
    sleep 300
  else
    log "没抢到 (Out of host capacity 或临时错), $SLEEP_SEC 秒后再试"
    sleep "$SLEEP_SEC"
  fi
done
