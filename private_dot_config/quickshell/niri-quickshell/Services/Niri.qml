pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: service

    readonly property string socketPath: Quickshell.env("NIRI_SOCKET") || ""

    property var workspaces: []
    property var windows: []
    property int focusedWindowId: -1
    property string focusedWindowTitle: "niri"
    property string focusedOutput: ""
    property int reconnectDelay: 500

    readonly property var focusedScreen: {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0)
            return null;
        if (focusedOutput.length > 0) {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i] && screens[i].name === focusedOutput)
                    return screens[i];
            }
        }
        return screens[0];
    }

    function workspacesForOutput(outputName) {
        if (!outputName || outputName.length === 0)
            return workspaces;
        return workspaces.filter(ws => !ws.output || ws.output === outputName);
    }

    function handleEvent(line) {
        const text = String(line).trim();
        if (text.length === 0)
            return;

        let event = {};
        try {
            event = JSON.parse(text);
        } catch (error) {
            console.warn("niri event parse failed:", error, text);
            return;
        }

        if (event.WorkspacesChanged && event.WorkspacesChanged.workspaces)
            setWorkspaces(event.WorkspacesChanged.workspaces);
        if (event.WorkspaceActivated)
            activateWorkspace(event.WorkspaceActivated.id, event.WorkspaceActivated.focused);
        if (event.WorkspaceActiveWindowChanged)
            setWorkspaceActiveWindow(event.WorkspaceActiveWindowChanged.workspace_id,
                event.WorkspaceActiveWindowChanged.active_window_id);
        if (event.WindowsChanged && event.WindowsChanged.windows)
            setWindows(event.WindowsChanged.windows);
        if (event.WindowOpenedOrChanged)
            upsertWindow(event.WindowOpenedOrChanged.window);
        if (event.WindowClosed)
            removeWindow(event.WindowClosed.id);
        if (event.WindowFocusChanged)
            setFocusedWindow(event.WindowFocusChanged.id);
    }

    function setWorkspaces(next) {
        const sorted = next.slice().sort((a, b) => {
            const outputCmp = String(a.output || "").localeCompare(String(b.output || ""));
            if (outputCmp !== 0)
                return outputCmp;
            const idxCmp = (a.idx || 0) - (b.idx || 0);
            if (idxCmp !== 0)
                return idxCmp;
            return (a.id || 0) - (b.id || 0);
        });
        workspaces = sorted;
        focusedOutput = "";
        for (let i = 0; i < sorted.length; i++) {
            if (sorted[i].is_focused) {
                focusedOutput = sorted[i].output || "";
                break;
            }
        }
    }

    function activateWorkspace(id, focused) {
        const target = workspaces.find(workspace => workspace.id === id);
        if (!target)
            return;

        workspaces = workspaces.map(workspace => {
            const copy = Object.assign({}, workspace);
            if (workspace.output === target.output)
                copy.is_active = workspace.id === id;
            if (focused)
                copy.is_focused = workspace.id === id;
            return copy;
        });
        if (focused)
            focusedOutput = target.output || "";
    }

    function setWorkspaceActiveWindow(workspaceId, windowId) {
        workspaces = workspaces.map(workspace => {
            if (workspace.id !== workspaceId)
                return workspace;
            const copy = Object.assign({}, workspace);
            copy.active_window_id = windowId;
            return copy;
        });
    }

    function setWindows(next) {
        windows = next.slice();
        const focused = windows.find(window => window.is_focused);
        focusedWindowId = focused ? focused.id : -1;
        updateFocusedWindowTitle();
    }

    function upsertWindow(window) {
        if (!window)
            return;

        const next = windows.filter(item => item.id !== window.id);
        next.push(window);
        windows = window.is_focused
            ? next.map(item => Object.assign({}, item, { is_focused: item.id === window.id }))
            : next;
        if (window.is_focused)
            focusedWindowId = window.id;
        else if (focusedWindowId === window.id)
            focusedWindowId = -1;
        updateFocusedWindowTitle();
    }

    function removeWindow(id) {
        windows = windows.filter(window => window.id !== id);
        if (focusedWindowId === id)
            focusedWindowId = -1;
        updateFocusedWindowTitle();
    }

    function setFocusedWindow(id) {
        focusedWindowId = id === null || id === undefined ? -1 : id;
        windows = windows.map(window => Object.assign({}, window, {
            is_focused: window.id === focusedWindowId
        }));
        updateFocusedWindowTitle();
    }

    function updateFocusedWindowTitle() {
        for (let i = 0; i < windows.length; i++) {
            const window = windows[i];
            if (window.id === focusedWindowId || window.is_focused || window.focused) {
                focusedWindowTitle = window.title || window.app_id || "niri";
                return;
            }
        }

        focusedWindowTitle = "niri";
    }

    function sendRequest(requestObj) {
        if (socketPath.length === 0)
            return;
        ipcRequestComponent.createObject(service, {
            payload: JSON.stringify(requestObj) + "\n"
        });
    }

    function focusWorkspace(workspace) {
        if (!workspace)
            return;

        let reference = null;
        if (workspace.id !== undefined && workspace.id !== null)
            reference = { Id: Number(workspace.id) };
        else if (workspace.name)
            reference = { Name: String(workspace.name) };
        else if (workspace.idx !== undefined && workspace.idx !== null)
            reference = { Index: Number(workspace.idx) };

        if (!reference)
            return;

        sendRequest({
            Action: {
                FocusWorkspace: {
                    reference: reference
                }
            }
        });
    }

    function startEventStream() {
        niriEventStream.write('"EventStream"\n');
        niriEventStream.flush();
    }

    function connectEventStream() {
        if (socketPath.length === 0)
            return;
        if (niriEventStream.connected) {
            startEventStream();
            return;
        }
        niriEventStream.connected = true;
    }

    function scheduleReconnect() {
        if (socketPath.length === 0 || reconnectTimer.running)
            return;
        reconnectTimer.interval = reconnectDelay;
        reconnectTimer.start();
    }

    Component.onCompleted: connectEventStream()

    Socket {
        id: niriEventStream
        path: service.socketPath
        connected: false

        parser: SplitParser {
            onRead: line => service.handleEvent(line)
        }

        onConnectedChanged: {
            if (connected) {
                service.reconnectDelay = 500;
                reconnectTimer.stop();
                service.startEventStream();
            } else {
                service.scheduleReconnect();
            }
        }

        onError: error => {
            console.warn("niri event stream socket error:", error);
            connected = false;
            service.scheduleReconnect();
        }
    }

    Timer {
        id: reconnectTimer
        repeat: false
        onTriggered: {
            service.reconnectDelay = Math.min(5000, service.reconnectDelay * 2);
            niriEventStream.connected = false;
            service.connectEventStream();
        }
    }

    // Separate short-lived socket per IPC request; EventStream sockets are read-only once subscribed.
    Component {
        id: ipcRequestComponent

        Scope {
            id: reqScope
            property string payload: ""
            property bool sent: false
            property bool cleanedUp: false

            function send() {
                if (sent || !reqSocket.connected || payload.length === 0)
                    return;
                sent = true;
                reqSocket.write(payload);
                reqSocket.flush();
            }

            function cleanup() {
                if (cleanedUp)
                    return;
                cleanedUp = true;
                timeoutTimer.stop();
                reqSocket.connected = false;
                destroy();
            }

            Socket {
                id: reqSocket
                path: service.socketPath
                connected: false

                parser: SplitParser {
                    onRead: line => {
                        if (String(line).indexOf('"Err"') >= 0)
                            console.warn("niri ipc request failed:", line);
                        reqScope.cleanup();
                    }
                }

                onConnectedChanged: {
                    if (connected)
                        reqScope.send();
                    else if (reqScope.sent)
                        reqScope.cleanup();
                }

                onError: error => {
                    console.warn("niri ipc request error:", error);
                    reqScope.cleanup();
                }
            }

            Timer {
                id: timeoutTimer
                interval: 3000
                running: true
                repeat: false
                onTriggered: reqScope.cleanup()
            }

            Component.onCompleted: {
                reqSocket.connected = true;
                if (reqSocket.connected)
                    send();
            }
        }
    }
}
