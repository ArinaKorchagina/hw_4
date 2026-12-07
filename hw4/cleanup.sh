#!/usr/bin/env bash
# Удаляет ресурсы уровней 6 и 8.
source "$(dirname "$0")/config.sh"
set +e
yc load-balancer network-load-balancer delete --name hw4-nlb
yc load-balancer target-group delete --name hw4-tg
for v in hw4-web-1 hw4-web-2 hw4-vm; do yc compute instance delete --name $v; done
yc vpc subnet delete --name $WEB_SUBNET
yc vpc subnet delete --name $SUBNET
for g in hw4-sg-web hw4-sg-bastion; do yc vpc security-group delete --name $g; done
yc vpc network delete --name $NET
rm -rf generated ssh_config
