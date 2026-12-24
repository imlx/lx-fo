#!/usr/bin/env bash
# 七牛 CDN 边缘证书自动续签部署脚本（cron 周跑）
# 前置:
#   1. /root/.qiniu-cert-env (chmod 600) 含 QINIU_AK / QINIU_SK
#   2. 本机 acme.sh 可用; 待签域名须满足 HTTP-01 经七牛回源可达
#      (webui-cdn.imlx.cn 的回源 Host=webui.imlx.cn, 挑战文件放该站点 webroot 即可)
# 用法: ./qiniu-cert-deploy.sh <域名>:<webroot> [域名:webroot...]
# 行为: 仅在证书实际续签(剩余<30天)时才上传并绑定到七牛, 避免无意义堆积证书记录
# 任一步失败立即非零退出并输出原因, 不做静默降级（lx-dev B6）
set -euo pipefail

ACME="${ACME_HOME:-/root/.acme.sh}/acme.sh"
[ $# -ge 1 ] || { echo "用法: $0 <域名>:<webroot> [...]"; exit 64; }
[ -x "$ACME" ] || { echo "缺少 acme.sh: $ACME"; exit 69; }
[ -f /root/.qiniu-cert-env ] || { echo "缺少 /root/.qiniu-cert-env"; exit 69; }
# shellcheck disable=SC1091
source /root/.qiniu-cert-env
: "${QINIU_AK:?缺少 QINIU_AK}"; : "${QINIU_SK:?缺少 QINIU_SK}"

deploy_one() {
  local domain="$1" webroot="$2"
  echo "===== $domain (webroot=$webroot) ====="

  local out
  out=$("$ACME" --issue -d "$domain" -w "$webroot" --server letsencrypt 2>&1) || {
    echo "$out" | tail -3; echo "$domain 签发失败"; return 70;
  }
  if ! echo "$out" | grep -q "Cert success"; then
    echo "$domain 未到期, 跳过部署"; return 0;
  fi

  local certdir="${ACME_HOME:-/root/.acme.sh}/${domain}_ecc"
  DOMAIN="$domain" CERTDIR="$certdir" python3 << 'PYEOF'
import hmac, hashlib, base64, json, os, sys, urllib.request

ak, sk = os.environ["QINIU_AK"], os.environ["QINIU_SK"]
domain, certdir = os.environ["DOMAIN"], os.environ["CERTDIR"]

def qbox(method, path):
    s = f"{method} {path}\nHost: fusion.qiniuapi.com\nContent-Type: application/json\n\n".encode()
    sig = base64.urlsafe_b64encode(hmac.new(sk.encode(), s, hashlib.sha1).digest()).decode()
    return f"QBox {ak}:{sig}"

def call(method, path, payload=None):
    body = json.dumps(payload).encode() if payload is not None else None
    req = urllib.request.Request("https://fusion.qiniuapi.com" + path, data=body, method=method)
    req.add_header("Authorization", qbox(method, path))
    req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, r.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()

ca = open(os.path.join(certdir, "fullchain.cer")).read()
pri = open(os.path.join(certdir, f"{domain}.key")).read()
code, resp = call("POST", "/sslcert", {
    "name": f"{domain}-{__import__('datetime').date.today():%Y%m%d}",
    "common_name": domain, "ca": ca, "pri": pri,
})
if code not in (200, 201):
    print(f"上传证书失败: {code} {resp[:200]!r}", file=sys.stderr); sys.exit(70)
certid = json.loads(resp)["certID"]
print(f"已上传 certID={certid}")
code, resp = call("PUT", f"/domain/{domain}/httpsconf", {"certid": certid, "forceHttps": True})
if code != 200:
    print(f"绑定域名失败: {code} {resp[:200]!r}", file=sys.stderr); sys.exit(70)
print(f"已绑定 {domain} 并开启强制 HTTPS")
PYEOF
}

for spec in "$@"; do
  deploy_one "${spec%%:*}" "${spec#*:}"
done
echo "全部完成: $*"
