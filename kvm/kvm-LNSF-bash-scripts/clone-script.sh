#!/bin/bash
## Script for building VMs for Hands-On Linux webinar

# Set script to `chmod +x` and run with `sudo`

start=$SECONDS

echo
printf "\n\033[7;32mSTARTING KVM BUILD PROCESS IN 5 SECONDS! \033[0m"
echo
sleep 5
echo

virt-clone -o template-deb1-10.0.2.51-debian13-GNOME -n HLNS-deb1-10.0.2.51 -f /home/dpro/VMs/HLNS-deb1-10.0.2.51.qcow 
virsh start HLNS-deb1-10.0.2.51

virt-clone -o template-deb2-10.0.2.52-debian13-GNOME -n HLNS-deb2-10.0.2.52 -f /home/dpro/VMs/HLNS-deb2-10.0.2.52.qcow
virsh start HLNS-deb2-10.0.2.52

virt-clone -o template-centos1-10.0.2.71-GNOME -n HLNS-centos1-10.0.2.71 -f /home/dpro/VMs/HLNS-centos1-10.0.2.71.qcow
virsh start HLNS-centos1-10.0.2.71 

virt-clone -o template-centos2-10.0.2.72-GNOME -n HLNS-centos2-10.0.2.72 -f /home/dpro/VMs/HLNS-centos2-10.0.2.72.qcow
virsh start HLNS-centos2-10.0.2.72 

virt-clone -o template-debserver-10.0.2.85-NOGUI -n HLNS-debserver-10.0.2.85 -f /home/dpro/VMs/HLNS-debserver-10.0.2.85.qcow
virsh start HLNS-debserver-10.0.2.85 

virt-clone -o template-ubuntu-server-10.0.2.86-v26.04-NOGUI -n HLNS-ubuntu-server-10.0.2.86 -f /home/dpro/VMs/HLNS-ubuntu-server-10.0.2.86.qcow
virsh start HLNS-ubuntu-server-10.0.2.86 

echo
printf "\n\033[7;32mALL VIRTUAL MACHINES ARE BUILT! \033[0m"
echo
echo
sleep 1

printf "\n\033[7;31mWAITING 60 SECONDS FOR SYSTEMS TO INITIALIZE - PING CHECK......\033[0m\n\n"
sleep 60

ansible all --private-key /home/dpro/.ssh/lnsf-ed25519 -i inventory -u root -m ping

printf "\n\033[7;31mWAITING 10 SECONDS BEFORE RUNNING THE PLAYBOOK......\033[0m\n\n"
sleep 10

# added -vvv for verbose mode
ansible-playbook playbook.yml --private-key  /home/dpro/.ssh/lnsf-ed25519 -i inventory -u root

printf "\n\033[7;31mWAITING 5 SECONDS BEFORE INITIATING SHUTDOWN OF VMS......\033[0m\n\n"
sleep 5

virsh shutdown HLNS-deb1-10.0.2.51
virsh shutdown HLNS-deb2-10.0.2.52
virsh shutdown HLNS-centos1-10.0.2.71
virsh shutdown HLNS-centos2-10.0.2.72
virsh shutdown HLNS-debserver-10.0.2.85
virsh shutdown HLNS-ubuntu-server-10.0.2.86


printf "\n\033[7;32mPROCESS COMPLETE! \033[0m"
echo
printf "\nTime to complete = %s seconds" "$SECONDS"
echo

