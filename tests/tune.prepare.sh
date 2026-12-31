. $R/tests/files.prepare.sh
# Nothing here may reach the real speakers or the real monitor.
mkdir -p $T/bin; echo "Volume: 0.40" > $T/volume; echo 50 > $T/bright
cat > $T/bin/wpctl <<E
#!/bin/sh
case "\$1" in
	get-volume) cat $T/volume ;;
	set-volume) for a; do :; done; m=\$(grep -o ' .MUTED.' $T/volume); echo "Volume: \$(echo "\${a%\%}" | awk '{printf "%.2f", \$1 / 100}')\$m" > $T/volume ;;
	set-mute) v=\$(cut -d' ' -f1,2 $T/volume); [ "\$3" = 1 ] && echo "\$v [MUTED]" > $T/volume || echo "\$v" > $T/volume ;;
esac
E
cat > $T/bin/ddcutil <<E
#!/bin/sh
echo "\$*" >> $T/ddcutil.log
case "\$*" in *getvcp*) echo "VCP 10 C \$(cat $T/bright) 100" ;; *setvcp*) for a; do :; done; echo \$a > $T/bright ;; esac
E
printf '#!/bin/sh\nexit 1\n' > $T/bin/pactl
chmod +x $T/bin/*; export PATH=$T/bin:$PATH
