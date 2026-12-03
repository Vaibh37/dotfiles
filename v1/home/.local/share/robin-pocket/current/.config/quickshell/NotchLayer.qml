// NotchLayer.qml — one "face" of the notch (rest, hover, OSD, panel...).
//
// This is where it is decided how EVERYTHING that lives inside the notch comes
// in and goes out: there are eleven faces and all of them pass through this
// file. Changing this changes the whole shell.
//
// Two ideas, and neither of them is "a prettier curve":
//
// 1. THE FACE COMES IN FROM THE SIDE OF THE BUTTON THAT SUMMONS IT. The
//    launcher is born on the left because its button is on the left; the
//    control panel and the network, bluetooth and power panels are born on the
//    right, which is where their icons are. The ambient stuff (clock, music,
//    notifications) does not travel: it grows in the centre, because you did
//    not ask for it from anywhere.
//    Since the notch CLIPS (clip in TopShell), the content travels inside the
//    slot: you do not see it appear, you see it arrive.
//
// 2. SCALE AND TRAVEL RUN ON A SPRING, not on a fixed duration. A spring keeps
//    its velocity, so if you open a panel while another one is still leaving,
//    the second one CONTINUES the movement of the first instead of cutting it
//    off and starting from zero. That is exactly the moment a shell gives
//    itself away, and it is where it used to feel rubbery.
//
// Opacity stays on a bézier on purpose: a spring on opacity would overshoot 1
// and cause a flicker. And it keeps the offset (mStagger) that avoids the smear
// of two faces visible at once — the new one starts coming in when the old one
// has already gone.
import QtQuick

Item {
    id: layer
    property bool active: false

    // -1 born on the left · 0 grows in the centre · +1 born on the right
    property int origin: 0

    visible: opacity > 0.01
    enabled: active
    transformOrigin: Item.Center

    // ROBIN_INTERNAL_MOTION_V2
    // The optional page-only route has its own travel; the default has the
    // original opacity, delay, offset and duration, including non-panel faces.
    property bool robinInternal: false
    property real robinOffset: 0
    NumberAnimation {
        id: robinTravel
        target: layer
        property: "robinOffset"
        easing.type: Easing.OutQuad
    }

    function robinPrepare(entering, direction) {
        robinTravel.stop();
        // Preserve the actual position if a page is interrupted mid-flight.
        if (!robinInternal)
            robinOffset = slide;
        if (entering && pocketProgress <= 0.01)
            robinOffset = direction * Math.min(132, Math.max(96, layer.width * 0.22));
        robinInternal = true;
        robinTravel.from = robinOffset;
        robinTravel.to = entering ? 0 : -direction * Math.min(96, Math.max(64, layer.width * 0.14));
        robinTravel.duration = entering ? 420 : 240;
        robinTravel.start();
    }

    function robinReset() {
        robinTravel.stop();
        robinInternal = false;
        robinOffset = 0;
    }

    property real pocketProgress: active ? 1 : 0
    Behavior on pocketProgress {
        SequentialAnimation {
            PauseAnimation { duration: layer.active && !layer.robinInternal ? 75 : 0 }
            NumberAnimation {
                duration: layer.robinInternal ? (layer.active ? 360 : 240)
                                               : (layer.active ? 220 : 120)
                easing.type: Easing.OutCubic
            }
        }
    }
    opacity: pocketProgress
    scale: 1
    readonly property real slide: (1-pocketProgress)*origin*10
    transform: Translate {
        x: layer.robinInternal ? layer.robinOffset : layer.slide
        y: layer.robinInternal ? 0 : (1-layer.pocketProgress)*8
    }
    // END_ROBIN_INTERNAL_MOTION_V2
}
