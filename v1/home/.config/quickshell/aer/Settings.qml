import QtQuick

QtObject {
    // Change these values, save, and run aer again. No system theme changes.
    property color accent: "#1F61CA"
    property color accentDeep: "#205BC5"
    property color panel: "transparent"
    property color text: "#142B48"
    property color muted: "#3C597A"
    property color border: "#D9F0FF"
    property string fontFamily: "Noto Sans"

    // "aurora" = bundled artwork, "desktop" = dim real desktop,
    // "image" = your wallpaper, "video" = muted looping local video.
    property string backgroundMode: "aurora"
    property url backgroundImage: Qt.resolvedUrl("assets/aurora.png")
    property url backgroundVideo: "" // Example: "file:///home/devvaibhav37/Videos/loop.mp4"
    property real backgroundDim: 0.32
    property real desktopDim: 0.57
    property bool ambientMotion: true
    property bool reducedMotion: false
    property int openMs: 430
    property int closeMs: 240
    property int tileStaggerMs: 24
    property int panelWidth: 850
    property int panelHeight: 550
    property int maxColumns: 6
    property var favorites: ["firefox", "chromium", "google-chrome", "code", "kitty", "org.kde.dolphin", "org.gnome.Nautilus", "thunar"]
    // A terminal launcher followed by the application's actual desktop-entry argument list.
    // Change to ["foot"] or ["alacritty", "-e"] if kitty is not installed.
    property var terminalCommand: ["kitty"]
}
