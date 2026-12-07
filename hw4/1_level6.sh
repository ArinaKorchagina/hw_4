#!/usr/bin/env bash
# Уровень 6: сеть, подсеть, группа безопасности, ВМ с публичным IP.
source "$(dirname "$0")/config.sh"

[ -f "$SSH_KEY" ] || ssh-keygen -t ed25519 -N "" -f "$SSH_KEY"
MYIP="$(curl -4 -fsS https://ifconfig.me)"
echo "Ваш внешний IP: $MYIP"

yc vpc network create --name $NET
yc vpc subnet create --name $SUBNET --network-name $NET --zone $ZONE --range 10.10.0.0/24

yc vpc security-group create --name hw4-sg-bastion --network-name $NET \
  --rule "direction=ingress,port=22,protocol=tcp,v4-cidrs=[$MYIP/32]" \
  --rule "direction=egress,from-port=1,to-port=65535,protocol=any,v4-cidrs=[0.0.0.0/0]"
SG=$(yc_get id vpc security-group get --name hw4-sg-bastion)

cloud_config bastion.yaml --
yc compute instance create --name hw4-vm --hostname hw4-vm --zone $ZONE \
  --platform standard-v3 --cores 2 --core-fraction 20 --memory 2 --preemptible \
  --create-boot-disk image-folder-id=standard-images,image-family=ubuntu-2404-lts,size=15,type=network-hdd \
  --network-interface "subnet-name=$SUBNET,nat-ip-version=ipv4,security-group-ids=[$SG]" \
  --metadata-from-file user-data=generated/bastion.yaml

IP=$(yc_get network_interfaces.0.primary_v4_address.one_to_one_nat.address compute instance get --name hw4-vm)
echo
echo "Готово. Подождите ~1 минуту и подключитесь:"
echo "  ssh -i $SSH_KEY student@$IP"
echo "Внутри ВМ: hostname && ip -brief address"
