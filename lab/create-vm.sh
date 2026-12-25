#!/usr/bin/env bash
# usage: lab/create-vm.sh NAME IP PUBLIC_KEY_FILE
# creates an AlmaLinux 9 VM on Linux with KVM, on libvirt's default network
set -euo pipefail

name=${1:?usage: create-vm.sh NAME IP PUBLIC_KEY_FILE}
ip=${2:?usage: create-vm.sh NAME IP PUBLIC_KEY_FILE}
key=$(cat "${3:?usage: create-vm.sh NAME IP PUBLIC_KEY_FILE}")

export LIBVIRT_DEFAULT_URI=qemu:///system
repo=$(cd "$(dirname "$0")/.." && pwd)
cache="$HOME/.cache/secure-app-deploy"
url=https://repo.almalinux.org/almalinux
image=AlmaLinux-9-GenericCloud-latest.x86_64.qcow2
fingerprint=BF18AC2876178908D6E71267D36CB86CB86B3716
mac=$(printf '52:54:00:5a:d0:%02x' "${ip##*.}")

if virsh dominfo "$name" > /dev/null 2>&1; then
  echo "a VM called $name already exists" >&2
  exit 1
fi

mkdir -p "$cache"
cd "$cache"
if [ ! -f "$image" ]; then
  curl -fO "$url/RPM-GPG-KEY-AlmaLinux-9"
  curl -fO "$url/9/cloud/x86_64/images/CHECKSUM"
  curl -fO "$url/9/cloud/x86_64/images/CHECKSUM.asc"
  curl -f -o "$image.part" "$url/9/cloud/x86_64/images/$image"
  mv "$image.part" "$image"
fi

# only AlmaLinux's own key may vouch for the image
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
gpg --homedir "$tmp" --quiet --import RPM-GPG-KEY-AlmaLinux-9
if ! gpg --homedir "$tmp" --status-fd 1 --verify CHECKSUM.asc CHECKSUM 2> /dev/null |
  grep "VALIDSIG $fingerprint" > /dev/null; then
  echo "the image list isn't signed by AlmaLinux, stopping" >&2
  exit 1
fi
sha256sum --ignore-missing -c CHECKSUM

sed "s|REPLACE_WITH_YOUR_PUBLIC_KEY|$key|; s/app-lab/$name/" "$repo/lab/user-data.example" > "$tmp/user-data"

sudo qemu-img convert -O qcow2 "$image" "/var/lib/libvirt/images/$name.qcow2"
sudo qemu-img resize "/var/lib/libvirt/images/$name.qcow2" 30G
virsh net-update default add ip-dhcp-host "<host mac='$mac' name='$name' ip='$ip'/>" --live --config
sudo virt-install --connect qemu:///system \
  --name "$name" --memory 4096 --vcpus 2 --cpu host-passthrough \
  --import --disk "path=/var/lib/libvirt/images/$name.qcow2,format=qcow2,bus=virtio" \
  --network "network=default,mac=$mac,model=virtio" \
  --os-variant almalinux9 --cloud-init "user-data=$tmp/user-data" \
  --graphics none --noautoconsole
echo "$name is starting at $ip"
