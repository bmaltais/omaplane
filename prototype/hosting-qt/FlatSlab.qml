import QtQuick
import QtWayland.Compositor

// HOST_FLAT=1 only: the same hosted surface as a plain Qt Quick item, with no 3D scene (a control).
Item {
    id: slab
    property int baseWidth
    property int baseHeight
    property var shellSurface: null
    readonly property Item item: loader.item
    Loader {
        id: loader
        active: slab.shellSurface !== null
        sourceComponent: ShellSurfaceItem {
            shellSurface: slab.shellSurface
            onSurfaceDestroyed: slab.shellSurface = null
        }
    }
}
