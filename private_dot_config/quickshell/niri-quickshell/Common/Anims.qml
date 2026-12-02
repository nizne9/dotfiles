pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    // Animation duration in ms
    readonly property int durShort: 200

    // Material 3 easing curves (cubic bezier control points)
    readonly property var emphasizedDecel: [0.05, 0.70, 0.10, 1.00, 1.00, 1.00]
    readonly property var standard: [0.20, 0.00, 0.00, 1.00, 1.00, 1.00]
}
