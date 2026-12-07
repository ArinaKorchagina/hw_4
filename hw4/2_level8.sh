#!/usr/bin/env bash
# Уровень 8: две ВМ без публичных IP + внешний сетевой балансировщик с health checks.
source "$(dirname "$0")/config.sh"

MYIP="$(curl -4 -fsS https://ifconfig.me)"
BSG=$(yc_get id vpc security-group get --name hw4-sg-bastion)

# Порт 8080: только ваш IP (балансировщик сохраняет адрес клиента) и адреса health checks.
# SSH: только с hw4-vm. Другим ВМ сети порт 8080 закрыт.
yc vpc security-group create --name hw4-sg-web --network-name $NET \
  --rule "direction=ingress,port=8080,protocol=tcp,v4-cidrs=[$MYIP/32]" \
  --rule "direction=ingress,port=8080,protocol=tcp,v4-cidrs=[198.18.235.0/24,198.18.248.0/24]" \
  --rule "direction=ingress,port=22,protocol=tcp,security-group-id=$BSG" \
  --rule "direction=egress,from-port=1,to-port=65535,protocol=any,v4-cidrs=[0.0.0.0/0]"
SG=$(yc_get id vpc security-group get --name hw4-sg-web)

yc vpc subnet create --name $WEB_SUBNET --network-name $NET --zone $WEB_ZONE --range 10.10.2.0/24

mkdir -p generated
TARGETS=()
for N in 1 2; do
  cat > generated/hw4-web-$N.service <<UNIT
[Unit]
Description=hw4 web
After=network-online.target

[Service]
Environment=INSTANCE_NAME=vm-$N
Environment=PORT=8080
ExecStart=/usr/bin/python3 /opt/hw4/server.py
Restart=on-failure
DynamicUser=yes

[Install]
WantedBy=multi-user.target
UNIT
  cloud_config web-$N.yaml \
    /opt/hw4/server.py=app/server.py \
    /etc/systemd/system/hw4-web.service=generated/hw4-web-$N.service \
    -- "systemctl daemon-reload" "systemctl enable --now hw4-web"
  yc compute instance create --name hw4-web-$N --hostname hw4-web-$N --zone $WEB_ZONE \
    --platform standard-v3 --cores 2 --core-fraction 20 --memory 2 --preemptible \
    --create-boot-disk image-folder-id=standard-images,image-family=debian-12,size=5,type=network-hdd \
    --network-interface "subnet-name=$WEB_SUBNET,security-group-ids=[$SG]" \
    --metadata-from-file user-data=generated/web-$N.yaml
  ADDR=$(yc_get network_interfaces.0.primary_v4_address.address compute instance get --name hw4-web-$N)
  TARGETS+=(--target "subnet-name=$WEB_SUBNET,address=$ADDR")
done

yc load-balancer target-group create --name hw4-tg --region-id ru-central1 "${TARGETS[@]}"
TG=$(yc_get id load-balancer target-group get --name hw4-tg)

yc load-balancer network-load-balancer create --name hw4-nlb --region-id ru-central1 \
  --listener name=http,port=80,target-port=8080,protocol=tcp,external-ip-version=ipv4 \
  --target-group "target-group-id=$TG,healthcheck-name=http,healthcheck-interval=2s,healthcheck-timeout=1s,healthcheck-unhealthythreshold=2,healthcheck-healthythreshold=2,healthcheck-http-port=8080,healthcheck-http-path=/health"

LB=$(yc_get listeners.0.address load-balancer network-load-balancer get --name hw4-nlb)
BIP=$(yc_get network_interfaces.0.primary_v4_address.one_to_one_nat.address compute instance get --name hw4-vm)
cat > ssh_config <<CFG
Host bastion
  HostName $BIP
Host 10.10.*
  ProxyJump bastion
Host *
  User student
  IdentityFile $SSH_KEY
  StrictHostKeyChecking accept-new
CFG
# ProxyJump должен читать этот же конфиг, поэтому заменяем его на ProxyCommand.
python3 - <<'PY'
import os
p = os.path.abspath("ssh_config")
s = open(p).read().replace("ProxyJump bastion", 'ProxyCommand ssh -F "%s" -W %%h:%%p bastion' % p)
open(p, "w").write(s)
PY

echo
echo "Балансировщик: http://$LB/   (подождите 2-3 минуты)"
echo "Внутренние IP веб-ВМ:"
yc compute instance list
