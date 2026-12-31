. $R/tests/files.prepare.sh
mkdir -p "$H/仕事" $H/.config/tile-home; echo x > "$H/仕事/見積書 #1 100%.txt"; echo y > $H/plan-kwrite-notes.txt
# A browser and a Hermes that only write down what they were given.
mkdir -p $T/data/applications; printf '#!/bin/sh\necho "$@" >> %s/opened\n' $T > $T/open.sh; chmod +x $T/open.sh
printf '[Desktop Entry]\nType=Application\nName=Hermes Agent\nExec=%s hermes\nIcon=face-smile\n' $T/open.sh > $T/data/applications/com.nousresearch.hermes-bundled.desktop
printf '[Desktop Entry]\nType=Application\nName=Netz\nExec=%s web %%u\nIcon=globe\nMimeType=x-scheme-handler/https;x-scheme-handler/http;text/html;\n' $T/open.sh > $T/data/applications/netz.desktop
printf '[Default Applications]\nx-scheme-handler/https=netz.desktop\nx-scheme-handler/http=netz.desktop\ntext/html=netz.desktop\ntext/plain=org.kde.kwrite.desktop\n' > $T/config/mimeapps.list
