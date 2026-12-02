pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    // Animation durations and easing curves are in Anims.qml.
    // Layout tokens derive from Theme (config.json) as the single source of truth.

    // Spacing scale derived from Theme.gap (default 8 -> 4 / 6 / 8 / 12)
    readonly property int gapXS: Math.max(2, Math.round(Theme.gap * 0.5))
    readonly property int gapS: Math.max(3, Math.round(Theme.gap * 0.75))
    readonly property int gapM: Theme.gap
    readonly property int gapL: Math.round(Theme.gap * 1.5)

    // Padding scale derived from Theme.padding (default 10 -> 6 / 10 / 14)
    readonly property int paddingS: Math.max(4, Math.round(Theme.padding * 0.6))
    readonly property int paddingM: Theme.padding
    readonly property int paddingL: Math.round(Theme.padding * 1.4)

    // Standard widget dimensions derived from Theme.barHeight (default 34 -> 24)
    readonly property int widgetHeight: Math.max(16, Theme.barHeight - 10)
    readonly property int iconSize: Math.min(16, Math.max(12, widgetHeight - 8))
    readonly property int iconSizeLarge: 28

    // Bar-specific sizing
    readonly property int barItemHeight: widgetHeight
    readonly property int barIconButtonSize: widgetHeight
    readonly property int barIconSize: iconSize
    readonly property int barAudioWidth: 70
    readonly property int barWorkspaceWidth: 26
    readonly property int barClockWidth: 76
    readonly property int barGroupSpacing: gapM
    readonly property int barItemSpacing: gapXS
    readonly property int barTrayInnerPadding: paddingS
    readonly property int trayOverflowWidth: 34
    readonly property int trayOverflowGridColumns: 5
    readonly property int trayOverflowCellSize: 26
    // PopupAnchor.margins insets the anchor item rect (clamped to height >= 1),
    // so margins.top must exceed barItemHeight to place Edges.Bottom below the bar.
    readonly property int popupBarOffset: Math.max(barItemHeight + Math.round((Theme.barHeight - barItemHeight) / 2), barItemHeight + gapS)
    readonly property int statusDotSize: 5

    // Panel dimensions
    readonly property int panelWidthM: 300
    readonly property int panelWidthL: 360

    // Re-export Theme radius with derived sizes
    readonly property int radius: Theme.radius
    readonly property int radiusS: Math.max(4, Math.round(Theme.radius * 0.75))
    readonly property int radiusL: Math.round(Theme.radius * 1.5)
}
