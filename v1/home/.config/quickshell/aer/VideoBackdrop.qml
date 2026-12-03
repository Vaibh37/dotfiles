import QtQuick
import QtMultimedia

Item {
    id: root
    property url source
    property bool playing: false
    MediaPlayer {
        id: player
        source: root.source
        loops: MediaPlayer.Infinite
        audioOutput: AudioOutput { muted: true; volume: 0 }
        videoOutput: output
        onErrorOccurred: function(error, errorString) { console.warn("AER video:", errorString) }
    }
    VideoOutput { id: output; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectCrop }
    onPlayingChanged: { if (playing) player.play(); else player.stop() }
    Component.onCompleted: if (playing) player.play()
}
