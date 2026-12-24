#!/usr/bin/env bash
# 七牛 CDN 边缘证书自动续签部署脚本
# 用法: Ali_Key=xxx Ali_Secret=xxx QINIU_AK=xxx QINIU_SK=xxx ./qiniu-cert-deploy.sh <域名> [域名...]
# 前置: 本机已装 acme.sh 且存在可写 ACME_HOME（默认 /root/.acme.sh）
# 流程: acme.sh(dns_ali 签发) -> 上传证书到七牛 fusion -> 绑定到 CDN 域名并开启强制 HTTPS
# 任何一步失败立即退出非零并输出原因，不做静默降级（lx-dev B6）
set -euo pipefail

ACME="${ACME_HOME:-/root/.acme.sh}/acme.sh"
FUSION="https://fusion.qiniuapi.com"

[ $# -ge 1 ] || { echo "用法: $0 <域名> [域名...]"; exit 64; }
command -v openssl >/dev/null || { echo "缺少 openssl"; exit 69; }
[ -x "$ACME" ] || { echo "缺少 acme.sh: $ACME"; exit 69; }
: "${Ali_Key:?缺少 Ali_Key（阿里云 DNS AccessKey，用于 dns_ali 验证）}"
: "${Ali_Secret:?缺少 Ali_Secret}"
: "${QINIU_AK:?缺少 QINIU_AK（七牛，需 CDN 管理权限）}"
: "${QINIU_SK:?缺少 QINIU_SK}"

qbox_token() { # method path -> Authorization header value
  local method="$1" path="$2"
  local signingStr="${method} ${path}
Host: fusion.qiniuapi.com
Content-Type: application/json

"
  local sk digest
  digest=$(printf '%s' "$signingStr" | openssl dgst -sha1 -hmac "$QINIU_SK" -binary | base64 | tr '+/' '-_' | tr -d '=')
  echo "QBox ${QINIU_AK}:${digest}"
}

deploy_one() {
  local domain="$1"
  echo "===== $domain ====="

  # 1) 签发（dns_ali，HTTP-01 对 CNAME 到七牛的域名不可达）
  "$ACME" --issue --dns dns_ali -d "$domain" --server letsencrypt

  local certdir="${ACME_HOME:-/root/.acme.sh}/${domain}_ecc"
  local fullchain key
  fullchain=$(cat "$certdir/fullchain.cer")
  key=$(cat "$certdir/${domain}.key")

  # 2) 上传证书到七牛（每次新建 cert 记录，七牛没有覆盖式更新）
  local name="${domain}-$(date +%Y%m%d)"
  local upload_body
  upload_body=$(printf '{"name":"%s","common_name":"%s","ca":%s,"pri":%s}' \
    "$name" "$domain" \
    "$(printf '%s' "$fullchain" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))')" \
    "$(printf '%s' "$key" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))')")
  local resp certid
  resp=$(curl -sf --max-time 30 -X POST "$FUSION/sslcert" \
    -H "Authorization: $(qbox_token POST /sslcert)" \
    -H "Content-Type: application/json" \
    -d "$upload_body") || { echo "证书上传失败: $domain"; exit 70; }
  certid=$(printf '%s' "$resp" | python3 -c 'import json,sys; print(json.load(sys.stdin)["certID"])') \
    || { echo "上传响应解析失败: $resp"; exit 70; }
  echo "已上传 certID=$certid"

  # 3) 绑定到域名并强制 HTTPS
  curl -sf --max-time 30 -X PUT "$FUSION/domain/$domain/httpsconf" \
    -H "Authorization: $(qbox_token PUT "/domain/$domain/httpsconf")" \
    -H "Content-Type: application/json" \
    -d "{\"certid\":$certid,\"forceHttps\":true}" \
    || { echo "绑定域名失败: $domain"; exit 70; }
  echo "已绑定 $domain 并开启强制 HTTPS"
}

for d in "$@"; do deploy_one "$d"; done
echo "全部完成: $*"
