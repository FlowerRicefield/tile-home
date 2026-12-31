import QtQuick
import QtQuick3D
import QtQuick3D.AssetUtils

// The same as model.gd: a 3D file from the upper right, once, for its thumbnail (tile-home-qt --model FILE PICTURE).
Item {
    id: top
    width: 480; height: 360
    property url source
    readonly property bool ready: load.status === RuntimeLoader.Success
    readonly property bool bad: load.status === RuntimeLoader.Error
    readonly property string why: load.errorString
    function aim() {
        const a = load.bounds.minimum, b = load.bounds.maximum, r = b.minus(a).length() / 2, c = a.plus(b).times(0.5);
        if (!(r > 0)) return false;
        const d = Qt.vector3d(0.75, 0.5, 1).normalized();
        cam.position = c.plus(d.times(r / Math.sin(Math.PI / 12) * 1.25));
        cam.lookAt(c);
        cam.clipNear = r * 0.05; cam.clipFar = r * 20;
        return true;
    }
    View3D {
        anchors.fill: parent; camera: cam
        environment: SceneEnvironment { backgroundMode: SceneEnvironment.Color; clearColor: Qt.rgba(0.87, 0.89, 0.93, 1); antialiasingMode: SceneEnvironment.MSAA; antialiasingQuality: SceneEnvironment.High; tonemapMode: SceneEnvironment.TonemapModeLinear }
        PerspectiveCamera { id: cam; fieldOfView: 30 }
        DirectionalLight { eulerRotation: Qt.vector3d(-40, 35, 0); brightness: 1.1; ambientColor: Qt.rgba(0.6, 0.64, 0.72, 1) }
        DirectionalLight { eulerRotation: Qt.vector3d(-15, -130, 0); brightness: 0.4 }
        RuntimeLoader { id: load; source: top.source }
    }
}
