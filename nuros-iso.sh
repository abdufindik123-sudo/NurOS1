#!/bin/sh
# NurOS: FreeBSD tabanli canli ISO (FreeBSD uzerinde, root ile)
set -eu
R=/tmp/root
REL=$(uname -r | sed 's/-p[0-9]*$//')
mkdir -p $R
for f in base kernel; do
  fetch -o /tmp/$f.txz https://download.freebsd.org/releases/amd64/$REL/$f.txz
  tar -xpf /tmp/$f.txz -C $R
  rm /tmp/$f.txz
done
cp /etc/resolv.conf $R/etc/
mount -t devfs devfs $R/dev
chroot $R env ASSUME_ALWAYS_YES=yes pkg bootstrap
chroot $R env ASSUME_ALWAYS_YES=yes pkg install -y xorg xf86-video-vesa xfce firefox tk86 dbus
chroot $R /usr/local/bin/dbus-uuidgen --ensure=/usr/local/etc/machine-id
chroot $R env ASSUME_ALWAYS_YES=yes pkg clean -a -y
umount $R/dev

echo '/dev/iso9660/NUROS / cd9660 ro 0 0' > $R/etc/fstab
echo 'vfs.root.mountfrom="cd9660:/dev/iso9660/NUROS"' >> $R/boot/loader.conf
cat >> $R/etc/rc.conf <<'CONF'
hostname="NurOS"
root_rw_mount="NO"
tmpmfs="YES"
tmpsize="768m"
varmfs="YES"
varsize="256m"
ifconfig_DEFAULT="DHCP"
dbus_enable="YES"
CONF

mkdir -p $R/usr/local/lib/firefox/distribution $R/usr/local/share/nuros
cat > $R/usr/local/lib/firefox/distribution/policies.json <<'JSON'
{ "policies": { "Homepage": { "URL": "https://duckduckgo.com", "StartPage": "homepage" } } }
JSON

# Dinamik ada: tikla, buyusun
cat > $R/usr/local/share/nuros/ada.tcl <<'TCL'
set big 0
wm overrideredirect . 1
label .l -bg black -fg white -font {Sans 11}
pack .l -fill both -expand 1
proc ciz {} {
  global big
  set w [expr {$big ? 360 : 170}]
  set h [expr {$big ? 90 : 30}]
  set t "NurOS"
  if {$big} { set t "NurOS\n[clock format [clock seconds] -format {%H:%M   %d.%m.%Y}]" }
  .l configure -text $t
  wm geometry . ${w}x${h}+[expr {([winfo screenwidth .] - $w) / 2}]+4
  raise .
}
proc tik {} { ciz; after 1000 tik }
bind .l <Button-1> { set big [expr {!$big}]; ciz }
tik
TCL

cat > $R/usr/local/share/nuros/xinitrc <<'X'
wish8.6 /usr/local/share/nuros/ada.tcl &
(sleep 8; firefox) &
exec startxfce4
X

cat > $R/etc/rc.local <<'LOCAL'
export PATH=$PATH:/usr/local/bin HOME=/tmp/nur
mkdir -p $HOME
/usr/local/bin/startx /usr/local/share/nuros/xinitrc > /tmp/x.log 2>&1 &
LOCAL

makefs -t cd9660 -o bootimage="i386;$R/boot/cdboot" -o no-emul-boot \
  -o rockridge -o label=NUROS nuros.iso $R
echo "Hazir: nuros.iso"
