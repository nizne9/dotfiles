import QtQuick
import Quickshell.Io
import "../Common"
import "../Services"
import "../Widgets"

Rectangle {
    id: root

    required property var entry

    readonly property string cacheDirectory: ClipboardHistory.imageCacheDir
    readonly property string entryId: entry ? String(entry.id || "") : ""
    readonly property string cachePath: cacheDirectory + "/" + entryId
    property string imageSource: ""
    property bool failed: false
    property string _loadedEntryId: ""
    property bool _pendingReload: false

    width: 76
    height: 54
    radius: Style.radiusS
    color: Theme.surface
    clip: true

    function loadPreview() {
        if (!entry || !entry.isImage || !/^\d+$/.test(entryId) || cacheDirectory.length === 0) {
            _pendingReload = false;
            imageSource = "";
            failed = true;
            return;
        }
        if (_loadedEntryId === entryId && (imageSource.length > 0 || decodeProc.running))
            return;

        if (decodeProc.running) {
            _loadedEntryId = "";
            _pendingReload = true;
            decodeProc.running = false;
            return;
        }

        _pendingReload = false;
        _loadedEntryId = entryId;
        imageSource = "";
        failed = false;
        decodeProc.targetId = entryId;
        decodeProc.targetPath = cachePath;
        decodeProc.command = [
            "/usr/bin/bash", "-euo", "pipefail", "-c",
            "umask 077; mkdir -p \"$1\"; if [[ ! -s \"$3\" ]]; then tmp=\"$(mktemp \"$1/.tmp-$2-XXXXXX\")\"; trap 'rm -f -- \"$tmp\"' EXIT; cliphist decode \"$2\" > \"$tmp\"; test -s \"$tmp\"; mv -f -- \"$tmp\" \"$3\"; fi",
            "clipboard-image", cacheDirectory, entryId, cachePath
        ];
        decodeProc.running = true;
    }

    Component.onCompleted: loadPreview()
    onEntryChanged: loadPreview()

    Process {
        id: decodeProc
        property string targetId: ""
        property string targetPath: ""

        onExited: exitCode => {
            if (root._pendingReload) {
                root._pendingReload = false;
                Qt.callLater(root.loadPreview);
                return;
            }
            if (targetId !== root.entryId)
                return;
            if (exitCode === 0)
                root.imageSource = "file://" + targetPath;
            else
                root.failed = true;
        }
    }

    Image {
        id: previewImage
        anchors.fill: parent
        source: root.imageSource
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize.width: root.width * 2
        sourceSize.height: root.height * 2
        visible: status === Image.Ready
        onStatusChanged: {
            if (status === Image.Error)
                root.failed = true;
        }
    }

    Icon {
        anchors.centerIn: parent
        name: root.failed ? "image-broken" : "image"
        size: 18
        color: root.failed ? Theme.urgent : Theme.muted
        visible: previewImage.status !== Image.Ready
    }
}
