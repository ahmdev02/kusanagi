#!/bin/zsh
# Bungkus extension jadi dist/Kusanagi-<versi>.zxp
# Pakai: ZXPSIGN=/path/ke/ZXPSignCmd ./pack.sh
# Sertifikat (self-signed) + sandinya dibuat sekali di ~/.kusanagi-cert, JANGAN di-upload.
set -e
R="${0:A:h}"; : ${ZXPSIGN:?Isi ZXPSIGN dengan lokasi ZXPSignCmd}
V=$(sed -n 's/.*ExtensionBundleVersion="\([^"]*\)".*/\1/p' "$R/extension/CSXS/manifest.xml")
C="$HOME/.kusanagi-cert"; mkdir -p -m 700 "$C"
[ -f "$C/pass" ] || (umask 077; openssl rand -hex 24 > "$C/pass")
[ -f "$C/kusanagi.p12" ] || "$ZXPSIGN" -selfSignedCert ID Jakarta Kusanagi Kusanagi "$(<$C/pass)" "$C/kusanagi.p12" -validityDays 3650
"$R/build.sh"
S=$(mktemp -d); ditto --norsrc --noextattr "$R/extension" "$S/k"; find "$S/k" -name .DS_Store -delete
mkdir -p "$R/dist"; Z="$R/dist/Kusanagi-$V.zxp"; rm -f "$Z"
"$ZXPSIGN" -sign "$S/k" "$Z" "$C/kusanagi.p12" "$(<$C/pass)"
"$ZXPSIGN" -verify "$Z"; rm -r "$S"; ls -lh "$Z"
