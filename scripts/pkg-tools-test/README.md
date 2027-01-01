# Test of the package tools and the choutes command

`run.sh OLD NEW` makes a small ChoutesOS in a container that starts and restarts like a computer,
installs the packages of OLD, updates it to the packages of NEW the way a computer does (download,
restart, the update before login), and then checks: `pacman` and the other tools are not found by
anyone, `choutes` installs, removes, updates and repairs, and a newer version of the tools, a new
signing key, install scripts and hooks all work.

`text-check.py` checks that every line has a translation in every language.
`path-check.py` finds files that still call a package tool in `/usr/bin`, where it is no longer.
`real.sh` runs in a container with the internet: the real tools, an app from the AUR, and Windows App Support.

OLD and NEW are folders with the built packages `choutes-settings` and those of `choutes-apps`.
