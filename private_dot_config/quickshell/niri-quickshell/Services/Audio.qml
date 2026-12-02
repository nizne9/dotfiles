pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Scope {
    id: service

    property real volume: 0
    property bool isMuted: false
    property int osdSuppressionCount: 0
    readonly property bool osdSuppressed: osdSuppressionCount > 0
    property var sink: null
    property bool _sinkReadySynced: false

    signal userVolumeChanged()

    function iconFor(vol, muted) {
        const value = Number.isFinite(vol) ? vol : 0;
        if (muted || value <= 0)
            return "volume-muted";
        if (value < 0.34)
            return "volume-low";
        if (value < 0.67)
            return "volume-medium";
        return "volume-high";
    }

    readonly property string volumeIcon: iconFor(volume, isMuted)

    PwObjectTracker {
        objects: service.sink ? [service.sink] : []
    }

    function setVolume(val) {
        if (!sink || !sink.ready || !sink.audio)
            return;
        const next = Number(val);
        if (!Number.isFinite(next))
            return;
        sink.audio.volume = Math.max(0, Math.min(1, next));
    }

    function toggleMute() {
        if (!sink || !sink.ready || !sink.audio)
            return;
        sink.audio.muted = !sink.audio.muted;
    }

    function updateSink() {
        const nextSink = Pipewire.ready ? Pipewire.defaultAudioSink : null;
        if (nextSink !== sink) {
            sink = nextSink;
            _sinkReadySynced = false;
        }
        if (sink && sink.ready && sink.audio) {
            volume = Number.isFinite(sink.audio.volume) ? sink.audio.volume : 0;
            isMuted = !!sink.audio.muted;
            _sinkReadySynced = true;
        } else {
            volume = 0;
            isMuted = false;
            _sinkReadySynced = false;
        }
    }

    Connections {
        target: Pipewire
        function onDefaultAudioSinkChanged() { service.updateSink(); }
        function onReadyChanged() { service.updateSink(); }
    }

    Connections {
        target: service.sink
        function onReadyChanged() { service.updateSink(); }
    }

    Connections {
        target: service.sink && service.sink.ready ? service.sink.audio : null
        function onVolumesChanged() {
            if (!service.sink || !service.sink.ready || !service.sink.audio)
                return;
            const nextVol = Number.isFinite(service.sink.audio.volume) ? service.sink.audio.volume : 0;
            const changed = Math.abs(nextVol - service.volume) > 0.0005;
            service.volume = nextVol;
            if (service._sinkReadySynced && changed)
                service.userVolumeChanged();
        }
        function onMutedChanged() {
            if (!service.sink || !service.sink.ready || !service.sink.audio)
                return;
            const nextMuted = !!service.sink.audio.muted;
            const changed = nextMuted !== service.isMuted;
            service.isMuted = nextMuted;
            if (service._sinkReadySynced && changed)
                service.userVolumeChanged();
        }
    }

    Component.onCompleted: updateSink()
}
