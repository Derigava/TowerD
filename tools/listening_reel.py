"""Join cues at their recorded level with a quarter-second gap for A/B review."""
from pathlib import Path
import subprocess
import sys
from wave import open as wave_open

folder, dest = map(Path,sys.argv[1:3])
cues = ["ui_click","ui_error","turret_shoot","hit_generic","enemy_death",
        "rocket_explode","tower_upgrade","wave_clear","victory","defeat"]
with wave_open(str(dest),"wb") as track:
    track.setparams((1,2,32000,0,"NONE",""))
    for name in cues:
        result = subprocess.run(["ffmpeg","-loglevel","error","-i",str(folder/(name+".wav")),
                                  "-ar","32000","-ac","1","-f","s16le","-"],
                                 stdout=subprocess.PIPE,check=True)
        track.writeframes(result.stdout)
        track.writeframes(bytes(16000))
