# Общие настройки. Этот файл подключают все скрипты.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

ZONE=ru-central1-a
NET=hw4-net
SUBNET=hw4-subnet            # 10.10.0.0/24: ВМ уровня 6
# Квота: 20 ГБ HDD на зону, поэтому веб-ВМ в другой зоне и на малых дисках.
WEB_ZONE=ru-central1-d
WEB_SUBNET=hw4-subnet-web      # 10.10.2.0/24: веб-ВМ уровня 8
SSH_KEY="$HOME/.ssh/hw4_ed25519"

# yc_get <поле> <команда yc ...>   (поле вида a.0.b)
yc_get() {
  local path="$1"; shift
  yc "$@" --format json | python3 -c '
import json, sys
v = json.load(sys.stdin)
for p in sys.argv[1].split("."):
    v = v[int(p)] if isinstance(v, list) else v[p]
print(v)' "$path"
}

# cloud_config <имя-выходного-файла> [путь_на_вм=локальный_файл ...] -- [команда ...]
cloud_config() {
  mkdir -p generated
  python3 - "$SSH_KEY.pub" "$@" <<'PY'
import base64, sys
key = open(sys.argv[1]).read().strip()
out, rest = sys.argv[2], sys.argv[3:]
i = rest.index("--")
lines = ["#cloud-config", "users:", "  - name: student", "    groups: sudo",
         "    shell: /bin/bash", "    sudo: 'ALL=(ALL) NOPASSWD:ALL'",
         "    ssh_authorized_keys:", "      - " + key]
if i:
    lines.append("write_files:")
for item in rest[:i]:
    dst, src = item.split("=", 1)
    data = base64.b64encode(open(src, "rb").read()).decode()
    lines += ["  - path: " + dst, "    encoding: b64", "    content: " + data]
if i + 1 < len(rest):
    lines.append("runcmd:")
    lines += ["  - " + c for c in rest[i + 1:]]
open("generated/" + out, "w").write("\n".join(lines) + "\n")
PY
}
