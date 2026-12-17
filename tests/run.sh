#!/usr/bin/env bash
cd "$(dirname "$0")/.."; M=$PWD/bin/sunshine-mirrors; pass=0; fail=0
check() { local n=$1; shift; if "$@" >/dev/null 2>&1; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $n"; fi; }
new() { W=$(mktemp -d); L=$W/r/etc/pacman.d/mirrorlist; REC=$W/r/var/lib/sunshine/mirrors/arch.sha256
  mkdir -p "$W/bin" "${L%/*}" "${REC%/*}"; printf 'Server = https://old.example/$repo/os/$arch\n' > "$L"; ours   # by default the current list is the tool's own
  printf '#!/bin/sh\necho ran >> %s\nfor a in "$@"; do case $a in --save=*) cp %s "${a#*=}";; esac; done\n[ -s %s ]\n' "$W/ranks" "$W/ranked" "$W/ranked" > "$W/bin/rate-mirrors"
  printf '#!/bin/sh\nexit 1\n' > "$W/bin/reflector"; printf '#!/bin/sh\nexit 1\n' > "$W/bin/pacman"
  for x in sudo pkexec su pacman-key; do printf '#!/bin/sh\nexit 97\n' > "$W/bin/$x"; done   # never the host's
  # curl: $W/dead = no network, $W/dead.HOST = that mirror is down, $W/time.HOST = its lastupdate
  cat > "$W/bin/curl" <<EOF
#!/bin/sh
for u; do :; done
h=\${u#https://}; h=\${h%%/*}
[ ! -f $W/dead ] && [ ! -f $W/dead.\$h ] || exit 22
case \$u in */lastupdate) cat $W/time.\$h 2>/dev/null || exit 22;; esac
EOF
  chmod +x "$W/bin/"*; : > "$W/ranked"; }
ours() { sha256sum < "$L" > "$REC"; touch -d '2 days ago' "$REC"; }
good() { for i in 1 2 3 4 5 6; do echo "Server = https://m$i.example/\$repo/os/\$arch"; done > "$W/ranked"; }
run() { SUNSHINE_ROOT=$W/r PATH=$W/bin:$PATH setpriv --no-new-privs "$M" "$@" >"$W/out" 2>&1; }
cur() { cat "$W/r/etc/pacman.d/mirrorlist"; }
new; good; run refresh arch; check "good list installed" grep -q m1.example "$W/r/etc/pacman.d/mirrorlist"; check "old list backed up" grep -q old.example "$W/r/etc/pacman.d/mirrorlist.sunshine-1"
run restore arch; check "restore" grep -q old.example "$W/r/etc/pacman.d/mirrorlist"
new; run refresh arch; check "empty ranking keeps list" bash -c "grep -q old.example $W/r/etc/pacman.d/mirrorlist"; check "empty ranking fails" bash -c "SUNSHINE_ROOT=$W/r PATH=$W/bin:\$PATH $M refresh arch; [ \$? = 1 ]"
new; good; sed -i '2s/https/http/' "$W/ranked"; run refresh arch; check "plain http rejected" bash -c "grep -q 'not HTTPS' $W/out && grep -q old.example $W/r/etc/pacman.d/mirrorlist"
new; good; sed -i '3,$d' "$W/ranked"; run refresh arch; check "too few rejected" bash -c "grep -q 'only 2 mirrors' $W/out && grep -q old.example $W/r/etc/pacman.d/mirrorlist"
new; good; : > "$W/dead"; run refresh arch; check "unreachable rejected" bash -c "grep -q 'none of the first three' $W/out && grep -q old.example $W/r/etc/pacman.d/mirrorlist"
new; run refresh chaotic; check "no chaotic list: fine" [ $? = 0 ]
# freshness
now=$(date +%s); old=$((now - 3 * 86400))
behind() { echo "$now" > "$W/time.geo.mirror.pkgbuild.com"; for i in "$@"; do echo "$old" > "$W/time.m$i.example"; done; }
first() { sed -n 's/^Server = https:\/\///p' "$L" | head -1 | cut -d/ -f1; }
new; good; behind 1; echo "$now" > "$W/time.m2.example"; run refresh arch; check "stale first mirror is passed over" [ "$(first)" = m2.example ]; check "stale mirror stays as a comment" grep -q '^# stale: Server = https://m1' "$L"
new; good; behind 1 2 3 4 5 6; run refresh arch; rc=$?; check "all stale: fails" [ $rc = 1 ]; check "all stale: old list kept" grep -q old.example "$L"
new; good; echo "$old" > "$W/time.m1.example"; run refresh arch; check "no reference: installed anyway" [ "$(first)" = m1.example ]; check "no reference: said so" grep -q 'freshness not checked' "$W/out"
# hand edits
new; good; echo '# mine' >> "$L"; run refresh arch; rc=$?; check "hand-edited list kept" grep -q '# mine' "$L"; check "kept is success" [ $rc = 0 ]; check "kept is said" grep -q 'kept' "$W/out"
run refresh arch --force; check "force replaces" [ "$(first)" = m1.example ]
new; good; echo '# mine' >> "$L"; : > "$W/dead.old.example"; run refresh arch; check "dead hand-edited list replaced" [ "$(first)" = m1.example ]; check "and backed up" grep -q '# mine' "$L.sunshine-1"
new; good; rm "$REC"; run refresh arch; check "unknown list without a record is kept" grep -q old.example "$L"
new; good; rm "$REC"; sed -i '1i # ARGS: rate-mirrors --allow-root arch' "$L"; run refresh arch; check "a list an earlier ranking wrote is ours" [ "$(first)" = m1.example ]
new; good; rm "$REC"; sed -i '1i ## Arch Linux repository mirrorlist' "$L"; run refresh arch; check "the image's uncommented stock list is ours" [ "$(first)" = m1.example ]
new; good; rm "$REC"; printf '## Arch Linux repository mirrorlist\n#Server = https://other.example/$repo/os/$arch\nServer = https://old.example/$repo/os/$arch\n' > "$L"; run refresh arch; check "a partly uncommented stock list is the user's" grep -q old.example "$L"
new; good; rm "$REC"; printf '#!/bin/sh\necho "Backup Files : /etc/pacman.d/mirrorlist [unmodified]"\n' > "$W/bin/pacman"; run refresh arch; check "the package's own file is ours" [ "$(first)" = m1.example ]
# age
new; good; run refresh arch; : > "$W/ranks"; run refresh arch; rc=$?; check "no new ranking within a day" [ ! -s "$W/ranks" ]; check "recent is success" [ $rc = 0 ]
run refresh arch --now; check "--now ranks again" [ -s "$W/ranks" ]
: > "$W/ranks"; : > "$W/dead.m1.example"; run refresh arch; check "a dead first mirror ranks again" [ -s "$W/ranks" ]
# never without a server
new; printf '#Server = https://x.example/$repo\n' > "$L"; run refresh arch; rc=$?; check "no server and no ranking: fails" [ $rc = 1 ]; check "but leaves the Arch geo mirror" grep -q '^Server = https://geo.mirror.pkgbuild.com/' "$L"
# a list another tool rewrote is the user's only while it is current
new; good; printf 'Server = https://stale.example/$repo/os/$arch\nServer = https://m9.example/$repo/os/$arch\n' > "$L"
echo "$now" > "$W/time.geo.mirror.pkgbuild.com"; echo "$old" > "$W/time.stale.example"; run refresh arch; check "foreign list with a stale first mirror is replaced" [ "$(first)" = m1.example ]; check "and backed up" grep -q stale.example "$L.sunshine-1"
new; good; printf 'Server = https://fresh.example/$repo/os/$arch\n' > "$L"; echo "$now" > "$W/time.geo.mirror.pkgbuild.com"; echo "$now" > "$W/time.fresh.example"; run refresh arch; check "foreign list that is current is kept" [ "$(first)" = fresh.example ]
# a LAN list (http, file) is the user's whatever the scheme
new; good; rm "$REC"; printf 'Server = http://lan.example/$repo/os/$arch\n' > "$L"; run refresh arch; check "http list kept" grep -q lan.example "$L"
new; good; rm "$REC"; printf 'Server = file:///srv/mirror/$repo/os/$arch\n' > "$L"; run refresh arch; check "file list kept" grep -q file:///srv "$L"
# the fallback line starts its own line
new; printf '#Server = https://x.example/$repo' > "$L"; run refresh arch; check "fallback not glued to a comment" grep -q '^Server = https://geo.mirror.pkgbuild.com/' "$L"
# the first backup (the list as found) is never pruned
new; good; echo '# found' >> "$L"; for i in 1 2 3 4 5; do run refresh arch --force; echo "# v$i" >> "$L"; done; check "the first backup stays" grep -q '# found' "$L.sunshine-orig"; check "rolling backups are capped" [ ! -e "$L.sunshine-4" ]
echo "passed $pass, failed $fail"; [ $fail = 0 ]
