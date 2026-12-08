#!/bin/bash

# Set script to `chmod +x` and run with `sudo`

start=$SECONDS

echo
printf "\n\033[7;31mSTARTING KVM DESTROY PROCESS IN 5 SECONDS! \033[0m"
echo
sleep 5

virsh destroy HLNS-deb1-10.0.2.51
virsh undefine HLNS-deb1-10.0.2.51 --wipe-storage --remove-all-storage

virsh destroy HLNS-deb2-10.0.2.52
virsh undefine HLNS-deb2-10.0.2.52 --wipe-storage --remove-all-storage

virsh destroy HLNS-centos1-10.0.2.71
virsh undefine HLNS-centos1-10.0.2.71 --wipe-storage --remove-all-storage

virsh destroy HLNS-centos2-10.0.2.72
virsh undefine HLNS-centos2-10.0.2.72 --wipe-storage --remove-all-storage

virsh destroy HLNS-debserver-10.0.2.85
virsh undefine HLNS-debserver-10.0.2.85 --wipe-storage --remove-all-storage

virsh destroy HLNS-ubuntu-server-10.0.2.86
virsh undefine HLNS-ubuntu-server-10.0.2.86 --wipe-storage --remove-all-storage


printf "\n\033[7;32mPROCESS COMPLETE! \033[0m"
echo
printf "\nTime to complete = %s seconds" "$SECONDS"
echo
