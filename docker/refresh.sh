#!/bin/sh
# Runs beside the web server and keeps the page up to date. Turn it off with TARN_AUTO_UPDATE=off.
[ "${TARN_AUTO_UPDATE:-on}" = off ] && exit 0
W=/usr/share/nginx/html; H=$(cat /etc/tarn-home 2>/dev/null); [ -n "$H" ] || exit 0
(while true; do
  new=$(wget -qO- -T 20 "${H}version.json" | sed -n 's/.*"build": *\([0-9]*\).*/\1/p'); old=$(cat $W/build.txt)
  if [ -n "$new" ] && [ "$new" -gt "$old" ] && wget -qO $W/.new -T 60 "${H}docker.html" && tail -c 20 $W/.new | grep -q '</html>' && grep -q "\"build\": $new," $W/.new; then
    mv $W/.new $W/index.html && echo "$new" > $W/build.txt && echo "Tarn updated to build $new"
  fi; rm -f $W/.new; sleep "${TARN_UPDATE_SECONDS:-1800}"
done) &
