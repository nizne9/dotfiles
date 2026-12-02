import QtQuick
import Quickshell
import Quickshell.Io
import "Services"
import "Modules"
import "Common"

ShellRoot {
    id: root

    property bool uiReady: Config.loaded
    property bool launcherVisible: false
    property bool notificationsVisible: false
    property var notificationScreen: null
    property bool clipboardVisible: false
    property bool audioVisible: false
    property var audioScreen: null
    property bool trayOverflowVisible: false
    property var trayOverflowScreen: null

    function isValidScreen(screen) {
        if (!screen)
            return false;
        const screens = Quickshell.screens;
        for (let i = 0; i < screens.length; i++) {
            if (screens[i] === screen)
                return true;
        }
        return false;
    }

    function resolveTargetScreen(screen) {
        if (isValidScreen(screen))
            return screen;
        return Niri.focusedScreen;
    }

    function closeAllPopups() {
        launcherVisible = false;
        notificationsVisible = false;
        clipboardVisible = false;
        audioVisible = false;
        trayOverflowVisible = false;
    }

    function toggleLauncher() {
        if (launcherVisible) {
            closeLauncher();
        } else {
            closeAllPopups();
            launcherVisible = true;
        }
    }

    function closeLauncher() {
        launcherVisible = false;
    }

    function toggleNotifications(screen) {
        const target = resolveTargetScreen(screen);
        if (!target) {
            closeNotifications();
            return;
        }
        if (notificationsVisible && notificationScreen === target) {
            closeNotifications();
        } else {
            closeAllPopups();
            notificationScreen = target;
            notificationsVisible = true;
        }
    }

    function closeNotifications() {
        notificationsVisible = false;
    }

    function toggleClipboard() {
        if (clipboardVisible) {
            closeClipboard();
        } else {
            closeAllPopups();
            clipboardVisible = true;
        }
    }

    function closeClipboard() {
        clipboardVisible = false;
    }

    function toggleAudio(screen) {
        const target = resolveTargetScreen(screen);
        if (!target) {
            closeAudio();
            return;
        }
        if (audioVisible && audioScreen === target) {
            closeAudio();
        } else {
            closeAllPopups();
            audioScreen = target;
            audioVisible = true;
        }
    }

    function closeAudio() {
        audioVisible = false;
    }

    function toggleTrayOverflow(screen) {
        const target = resolveTargetScreen(screen);
        if (!target) {
            closeTrayOverflow();
            return;
        }
        if (trayOverflowVisible && trayOverflowScreen === target) {
            closeTrayOverflow();
        } else {
            closeAllPopups();
            trayOverflowScreen = target;
            trayOverflowVisible = true;
        }
    }

    function closeTrayOverflow() {
        trayOverflowVisible = false;
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.notificationScreen && !root.isValidScreen(root.notificationScreen)) {
                root.notificationsVisible = false;
                root.notificationScreen = null;
            }
            if (root.audioScreen && !root.isValidScreen(root.audioScreen)) {
                root.audioVisible = false;
                root.audioScreen = null;
            }
            if (root.trayOverflowScreen && !root.isValidScreen(root.trayOverflowScreen)) {
                root.trayOverflowVisible = false;
                root.trayOverflowScreen = null;
            }
        }
    }

    IpcHandler {
        target: "shell"

        function toggleLauncher() {
            root.toggleLauncher();
        }

        function closeLauncher() {
            root.closeLauncher();
        }

        function toggleNotifications() {
            root.toggleNotifications();
        }

        function closeNotifications() {
            root.closeNotifications();
        }

        function toggleClipboard() {
            root.toggleClipboard();
        }

        function closeClipboard() {
            root.closeClipboard();
        }

        function volumeUp() {
            Audio.setVolume(Audio.volume + 0.05);
        }

        function volumeDown() {
            Audio.setVolume(Audio.volume - 0.05);
        }

        function toggleMute() {
            Audio.toggleMute();
        }
    }

    Variants {
        model: root.uiReady ? Quickshell.screens : []

        Scope {
            id: screenDelegate

            required property var modelData

            Bar {
                screen: screenDelegate.modelData
                shell: root
            }
        }
    }

    Loader {
        active: root.uiReady

        sourceComponent: Launcher {
            shell: root
        }
    }

    Loader {
        active: root.uiReady

        sourceComponent: ClipboardPanel {
            shell: root
        }
    }

    Loader {
        active: root.uiReady
        sourceComponent: NotificationLayer {
        }
    }

    Loader {
        id: osdLoader
        active: root.uiReady

        sourceComponent: OSD {
            id: osdPanel
        }
    }

    Connections {
        target: Audio
        function onUserVolumeChanged() {
            if (!Audio.osdSuppressed && osdLoader.active && osdLoader.item)
                osdLoader.item.showVolume();
        }
        function onOsdSuppressedChanged() {
            if (Audio.osdSuppressed && osdLoader.active && osdLoader.item)
                osdLoader.item.hide();
        }
    }
}
