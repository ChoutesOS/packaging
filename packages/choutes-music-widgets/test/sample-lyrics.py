#!/usr/bin/env python3
# Puts lines for the test track in the lyrics cache of the lyrics widget, so the test shows a
# lyrics line without looking one up. The lines are written for this test.
import hashlib
import json
import pathlib
import sqlite3
import sys
import time

name = "SpotifyLyricsCache"
base = pathlib.Path(sys.argv[1]) / "plasmashell/QML/OfflineStorage/Databases"
base.mkdir(parents=True, exist_ok=True)
stem = base / hashlib.md5(name.encode()).hexdigest()
stem.with_suffix(".ini").write_text(
    "[General]\nDescription=Lyrics cache for the Spotify Lyrics widget\nDriver=QSQLITE\n"
    f"EstimatedSize=50000000\nName={name}\nVersion=\n")
words = ["ChoutesOS sample line one", "The widgets show while music plays",
         "And hide again when a video starts", "This is only a test track"]
lines = [{"time": i * 3.0, "text": words[i % len(words)], "order": i} for i in range(60)]
db = sqlite3.connect(stem.with_suffix(".sqlite"))
db.execute("CREATE TABLE IF NOT EXISTS lyrics (key TEXT PRIMARY KEY, status TEXT, data TEXT, saved INTEGER)")
db.execute("INSERT OR REPLACE INTO lyrics VALUES (?, ?, ?, ?)",
           ("choutesos test|sample song", "synced", json.dumps(lines), int(time.time() * 1000)))
db.commit()
