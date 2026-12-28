import QtQuick
import QtQuick.Window
import QtQuick3D
import QtWayland.Compositor
import QtWayland.Compositor.XdgShell

WaylandCompositor {
    id: compositor
    socketName: hostSocket
    property alias win: window
    property var slabs: hostFlat ? [flat0, flat1] : [slab0, slab1]
    property var tops: [null, null]
    property int focused: 0

    function hostKey(n) {
        if (n === 1) { view.tilt = 0; view.zoom = 1 }
        else if (n === 2) view.tilt = view.tilt ? 0 : 30
        else if (n === 3) view.zoom *= 1.25       // farther
        else if (n === 4) view.zoom /= 1.25       // closer
        else if (n === 6) focusSlab(1 - focused)
        else if (n === 7) view.yaw = view.yaw ? 0 : 20
        else if (n === 8) resizer.running = !resizer.running
        else if (n === 9) view.follow = !view.follow
        else if (n === 10) Qt.quit()
    }
    function focusSlab(i) {
        focused = i
        if (slabs[i].item) slabs[i].item.takeFocus()
    }
    function configure(i, w, h) {
        // Maximized stops chromium drawing its own shadow; mpv answers it by asking for the whole output.
        if (tops[i])
            tops[i].sendConfigure(Qt.size(w, h), tops[i].appId === "mpv" ? [XdgToplevel.ActivatedState]
                                  : [XdgToplevel.MaximizedState, XdgToplevel.ActivatedState])
    }

    // F8: resize the focused app every 100 ms, like a drag.
    Timer {
        id: resizer
        interval: 100
        repeat: true
        property int step: 0
        onTriggered: {
            step = (step + 1) % 40
            const d = step < 20 ? step : 40 - step
            const s = slabs[focused]
            configure(focused, s.baseWidth - d * 20, s.baseHeight - d * 12)
        }
        onRunningChanged: if (!running) configure(focused, slabs[focused].baseWidth, slabs[focused].baseHeight)
    }

    XdgShell {
        onToplevelCreated: (toplevel, xdgSurface) => {
            // The big slab is for chromium (or mpv); anything else gets the small one.
            const assign = () => {
                if (compositor.tops.indexOf(toplevel) >= 0) return
                let i = /^(chrom|mpv)/.test(toplevel.appId) ? 0 : 1
                if (compositor.tops[i]) i = 1 - i
                const t = compositor.tops
                t[i] = toplevel
                compositor.tops = t
                const s = compositor.slabs[i]
                s.shellSurface = xdgSurface
                compositor.configure(i, s.baseWidth, s.baseHeight)
                console.log("slab", i, "app", toplevel.appId)
                Qt.callLater(() => compositor.focusSlab(compositor.focused))
            }
            if (toplevel.appId) assign()
            else toplevel.appIdChanged.connect(assign)
        }
    }
    XdgDecorationManagerV1 { preferredMode: XdgToplevel.ServerSideDecoration }

    defaultSeat.keymap.layout: "us"

    WaylandOutput {
        id: output
        sizeFollowsWindow: true
        window: Window {
            id: window
            width: 1920
            height: 1080
            visible: true
            title: "omaplane Qt hosting prototype"
            color: "#1b1f24"

            FlatSlab { id: flat0; x: 50; y: 140; baseWidth: 1100; baseHeight: 800 }
            FlatSlab { id: flat1; x: 1230; y: 290; baseWidth: 640; baseHeight: 480 }

            View3D {
                visible: !hostFlat
                id: view
                anchors.fill: parent
                // Offscreen, the default, showed only every other frame of a hosted app (see NOTES.md).
                renderMode: hostRender === "offscreen" ? View3D.Offscreen
                          : hostRender === "inline" ? View3D.Inline : View3D.Underlay
                property real tilt: 0
                property real yaw: 0
                property real zoom: 1
                property bool follow: false
                // distance at which one scene unit on the z = 0 plane is one pixel
                readonly property real unit: (height / 2) / Math.tan(cam.fieldOfView * Math.PI / 360)
                Behavior on tilt { NumberAnimation { duration: 250 } }
                Behavior on yaw { NumberAnimation { duration: 250 } }
                Behavior on zoom { NumberAnimation { duration: 250 } }

                environment: SceneEnvironment {
                    backgroundMode: SceneEnvironment.Color
                    clearColor: "#1b1f24"
                    antialiasingMode: SceneEnvironment.MSAA // offscreen only; else the window's samples
                    antialiasingQuality: SceneEnvironment.High
                }
                camera: cam

                Node {
                    // half-pixel shift for odd window sizes, so edges stay on pixels
                    position: view.follow ? compositor.slabs[compositor.focused].position
                                          : Qt.vector3d((view.width % 2) / 2, -(view.height % 2) / 2, 0)
                    eulerRotation: Qt.vector3d(-view.tilt, view.yaw, 0)
                    PerspectiveCamera {
                        id: cam
                        fieldOfView: 40
                        z: view.unit * view.zoom
                        clipNear: 10
                        clipFar: 20000
                    }
                }

                DirectionalLight {
                    eulerRotation: Qt.vector3d(-35, -25, 0)
                    castsShadow: true
                    shadowMapQuality: Light.ShadowMapQualityHigh
                    shadowFactor: 60
                    shadowMapFar: 5000
                    ambientColor: Qt.rgba(0.35, 0.35, 0.38, 1)
                }

                Model {
                    source: "#Rectangle"
                    scale: Qt.vector3d(40, 26, 1)
                    z: -40
                    materials: PrincipledMaterial { baseColor: "#7d858f"; roughness: 0.8 }
                }

                Slab { id: slab0; x: -360; baseWidth: 1100; baseHeight: 800 }
                Slab { id: slab1; x: 580; baseWidth: 640; baseHeight: 480 }
            }
        }
    }
}
