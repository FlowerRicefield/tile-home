# A game controller, Qt version only:  UI=qt bash tests/sandbox.sh tests/pad.sh
# Buttons are numbered as in SDL: 0 A, 1 B, 2 X, 3 Y, 5 guide, 6 start, 7 L3, 8 R3, 9 LB, 10 RB, 11 up, 12 down, 13 left, 14 right
# shell.py reads pads by itself and shakes only one that was just touched: 999 is a button that means nothing to it.
near(){ echo "k 999 1" >&9; echo "k 999 0" >&9; }
b(){ for x in "$@"; do near; echo "b $x 1" >&8; sleep .08; echo "b $x 0" >&8; sleep .3; done; }
a(){ near; echo "a $1 $2" >&8; sleep ${3:-.15}; echo "a $1 0" >&8; sleep .3; }
pg(){ grep -aoE 'PAGE [a-z]+' $T/app.log | tail -1 | cut -c6-; }
buzz(){ grep -a buzz $T/pad.log | tail -1 | cut -c6-; }
sleep 1; s p0
b 14; is "d-pad: a push on the right" "$(buzz)" "push>"; b 13; is "and on the left" "$(buzz)" "push<"
b 11; is "nothing further up" "$(buzz)" edge
a 0 32767; is "stick: a light one" "$(buzz)" "move>"; a 0 -32767
N=$(grep -ac 'buzz move' $T/pad.log); a 1 32767; a 0 32767 .8; M=$(grep -ac 'buzz move' $T/pad.log); is "held, it goes on" "$([ $((M - N)) -ge 4 ] && echo yes)" yes; s p2
b 11; b 2; sleep .5; s p4; b 1; is "B closes the menu" "$(buzz) $(pg)" "back "
v key+125 key+18 key-18 key-125 wait:2; is "files" "$(pg)" files; s p6; b 14; b 6; sleep 1; s p7; b 6; sleep .6; b 3; sleep 1; s p8
b 10; sleep 1; s p9; b 9; sleep 1; b 1; sleep 1; is "B goes back" "$(pg)" home
b 12; b 14; near; b 0; sleep 1.5; s p10; echo "a round button: $(pg)"
b 5; sleep 1.2; is "guide goes home" "$(pg)" home
