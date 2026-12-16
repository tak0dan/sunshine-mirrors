# sunshine-mirrors

Ranks the Arch (and Chaotic-AUR) mirror lists with `rate-mirrors` (or `reflector`). A new list replaces the old one only when it has enough
mirrors, every mirror is HTTPS, one of the first three really serves the database and the first Arch mirror is at most a day behind;
the last three lists are kept (`restore`). A list you edited by hand is kept while it answers, and a ranking younger than a day is
not repeated.

`sunshine-mirrors status | refresh [arch|chaotic|all] [--force] [--now] | restore [arch|chaotic]`; weekly `sunshine-mirrors.timer` (not enabled by itself).

Replaces the mirror step of the updater. The "enough mirrors" rule follows Garuda Update; the idea of a mirror tool with checks follows
EndeavourOS's rankmirrors. The code is new. Tests: `tests/run.sh`.
