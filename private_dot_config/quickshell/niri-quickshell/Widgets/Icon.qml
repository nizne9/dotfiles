import QtQuick
import "../Common"

Text {
    id: root

    property string name: ""
    property int size: Style.iconSize

    text: glyphFor(name)
    color: Theme.text
    font.family: "Symbols Nerd Font"
    font.pixelSize: size
    font.weight: Font.Normal
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
    antialiasing: true

    function glyphFor(iconName) {
        switch (iconName) {
        case "bell":
        case "notifications":
            return "\uf0f3";
        case "bell-off":
        case "notifications-off":
            return "\uf1f6";
        case "play":
            return "\uf04b";
        case "pause":
            return "\uf04c";
        case "audio":
        case "speaker":
            return "\uf025";
        case "volume-high":
            return "\uf028";
        case "volume-medium":
            return "\uf027";
        case "volume-low":
            return "\uf026";
        case "volume-muted":
        case "volume-off":
            return "\uf6a9";
        case "copy":
            return "\uf0c5";
        case "trash":
            return "\uf1f8";
        case "close":
            return "\uf00d";
        case "warning":
            return "\uf071";
        case "search":
            return "\uf002";
        case "image":
            return "\uf03e";
        case "image-broken":
            return "\uf1c5";
        default:
            return iconName;
        }
    }
}
