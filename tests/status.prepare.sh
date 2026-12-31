. $R/tests/files.prepare.sh
# A sound server of our own: pactl tells what is written to $T/news, wpctl reads $T/volume.
mkdir -p $T/bin; mkfifo $T/news; echo "Volume: 0.40" > $T/volume
printf '#!/bin/sh\n[ "$1" = subscribe ] && exec cat %s/news\n' $T > $T/bin/pactl
printf '#!/bin/sh\n[ "$1" = get-volume ] && cat %s/volume\n' $T > $T/bin/wpctl
chmod +x $T/bin/*; export PATH=$T/bin:$PATH; exec 8<>$T/news
