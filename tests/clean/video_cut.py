#!/usr/bin/python3
"""Captions for what video.sh filmed:  video_cut.py FOLDER_OF_THE_SANDBOX   (writes docs/tile-home.mp4 and .webp)"""
import os, subprocess, sys, tempfile
D, R = sys.argv[1], os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
film = os.path.join(D, "film.mkv")
marks = [l.split() for l in open(os.path.join(D, "marks"))]
at = {n: float(t) - float(marks[0][0]) for t, n in marks}
length = float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", film]))
late = at["stop"] - length
CAPTIONS = [("tiles", "open", "Pick an app"), ("open", "home", "Enter   opens it from its tile"), ("home", "again", "Super   back home"),
            ("again", "search", "Super   back to the app"), ("search", "split", "Super + F   search apps, files and the web"),
            ("split", "drag", "Super + W   two apps side by side"), ("drag", "files", "Drag the divider"), ("files", "tasks", "Super + E   files"),
            ("tasks", "end", "Super + Tab   open apps"), ("end", "stop", "Super   home")]
tmp, steps = tempfile.mkdtemp(), ["fps=60"]
for k, (a, b, text) in enumerate(CAPTIONS):
    with open(f"{tmp}/{k}", "w") as f:
        f.write(text)
    x, y = at[a] - late + .05, at[b] - late
    top = 168 if a in ("tiles", "home", "end") else 896      # not over the row of icons on the home screen
    steps.append(f"drawtext=fontfile={R}/fonts/LINESeedJP-Bold.ttf:textfile={tmp}/{k}:fontsize=34:fontcolor=white:box=1:boxcolor=0x3a3a40@0.92:"
                 f"boxborderw=22|34:x=(w-text_w)/2:y={top}:alpha='min(1\\,min((t-{x:.2f})/0.18\\,({y:.2f}-t)/0.18))':enable='between(t,{x:.2f},{y:.2f})'")
steps += [f"trim=start={max(0, at['tiles'] - late - .7):.2f}", "setpts=PTS-STARTPTS"]
ff = ["/usr/bin/ffmpeg", "-v", "error", "-y", "-i"]
mp4 = os.path.join(R, "docs/tile-home.mp4")
subprocess.run([*ff, film, "-vf", ",".join(steps), "-c:v", "libx264", "-preset", "slow", "-crf", "21", "-pix_fmt", "yuv420p", "-movflags", "+faststart", mp4], check=True)
subprocess.run([*ff, mp4, "-vf", "fps=24,scale=960:-1:flags=lanczos", "-c:v", "libwebp_anim", "-lossless", "0", "-q:v", "74", "-compression_level", "5", "-loop", "0",
                mp4[:-3] + "webp"], check=True)
