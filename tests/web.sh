# A picture dragged out of a browser (Firefox) onto the bar: saved to Downloads, then into a pocket.
D=$H/ダウンロード
in_it(){ TILE_HOME_FILES=$H /usr/bin/python3 -c 'import sys; sys.path.insert(0,"backend"); import files as F; print(len(F.listing(F.POCKETS+"p1")["entries"]))'; }
missed(){ grep -ac "GET /index.html" $T/web.log; }
pg(){ grep -aoE 'PAGE [a-z]+' $T/app.log | tail -1 | cut -c6-; }
(cd $T/web; exec python3 -m http.server 8765 --bind 127.0.0.1) > $T/web.log 2>&1 & W=$!
# Its own home and profile: the user's browser is not touched.
HOME=$H MOZ_ENABLE_WAYLAND=1 firefox --no-remote --profile $T/ff http://127.0.0.1:8765/ > $T/ff.log 2>&1 & F=$!
sleep 14; N=$(ls $D | wc -l); B=$(in_it)
out(){ v move:900,$1 wait:.4 press wait:.3 move:906,$(($1 + 10)) move:920,$(($1 + 40)) move:930,$(($1 + 80)) wait:.3 move:905,1000 move:905,1042 wait:.5 release wait:${2:-2.5}; }
out 350; s w1; is "saved" "$(ls $D | wc -l)" $((N + 1)); dlg 3 0 .8; s w2; sleep 1; is "in the pocket, back to the browser" "$(in_it) $(pg)" "$((B + 1)) stage"
out 350; v key+1 key-1 wait:.8; s w3; is "Esc: kept in Downloads, not in the pocket" "$(ls $D | wc -l) $(in_it) $(pg)" "$((N + 2)) $((B + 1)) stage"
out 760 1.5; s w4; is "a link to a page: says so, stays" "$(ls $D | wc -l) $(missed) $(pg)" "$((N + 2)) 1 stage"
out 350; s w6; is "the browser is still in front to drag from" "$(ls $D | wc -l) $(pg)" "$((N + 3)) home"; v key+1 key-1 wait:.8
kill $W; sleep .5; out 350 1.5; s w5; is "site gone: says so, stays" "$(ls $D | wc -l) $(pg)" "$((N + 3)) stage"
kill $F; sleep 2
