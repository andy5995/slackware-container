#!/bin/bash
# Generate a very minimal filesystem from slackware

set -ev

if [ -z "$ARCH" ]; then
  case "$( uname -m )" in
    i?86) ARCH="" ;;
    arm*) ARCH=arm ;;
       *) ARCH=64 ;;
  esac
fi

LATEST_STABLE="15.0"
BUILD_NAME=${BUILD_NAME:-"slackware"}
RELEASENAME=${RELEASENAME:-"slackware${ARCH}"}
RELEASE=${RELEASE:-"${RELEASENAME}-${VERSION}"}

# Check if 'current' is a substring of RELEASE and set VERSION accordingly
if [[ "$RELEASE" == *"current"* ]]; then
    VERSION='current'
else
    VERSION=${VERSION:-$LATEST_STABLE}
fi

# Unless MIRROR is set, use the first of these that has the release.
MIRRORS="https://mirrors.kernel.org/slackware \
	https://slackware.osuosl.org"
if [ -z "$MIRROR" ]; then
	for m in $MIRRORS ; do
		if curl -fsSIL --connect-timeout 10 --max-time 30 -o /dev/null "${m}/${RELEASE}/isolinux/initrd.img" ; then
			MIRROR=$m
			break
		fi
		echo "Mirror not usable: ${m}" >&2
	done
	if [ -z "$MIRROR" ]; then
		echo "No usable mirror for ${RELEASE}" >&2
		exit 1
	fi
fi

# Slackware Linux Project <security@slackware.com>
SIGNING_KEY=${SIGNING_KEY:-"EC5649DA401E22ABFA6736EF6A4463C040102233"}

CACHEFS=${CACHEFS:-"/tmp/${BUILD_NAME}/${RELEASE}"}
ROOTFS=${ROOTFS:-"/tmp/rootfs-${RELEASE}"}
CWD=$(pwd)

base_pkgs="a/aaa_base \
	a/aaa_libraries \
	a/coreutils \
	a/aaa_glibc-solibs \
	a/aaa_terminfo \
	a/pam \
	a/cracklib \
	a/libpwquality \
	a/e2fsprogs \
	a/nvi \
	a/pkgtools \
	a/shadow \
	a/tar \
	a/xz \
	a/bash \
	a/etc \
	a/gzip \
	l/pcre2 \
	l/libpsl \
	n/wget \
	n/gnupg \
	a/elvis \
	ap/slackpkg \
	l/ncurses \
	a/bin \
	a/bzip2 \
	a/grep \
	a/acl \
	l/pcre \
	l/gmp \
 	a/attr \
	a/sed \
	a/dialog \
	a/file \
	a/gawk \
	a/time \
	a/gettext \
	a/libcgroup \
	a/patch \
	a/sysfsutils \
	a/time \
	a/tree \
	a/utempter \
	a/which \
	a/util-linux \
	a/elogind \
	l/libseccomp \
	n/libmnl \
	l/mpfr \
	l/libunistring \
	ap/diffutils \
	a/procps \
	n/net-tools \
	a/findutils \
	n/iproute2 \
	n/openssl \
	ap/nano"

function fetch() {
	mkdir -p "$(dirname "${CACHEFS}/${1}")"
	echo "Fetching ${MIRROR}/${RELEASE}/${1}" >&2
	curl -fsS --retry 3 -o "${CACHEFS}/${1}.part" "${MIRROR}/${RELEASE}/${1}" || return 1
	mv "${CACHEFS}/${1}.part" "${CACHEFS}/${1}"
}

# Fetch CHECKSUMS.md5 and check that it was signed by SIGNING_KEY
function fetch_checksums() {
	local gpghome status
	fetch GPG-KEY && fetch CHECKSUMS.md5 && fetch CHECKSUMS.md5.asc || return 1
	gpghome=$(mktemp -d)
	gpg --homedir "$gpghome" --batch --quiet --import "${CACHEFS}/GPG-KEY" || true
	status=$(gpg --homedir "$gpghome" --batch --status-fd 1 --verify \
		"${CACHEFS}/CHECKSUMS.md5.asc" "${CACHEFS}/CHECKSUMS.md5" 2>/dev/null) || true
	rm -rf "$gpghome"
	# the last field of VALIDSIG is the primary key's fingerprint
	if ! grep -q "^\[GNUPG:\] VALIDSIG .* ${SIGNING_KEY}\$" <<< "$status" ; then
		echo "CHECKSUMS.md5 is not signed by ${SIGNING_KEY}" >&2
		return 1
	fi
}

function checksum_ok() {
	local want
	want=$(awk -v f="./${1}" '$2 == f { print $1 }' "${CACHEFS}/CHECKSUMS.md5")
	[ -n "$want" ] && [ "$want" = "$(md5sum < "${CACHEFS}/${1}" | cut -d ' ' -f 1)" ]
}

# List the packages under a directory of the release, relative to it. This uses
# the signed CHECKSUMS.md5 because the mirror's FILE_LIST files are not signed.
function signed_paths() {
	awk -v d="./${1}/" 'index($2, d) == 1 && $2 ~ /\.t.z$/ { print substr($2, length(d) + 1) }' \
		"${CACHEFS}/CHECKSUMS.md5"
}

# set -e is not inherited by $(cacheit ...), so failures return explicitly
function cacheit() {
	file=$1
	if [ ! -f "${CACHEFS}/${file}" ] || ! checksum_ok "$file" ; then
		fetch "$file" || return 1
		if ! checksum_ok "$file" ; then
			echo "Checksum mismatch: ${file}" >&2
			return 1
		fi
	fi
	echo "/cdrom/${file}"
}

mkdir -p $ROOTFS $CACHEFS

fetch_checksums

cacheit "isolinux/initrd.img"

cd $ROOTFS
# extract the initrd to the current rootfs
## ./slackware64-14.2/isolinux/initrd.img:    gzip compressed data, last modified: Fri Jun 24 21:14:48 2016, max compression, from Unix, original size 68600832
## ./slackware64-current/isolinux/initrd.img: XZ compressed data
if $(file ${CACHEFS}/isolinux/initrd.img | grep -wq XZ) ; then
	xzcat "${CACHEFS}/isolinux/initrd.img" | cpio -idvm --null --no-absolute-filenames
else
	zcat "${CACHEFS}/isolinux/initrd.img" | cpio -idvm --null --no-absolute-filenames
fi

if stat -c %F $ROOTFS/cdrom | grep -q "symbolic link" ; then
	rm $ROOTFS/cdrom
fi
mkdir -p $ROOTFS/{mnt,cdrom,dev,proc,sys}

for dir in cdrom dev sys proc ; do
	if mount | grep -q $ROOTFS/$dir  ; then
		umount $ROOTFS/$dir
	fi
done

mount --bind $CACHEFS ${ROOTFS}/cdrom
mount -t devtmpfs none ${ROOTFS}/dev
mount --bind -o ro /sys ${ROOTFS}/sys
mount --bind /proc ${ROOTFS}/proc

mkdir -p mnt/etc
cp etc/ld.so.conf mnt/etc

# older versions than 13.37 did not have certain flags
install_args=""
if [ -f ./sbin/upgradepkg ] &&  grep -qw terse ./sbin/upgradepkg ; then
	install_args="--install-new --reinstall --terse"
elif [ -f ./usr/lib/setup/installpkg ] &&  grep -qw terse ./usr/lib/setup/installpkg ; then
	install_args="--terse"
fi

# an update in upgradepkg during the 14.2 -> 15.0 cycle changed/broke this
root_env=""
root_flag="--root /mnt"
if [ "$VERSION" = "current" ] || [ "${VERSION}" = "15.0" ]; then
	root_env='ROOT=/mnt'
	root_flag=''
fi

relbase=$(echo ${RELEASE} | cut -d- -f1)
signed_paths "$relbase" > ${CACHEFS}/paths
signed_paths patches > ${CACHEFS}/paths-patches
signed_paths extra > ${CACHEFS}/paths-extra
for pkg in ${base_pkgs}
do
	path=$(grep "^packages/$(basename "${pkg}")-" ${CACHEFS}/paths-patches | cut -d : -f 1)
	if [ ${#path} -eq 0 ] ; then
		path=$(grep ^${pkg}- ${CACHEFS}/paths | cut -d : -f 1)
		if [ ${#path} -eq 0 ] ; then
			path=$(grep "^$(basename "${pkg}")/$(basename "${pkg}")-" ${CACHEFS}/paths-extra | cut -d : -f 1)
			if [ ${#path} -eq 0 ] ; then
				echo "$pkg not found" >&2
				exit 1
			else
				l_pkg=$(cacheit extra/$path)
			fi
		else
			l_pkg=$(cacheit $relbase/$path)
		fi
	else
		l_pkg=$(cacheit patches/$path)
	fi
	if [ -e ./sbin/upgradepkg ] ; then
		echo PATH=/bin:/sbin:/usr/bin:/usr/sbin \
		ROOT=/mnt \
		chroot . /sbin/upgradepkg ${root_flag} ${install_args} ${l_pkg}
		PATH=/bin:/sbin:/usr/bin:/usr/sbin \
		ROOT=/mnt \
		chroot . /sbin/upgradepkg ${root_flag} ${install_args} ${l_pkg}
	else
		echo PATH=/bin:/sbin:/usr/bin:/usr/sbin \
		ROOT=/mnt \
		chroot . /usr/lib/setup/installpkg ${root_flag} ${install_args} ${l_pkg}
		PATH=/bin:/sbin:/usr/bin:/usr/sbin \
		ROOT=/mnt \
		chroot . /usr/lib/setup/installpkg ${root_flag} ${install_args} ${l_pkg}
	fi
done

cd mnt

PATH=/bin:/sbin:/usr/bin:/usr/sbin \
chroot . /bin/sh -c '/sbin/ldconfig'

# slackpkg would normally do this on first invocation
if [ ! -e ./root/.gnupg ] ; then
	cacheit "GPG-KEY"
	cp ${CACHEFS}/GPG-KEY .
	GPGBIN=gpg$([ "$VERSION" = "current" ] && echo 1) || true
	echo PATH=/bin:/sbin:/usr/bin:/usr/sbin \
	chroot . /usr/bin/$GPGBIN --import GPG-KEY
	PATH=/bin:/sbin:/usr/bin:/usr/sbin \
	chroot . /usr/bin/$GPGBIN --import GPG-KEY
	rm GPG-KEY
fi

set -x
echo "export TERM=linux" >> etc/profile.d/term.sh
chmod +x etc/profile.d/term.sh
echo ". /etc/profile" > .bashrc
# the image has no ca-certificates, so slackpkg needs http
echo "${MIRROR/#https:/http:}/${RELEASE}/" >> etc/slackpkg/mirrors
sed -i 's/DIALOG=on/DIALOG=off/' etc/slackpkg/slackpkg.conf
sed -i 's/POSTINST=on/POSTINST=off/' etc/slackpkg/slackpkg.conf
sed -i 's/SPINNING=on/SPINNING=off/' etc/slackpkg/slackpkg.conf
if [ "$VERSION" = "current" ] ; then
	mkdir -p var/lib/slackpkg
	touch var/lib/slackpkg/current
fi

if [ ! -f etc/rc.d/rc.local ] ; then
	mkdir -p etc/rc.d
	cat >> etc/rc.d/rc.local <<EOF
#!/bin/sh
#
# /etc/rc.d/rc.local:  Local system initialization script.

EOF
	chmod +x etc/rc.d/rc.local
fi

# now some cleanup of the minimal image
set +x
rm -rf usr/share/locale/*
rm -rf usr/man/*
find usr/share/terminfo/ -type f ! -name 'linux' -a ! -name 'xterm' -a ! -name 'screen.linux' -exec rm -f "{}" \;
umount $ROOTFS/dev
rm -f dev/* # containers should expect the kernel API (`mount -t devtmpfs none /dev`)

tar --numeric-owner -cf- . > ${CWD}/${RELEASE}.tar
ls -sh ${CWD}/${RELEASE}.tar

for dir in cdrom dev sys proc ; do
	if mount | grep -q $ROOTFS/$dir  ; then
		umount $ROOTFS/$dir
	fi
done

chown $SUDO_USER:$SUDO_USER ${CWD}/${RELEASE}.tar
