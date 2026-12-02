pragma Singleton

import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Services.Mpris as QsMpris

Scope {
    id: service

    property var currentPlayer: null
    property bool isPlaying: false
    readonly property bool canTogglePlaying: !!(currentPlayer && currentPlayer.canControl && currentPlayer.canTogglePlaying)

    function isControllable(player) {
        return !!(player && player.canControl && player.canTogglePlaying);
    }

    function togglePlaying() {
        if (canTogglePlaying)
            currentPlayer.togglePlaying();
    }

    function selectPlayer() {
        const allPlayers = QsMpris.Mpris.players.values || [];
        const players = allPlayers.filter(player => isControllable(player));
        if (players.length === 0) {
            currentPlayer = null;
            isPlaying = false;
            return;
        }

        let playing = null;
        let currentPresent = false;
        for (let i = 0; i < players.length; i++) {
            if (players[i] === currentPlayer)
                currentPresent = true;
            if (players[i].playbackState === QsMpris.MprisPlaybackState.Playing && !playing)
                playing = players[i];
        }

        const currentIsPlaying = currentPresent
            && currentPlayer.playbackState === QsMpris.MprisPlaybackState.Playing;
        const target = currentIsPlaying ? currentPlayer : (playing || (currentPresent ? currentPlayer : players[0]));
        if (target !== currentPlayer)
            currentPlayer = target;
        isPlaying = !!currentPlayer && currentPlayer.playbackState === QsMpris.MprisPlaybackState.Playing;
    }

    Connections {
        target: QsMpris.Mpris.players
        function onValuesChanged() { service.selectPlayer(); }
    }

    Instantiator {
        model: QsMpris.Mpris.players

        delegate: Connections {
            required property var modelData
            target: modelData
            function onPlaybackStateChanged() { service.selectPlayer(); }
            function onCanControlChanged() { service.selectPlayer(); }
            function onCanTogglePlayingChanged() { service.selectPlayer(); }
        }
    }

    Component.onCompleted: selectPlayer()
}
