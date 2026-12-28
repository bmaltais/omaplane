import QtQuick
import QtQuick3D
import QtWayland.Compositor

// A solid body with the hosted app's picture on its front face (z = 0, where 1 unit = 1 pixel).
Node {
    id: slab
    property int baseWidth
    property int baseHeight
    property var shellSurface: null
    readonly property Item item: loader.item
    readonly property real w: loader.item && loader.item.width > 0 ? loader.item.width : baseWidth
    readonly property real h: loader.item && loader.item.height > 0 ? loader.item.height : baseHeight

    Model {
        source: "#Cube"
        z: -13
        scale: Qt.vector3d((slab.w + 16) / 100, (slab.h + 16) / 100, 0.24)
        materials: PrincipledMaterial { baseColor: "#3a404a"; roughness: 0.6 }
    }

    // A 2D item in the 3D scene: drawn in the scene's own pass, popups are its children.
    Node {
        x: -Math.floor(slab.w / 2)
        y: Math.floor(slab.h / 2)
        Item {
            width: slab.w
            height: slab.h
            Loader {
                id: loader
                active: slab.shellSurface !== null
                sourceComponent: ShellSurfaceItem {
                    shellSurface: slab.shellSurface
                    autoCreatePopupItems: true
                    onSurfaceDestroyed: slab.shellSurface = null
                    onActiveFocusChanged: console.log("focus", activeFocus, width, height)
                }
            }
        }
    }
}
