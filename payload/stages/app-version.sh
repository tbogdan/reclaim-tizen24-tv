export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
# Print the installed version of one kit app. The installer puts the PKG/APPID line of the app stage
# before this file. Output: KIT_APPVER=<version>, "absent" (not installed) or "unknown" (unreadable).
D=/opt/usr/apps/$PKG
if [ ! -d "$D" ]; then
  echo "KIT_APPVER=absent"
  exit 0
fi
F="$D/res/wgt/config.xml"
[ -f "$F" ] || F="$(find "$D" -name config.xml 2>/dev/null | head -1)"
V=""
if [ -f "$F" ]; then
  V="$(tr '\r\n\t' '   ' < "$F" | awk 'match($0, /<widget [^>]*>/) { t = substr($0, RSTART, RLENGTH); if (match(t, / version="[^"]*"/)) print substr(t, RSTART + 10, RLENGTH - 11) }')"
fi
echo "KIT_APPVER=${V:-unknown}"
exit 0
