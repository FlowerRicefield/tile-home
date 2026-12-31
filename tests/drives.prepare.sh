. $R/tests/pockets.prepare.sh
# Two "drives": a slow one with attributes, and one that cannot keep any.
export TILE_HOME_MEDIA=$(mktemp -d /dev/shm/tile-home-test.XXXX); mkdir -p "$TILE_HOME_MEDIA/古いディスク/写真/slow" $TILE_HOME_MEDIA/USB $T/py
cp $D/IMG_3.png "$TILE_HOME_MEDIA/古いディスク/写真/海.png"; /usr/bin/setfattr -n user.tile-home.project -v 旅行 "$TILE_HOME_MEDIA/古いディスク/写真/海.png"
cat > $T/py/sitecustomize.py <<'E'
import errno, os, time
s, d = os.setxattr, os.scandir
def setxattr(p, *a, **k):
    if "/USB/" in str(p): raise OSError(errno.ENOTSUP, "no")
    return s(p, *a, **k)
def scandir(p="."):
    if str(p).endswith("/slow"): time.sleep(8)
    return d(p)
os.setxattr, os.scandir = setxattr, scandir
E
export PYTHONPATH=$T/py
echo '[{"id":"p1","name":"旅行","rules":[["project","旅行"]],"all":false,"made":1}]' > $H/.config/tile-home/pockets.json
