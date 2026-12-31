# The pictures in the README:  DO=tests/clean/pictures.sh bash tests/clean/run.sh
v wait:3; s home
v key+125 key+18 key-18 key-125 wait:5; s files; v key+125 key+23 key-23 key-125 wait:1.5 key+108 key-108 key+108 key-108 key+108 key-108 key+108 key-108 wait:1.5; s settings
v key+1 key-1 wait:1; kate "$H/Downloads/Plan for the week.md" >/dev/null 2>&1 & sleep 7; gwenview "$H/Pictures/$(ls $H/Pictures | sed -n 3p)" >/dev/null 2>&1 & sleep 7
v key+125 key+17 key-17 key-125 wait:2 move:1084,192 wait:.2 click wait:4; s split
v key+125 key+33 key-33 key-125 wait:1 key+32 key-32 key+24 key-24 wait:1.2; s search
