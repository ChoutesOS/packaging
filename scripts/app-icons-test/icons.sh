#!/usr/bin/env bash
# The picture the desktop uses for each icon name.
export XDG_DATA_DIRS=/var/lib/flatpak/exports/share:/usr/local/share:/usr/share
kreadconfig6 --file kdeglobals --group Icons --key Theme
for d in /usr/share/applications /var/lib/flatpak/exports/share/applications; do
  grep -h -m1 '^Icon=' "$d"/*.desktop 2> /dev/null
done | cut -d= -f2- | sort -u | while read -r i; do echo "$i -> $(kiconfinder6 "$i" 2> /dev/null | tail -1)"; done
for i in folder folder-download text-x-generic application-pdf network-wireless audio-volume-high user-trash system-search; do
  echo "system $i -> $(kiconfinder6 "$i" 2> /dev/null | tail -1)"
done
