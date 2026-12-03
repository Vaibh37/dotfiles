import QtQuick
import Quickshell as QS
import Quickshell.Io as Io
import "Actions.js" as Actions
import QtCore as Core
import "Search.js" as Search

FocusScope {
    id: root
    required property var config
    property var apps: []
    property var iconResolver: function(app) { return app.icon || "" }
    property bool presented: false
    property bool opening: false
    property var pendingApp: null

    // AER_LAUNCH_PULSE_V1
    property string pulseKey: ""
    property string pulseSource: ""
    property string pulseLetter: ""
    property point pulseOrigin: Qt.point(0, 0)
    property real pulseSize: 0
    property real pulseStart: 1

    readonly property bool pulseVisible:
        presented && !opening && pendingApp !== null && pulseSize > 0

    readonly property real pulseT:
        clamp(1 - progress / Math.max(0.001, pulseStart))

    function capturePulse(app) {
        pulseSize = 0
        pulseKey = ""

        if (!app || config.reducedMotion || progress < 0.90)
            return

        var item = grid.currentItem
        if (!item || item.entryKey !== appKey(app) || !item.pulseIcon)
            return

        var icon = item.pulseIcon
        var a = icon.mapToItem(root, 0, 0)
        var b = icon.mapToItem(root, icon.width, icon.height)

        pulseOrigin = icon.mapToItem(root, icon.width / 2, icon.height / 2)
        pulseSize = Math.abs(b.x - a.x)
        pulseSource = icon.status === Image.Ready ? String(icon.source) : ""
        pulseLetter = String(app.name || "?").slice(0, 1).toUpperCase()
        pulseKey = item.entryKey
        pulseStart = progress
    }
    property real progress: 0
    property int selected: 0
    property alias query: search.text
    property real drift: 0
    property bool modelReady: false
    property bool reflowing: false
    property string previousQuery: ""
    property string inkPrefix: ""
    property string inkSuffix: ""
    property real inkProgress: 1
    property real typingPulse: 0
    readonly property bool effects: !config.reducedMotion && (config.searchEffects === undefined || config.searchEffects)
    readonly property int typingMs: effects ? (config.typingMs === undefined ? 220 : Math.max(1, config.typingMs)) : 0
    readonly property int resultMs: effects ? (config.resultMs === undefined ? 330 : Math.max(1, config.resultMs)) : 0
    readonly property int caretMs: effects ? (config.caretMs === undefined ? 110 : Math.max(1, config.caretMs)) : 0
    readonly property bool animateInk: effects && inkProgress < 1 && inkSuffix.length > 0
        && query === inkPrefix + inkSuffix && search.cursorPosition === query.length
        && search.selectionStart === search.selectionEnd && !search.inputMethodComposing
        && search.contentWidth < search.width - 10 && search.positionToRectangle(0).x >= -1
    readonly property int visibleResultCount: resultModel.count
    readonly property int highlightedIndex: grid.currentIndex

    function appKey(app) { return String(app.id || app.name); }

    // AER_SMART_RANK_V1
    Core.Settings {
        id: usageStore
        location: "file:///home/devvaibhav37/.local/state/aer/ranking/usage.ini"
        category: "Ranking"
    }

    property var usageHistory: ({})

    function readUsage() {
        usageStore.sync();
        try {
            var data = JSON.parse(
                String(usageStore.value("history", "{}"))
            );
            return data && typeof data === "object"
                && !Array.isArray(data) ? data : {};
        } catch (e) {
            return {};
        }
    }

    function usageScore(entry, now) {
        if (!entry || !isFinite(entry.score)
            || !isFinite(entry.time))
            return 0;

        var age = Math.max(0, now - entry.time);
        return Math.max(0, Number(entry.score))
            * Math.pow(0.5, age / 1209600000);
    }

    function rememberLaunch(app) {
        rememberContext(app);
        var data = readUsage();
        var now = Date.now();
        var key = "app:" + appKey(app);

        data[key] = {
            score: usageScore(data[key], now) + 1,
            time: now
        };

        usageStore.setValue("history", JSON.stringify(data));
        usageStore.sync();
    }


    // AER_QUICK_ACTIONS_V1

    readonly property string actionMode:
        /^[=@>\/!;]/.test(query.trim()) ? query.trim().charAt(0) : ""

    readonly property var calcAnswer: actionMode === "="
        ? Actions.calculate(query.trim().slice(1))
        : ({ok: false, text: ""})


    // AER_FILE_SEARCH_V1

    readonly property string fileQuery: actionMode === "/"
        ? query.trim().slice(1).trim() : ""

    property var fileRows: []
    property int fileToken: 0
    property bool fileSearching: false
    property bool fileLimited: false
    property bool fileFailed: false

    function stopFileSearch() {
        fileDebounce.stop();
        ++fileToken;

        if (fileWorker.running)
            fileWorker.running = false;

        fileSearching = false;
    }

    function queueFileSearch() {
        stopFileSearch();
        fileRows = [];
        fileLimited = false;
        fileFailed = false;

        if (opening && fileQuery.length >= 2) {
            fileSearching = true;
            fileDebounce.restart();
        }
    }

    onFileQueryChanged: if (modelReady) queueFileSearch()

    onOpeningChanged: if (modelReady) {
        if (opening && actionMode === "/")
            queueFileSearch();
        else if (!opening)
            stopFileSearch();
    }

    Timer {
        id: fileDebounce
        interval: 220

        onTriggered: {
            if (!root.opening || root.fileQuery.length < 2)
                return;

            if (fileWorker.running) {
                restart();
                return;
            }

            fileWorker.request = root.fileToken;

            fileWorker.command = [
                "python3", "/home/devvaibhav37/.config/quickshell/aer/aer-file-search.py",
                String(root.fileToken), root.fileQuery
            ];

            fileWorker.running = true;
        }
    }

    Io.Process {
        id: fileWorker
        property int request: -1

        stdout: Io.StdioCollector {
            onStreamFinished: {
                if (!root.opening || root.actionMode !== "/" ||
                    fileWorker.request !== root.fileToken)
                    return;

                try {
                    var reply = JSON.parse(text);

                    if (String(reply.token) !== String(root.fileToken))
                        return;

                    root.fileLimited = !!reply.limited;
                    root.fileFailed = !!reply.error;

                    root.fileRows = reply.items.map(function(f) {
                        return {
                            id: "aer-file:" + f.path,
                            name: f.name,
                            icon: f.icon,
                            quickAction: "file",
                            command: ["xdg-open", f.path],
                            filePath: f.detail
                        };
                    });

                } catch (e) {
                    root.fileFailed = true;
                }

                root.fileSearching = false;
            }
        }

        onExited: function(exitCode, exitStatus) {
            if (exitCode !== 0 &&
                request === root.fileToken && root.opening) {
                root.fileSearching = false;
                root.fileFailed = true;
            }
        }
    }


    // AER_WORKFLOWS_V1
    property var workflowRows: []
    property bool workflowLoading: false
    property string workflowError: ""

    onActionModeChanged: if (modelReady && actionMode === "!") {
        workflowRows = [];
        workflowError = "";
        workflowLoading = true;
        if (!workflowWorker.running)
            workflowWorker.running = true;
    }

    Io.Process {
        id: workflowWorker
        command: ["python3", "/home/devvaibhav37/.config/quickshell/aer/aer-workflows.py", "list"]

        stdout: Io.StdioCollector {
            onStreamFinished: {
                try {
                    var data = JSON.parse(text);
                    root.workflowError = data.error || "";
                    root.workflowRows = data.items.map(function(w) {
                        return {
                            id: "aer-workflow:" + w.id,
                            name: w.name,
                            icon: w.icon,
                            keywords: w.keywords,
                            quickAction: "workflow",
                            command: ["python3", "/home/devvaibhav37/.config/quickshell/aer/aer-workflows.py", "run", w.id]
                        };
                    });
                } catch(e) {
                    root.workflowError = "Invalid workflow configuration";
                }
                root.workflowLoading = false;
            }
        }

        onExited: function(exitCode, exitStatus) {
            if (exitCode !== 0) {
                root.workflowLoading = false;
                root.workflowError = "Could not load workflows";
            }
        }
    }

    function workflowMatches() {
        var terms = query.trim().slice(1).trim().toLowerCase().split(/\s+/);
        return workflowRows.filter(function(w) {
            var hay = (w.name + " " + w.keywords + " " + w.id).toLowerCase();
            return terms.every(function(t) {
                return hay.indexOf(t) >= 0;
            });
        });
    }


    // AER_CONTEXT_NOTES_V1
    property var contextHistory: ({})
    property var sessionContext: ({})
    property var rankContext: ({})
    property bool contextTouched: false
    property int contextEpoch: 0

    readonly property string noteText: actionMode === ";" ? query.trim().slice(1).trim() : ""
    readonly property bool noteValid: noteText.length <= 4000

    function localContext() {
        var d = new Date();
        return {
            slot: Math.floor(d.getHours()/3),
            weekend: d.getDay() === 0 || d.getDay() === 6,
            workspace: "",
            app: ""
        };
    }

    function contextKeys(c) {
        if (c.slot === undefined) return [];
        var keys = [
            {key: "time:" + c.slot, weight: 0.75},
            {key: "day:" + (c.weekend ? "weekend" : "weekday") + ":" + c.slot, weight: 0.55}
        ];
        if (c.workspace)
            keys.push({key: "workspace:" + c.workspace, weight: 1.2});
        if (c.app)
            keys.push({key: "from:" + c.app, weight: 1.4});
        if (c.workspace && c.app)
            keys.push({key: "pair:" + c.workspace + ":" + c.app, weight: 1.0});
        return keys;
    }

    function readContextHistory() {
        usageStore.sync();
        try {
            var data = JSON.parse(String(usageStore.value("context-v1", "{}")));
            return data && typeof data === "object" && !Array.isArray(data) ? data : {};
        } catch(e) {
            return {};
        }
    }

    function contextRank(key, globalScore, now) {
        var result = Math.log(1 + globalScore);
        var row = contextHistory[key];
        if (!row || !row.buckets) return result;

        var keys = contextKeys(rankContext);
        for (var i = 0; i < keys.length; ++i)
            result += keys[i].weight * Math.log(1 + Math.min(30,
                usageScore(row.buckets[keys[i].key], now)));
        return result;
    }

    function rememberContext(app) {
        var data = readContextHistory();
        var now = Date.now();
        var key = "app:" + appKey(app);
        var row = data[key] || {buckets: {}};

        if (!row.buckets) row.buckets = {};

        var keys = contextKeys(sessionContext);
        for (var i = 0; i < keys.length; ++i) {
            var k = keys[i].key;
            row.buckets[k] = {
                score: Math.min(30, usageScore(row.buckets[k], now) + 1),
                time: now
            };
        }

        row.last = now;

        var names = Object.keys(row.buckets).sort(function(a,b) {
            return row.buckets[b].time - row.buckets[a].time;
        });

        for (var j = 48; j < names.length; ++j)
            delete row.buckets[names[j]];

        data[key] = row;

        var appsUsed = Object.keys(data).sort(function(a,b) {
            return data[b].last - data[a].last;
        });

        for (var n = 256; n < appsUsed.length; ++n)
            delete data[appsUsed[n]];

        usageStore.setValue("context-v1", JSON.stringify(data));
        usageStore.sync();
    }

    function beginContext() {
        contextTouched = false;
        ++contextEpoch;
        sessionContext = localContext();
        rankContext = sessionContext;
        contextHistory = readContextHistory();

        if (!contextWorker.running) {
            contextWorker.request = contextEpoch;
            contextWorker.running = true;
        }
    }

    Io.Process {
        id: contextWorker
        property int request: -1
        command: ["python3", "/home/devvaibhav37/.config/quickshell/aer/aer-context-notes.py", "context"]

        stdout: Io.StdioCollector {
            onStreamFinished: {
                if (!root.opening || contextWorker.request !== root.contextEpoch)
                    return;
                try {
                    var data = JSON.parse(text);
                    var c = root.sessionContext;
                    var next = {
                        slot: c.slot,
                        weekend: c.weekend,
                        workspace: String(data.workspace || "").slice(0,20),
                        app: String(data.app || "").slice(0,100)
                    };

                    root.sessionContext = next;

                    if (!root.contextTouched && root.query === "" &&
                        root.selected === 0 && root.progress < 0.85)
                        root.rankContext = next;
                } catch(e) {}
            }
        }
    }

    function quickNotes() {
        if (!noteValid) return [];

        return [{
            id: "aer-note",
            name: noteText ? "Save note" : "Open notes",
            icon: "document-edit",
            quickAction: "note",
            command: noteText
                ? ["python3", "/home/devvaibhav37/.config/quickshell/aer/aer-context-notes.py", "note", noteText]
                : ["python3", "/home/devvaibhav37/.config/quickshell/aer/aer-context-notes.py", "open-notes"]
        }];
    }

    function rankedApps() {
        if (actionMode === ";") return quickNotes();

        if (actionMode === "!") return workflowMatches();

        if (actionMode === "/") return fileRows;

        if (actionMode)
            return Actions.rows(query, calcAnswer, "/home/devvaibhav37/Downloads");

        var base = Search.rank(apps, query, config.favorites);

        if (String(query).trim().length > 0)
            return base;

        var history = usageHistory;
        var now = Date.now();
        var rows = [];

        for (var i = 0; i < base.length; ++i) {
            rows.push({
                app: base[i],
                index: i,
                score: contextRank("app:" + appKey(base[i]), usageScore(history["app:" + appKey(base[i])], now), now)
            });
        }

        rows.sort(function(a, b) {
            return b.score - a.score || a.index - b.index;
        });

        return rows.map(function(row) {
            return row.app;
        });
    }

    // Keep surviving delegates alive: Qt animates only the actual changes.
    function syncResultModel() {
        if (!modelReady) return;
        var wanted = Object.create(null);
        var rows = results;
        for (var i = 0; i < rows.length; ++i) wanted[appKey(rows[i])] = true;
        for (var j = resultModel.count - 1; j >= 0; --j) {
            if (!wanted[resultModel.get(j).entryKey]) resultModel.remove(j);
        }
        for (var k = 0; k < rows.length; ++k) {
            var app = rows[k], key = appKey(app), found = -1;
            for (var n = k; n < resultModel.count; ++n) {
                if (resultModel.get(n).entryKey === key) { found = n; break; }
            }
            var name = String(app.name || "?"), icon = String((app.quickAction ? QS.Quickshell.iconPath(app.icon, true) : iconResolver(app)) || "");
            if (found < 0) resultModel.insert(k, {entryKey: key, appName: name, iconSource: icon});
            else {
                if (found !== k) resultModel.move(found, k, 1);
                var row = resultModel.get(k);
                if (row.appName !== name) resultModel.setProperty(k, "appName", name);
                if (row.iconSource !== icon) resultModel.setProperty(k, "iconSource", icon);
            }
        }
        updateHighlight();
    }
    function updateHighlight() {
        if (modelReady) grid.currentIndex = results.length ? selected : -1;
    }
    function queryEdited() {
        var before = previousQuery;
        var after = query;
        if (opening && after !== before) contextTouched = true;
        previousQuery = after;
        resetSelection();
        inkMotion.stop();
        inkProgress = 1;
        if (!presented || !effects || before === after) return;
        typingMotion.restart();
        reflowing = true;
        settle.restart();
        // A short overlay only on straightforward appended Latin text. Native
        // editing, selection, IME, RTL, long strings and pastes stay untouched.
        if (/^[ -~]*$/.test(after) && after.indexOf(before) === 0 && after.length === before.length + 1) {
            inkPrefix = before;
            inkSuffix = after.slice(before.length);
            inkProgress = 0;
            inkMotion.restart();
        }
    }
    ListModel { id: resultModel }
    Timer { id: settle; interval: root.resultMs + 110; onTriggered: root.reflowing = false }
    NumberAnimation { id: inkMotion; target: root; property: "inkProgress"; from: 0; to: 1; duration: root.typingMs; easing.type: Easing.OutCubic }
    NumberAnimation { id: typingMotion; target: root; property: "typingPulse"; from: 1; to: 0; duration: root.typingMs + 110; easing.type: Easing.OutCubic }
    Component.onCompleted: { modelReady = true; syncResultModel(); }
    onIconResolverChanged: syncResultModel()
    onSelectedChanged: { updateHighlight(); if (opening && selected !== 0) contextTouched = true; }
    readonly property var results: rankedApps()
    readonly property real targetWidth: Math.min(config.panelWidth, Math.max(200, width - 48))
    readonly property real targetHeight: Math.min(config.panelHeight, Math.max(220, height - 48))
    readonly property int columns: Math.max(1, Math.min(actionMode === "/" ? 3 : config.maxColumns, Math.floor((targetWidth - 64) / 110)))
    signal dismissed(var app)

    function clamp(x) { return Math.max(0, Math.min(1, x)); }
    function phase(a, b) { return clamp((progress - a) / (b - a)); }
    function animateTo(value) {
        motion.stop();
        motion.from = progress;
        motion.to = value;
        motion.duration = config.reducedMotion ? 1 : Math.max(1, Math.round((value === 1 ? config.openMs : config.closeMs) * Math.max(0.18, Math.abs(value-progress))));
        motion.easing.type = value === 1 ? Easing.OutCubic : Easing.InOutCubic;
        motion.start();
    }
    function showLauncher() {
        if (pendingApp !== null) return;
        if (!presented) { usageHistory = readUsage(); beginContext(); }
        if (!presented) { progress = 0; search.text = ""; selected = 0; inkMotion.stop(); typingMotion.stop(); inkProgress = 1; typingPulse = 0; grid.positionViewAtBeginning(); }
        presented = true;
        opening = true;
        search.forceActiveFocus();
        Qt.callLater(function() { if (root.opening) search.forceActiveFocus(); });
        animateTo(1);
    }
    function dismiss(app) {
        if (!presented || !opening) return;

        if (app && app.quickAction === "restart") {
            query = "> restart ";
            search.forceActiveFocus();
            search.cursorPosition = query.length;
            return;
        }
        capturePulse(app && app.quickAction ? null : app);

        pendingApp = app || null;
        opening = false;
        animateTo(0);
    }
    function toggle() {
        if (opening) dismiss(null);
        else if (!pendingApp) showLauncher();
    }
    function moveSelection(delta) {
        if (results.length === 0) return;
        selected = Math.max(0, Math.min(results.length - 1, selected + delta));
        grid.positionViewAtIndex(selected, GridView.Contain);
    }
    function launchSelection() {
        if (selected >= 0 && selected < results.length) dismiss(results[selected]);
    }
    function resetSelection() {
        selected = 0;
        if (grid) grid.positionViewAtBeginning();
    }
    onQueryChanged: queryEdited()
    Keys.onEscapePressed: dismiss(null)
    onResultsChanged: {
        if (results.length === 0) selected = 0;
        else if (selected >= results.length) selected = results.length - 1;
        syncResultModel();
    }

    NumberAnimation {
        id: motion
        target: root; property: "progress"
        onFinished: {
            if (!root.opening && root.progress <= 0.001) {
                root.presented = false;
                var app = root.pendingApp;
                root.pendingApp = null;

                if (app && app.quickAction) {
                    if (app.command)
                        QS.Quickshell.execDetached(app.command);

                    root.dismissed(null);
                } else {
                    if (app) root.rememberLaunch(app);
                    root.dismissed(app);
                }

            }
        }
    }

    // The slow ambient breathing stops when the overlay is hidden.
    SequentialAnimation on drift {
        running: root.presented && root.opening && root.config.ambientMotion && !root.config.reducedMotion && root.config.backgroundMode === "aurora"
        loops: Animation.Infinite
        NumberAnimation { to: 1; duration: 4200; easing.type: Easing.InOutSine }
        NumberAnimation { to: 0; duration: 4200; easing.type: Easing.InOutSine }
    }
    // Backdrop: no always-running effects. The video Loader exists only while open.
    Item {
        anchors.fill: parent
        opacity: root.phase(0, 0.78)
        visible: root.presented
        Rectangle { anchors.fill: parent; color: "#E8F5FF"; opacity: root.config.backgroundMode === "desktop" ? 0 : 1 }
        Image {
            id: art
            anchors.fill: parent
            visible: root.config.backgroundMode === "aurora" || root.config.backgroundMode === "image" || root.config.backgroundMode === "video"
            source: visible ? (root.config.backgroundMode === "image" ? root.config.backgroundImage : Qt.resolvedUrl("rose-theme/clear-blue/aurora.png")) : ""
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: Math.min(2560, Math.ceil(root.width * 1.12))
            sourceSize.height: Math.min(1440, Math.ceil(root.height * 1.12))
            asynchronous: true
            scale: root.config.ambientMotion && !root.config.reducedMotion ? 1.07 - 0.07 * root.progress + 0.036 * root.drift : 1
        }
        Loader {
            id: videoLoader
            anchors.fill: parent
            active: root.presented && root.config.backgroundMode === "video" && String(root.config.backgroundVideo).length > 0
            source: active ? "VideoBackdrop.qml" : ""
            onLoaded: { item.source = root.config.backgroundVideo; item.playing = true; }
            onStatusChanged: if (status === Loader.Error) console.warn("AER: video component unavailable; showing aurora fallback")
        }
        Rectangle {
            anchors.fill: parent
            color: "#143652"
            opacity: root.config.backgroundMode === "desktop" ? root.clamp(root.config.desktopDim) : root.clamp(root.config.backgroundDim) * 0.70
        }
    }

    MouseArea { anchors.fill: parent; enabled: root.presented; onClicked: root.dismiss(null) }

    // The shell expands independently of its content. Icons are translated/faded,
    // never squashed by the resize animation.
    Item {
        id: cardContainer
        width: 136 + (root.targetWidth - 136) * root.phase(0.01, 0.76)
        height: 50 + (root.targetHeight - 50) * root.phase(0.12, 0.92)
        x: (root.width - width) / 2
        y: (root.height - height) / 2 - 72 * (1 - root.progress)
        opacity: root.phase(0, 0.16)
        visible: root.presented
        Rectangle {
            anchors.fill: parent; anchors.margins: -12
            radius: panel.radius + 12; color: "#0873A4D2"; opacity: root.phase(0.2, 0.8) * (1 - root.phase(0.82, 0.995))
        }
        Rectangle {
            anchors.fill: parent; anchors.margins: -6
            radius: panel.radius + 6; color: "#1273A4D2"; opacity: root.phase(0.2, 0.8) * (1 - root.phase(0.82, 0.995))
        }
        Rectangle {
            id: panel
            anchors.fill: parent
            radius: 25 + 3 * root.progress
            color: "transparent"
            border.width: 0
            antialiasing: true
            clip: true
            MouseArea { anchors.fill: parent; enabled: root.presented; onClicked: search.forceActiveFocus() }
            Rectangle {
                anchors.fill: parent
                radius: panel.radius
                color: "#DD84BCEB"
                opacity: 1 - root.phase(0.82, 0.995)
            }
            Item {
                width: root.targetWidth
                height: root.targetHeight
                anchors.centerIn: parent
                opacity: root.phase(0.40, 0.86)
                Image {
                    source: "rose-theme/robin.png"
                    height: Math.max(100, parent.height - 132)
                    width: Math.min(parent.width * 0.48, height * 0.62)
                    x: parent.width * 0.66 - width / 2
                    y: 119
                    fillMode: Image.PreserveAspectFit
                    opacity: 0.46
                    smooth: true
                    mipmap: true
                    transform: Translate { y: -5 * root.drift }
                }
            }
            // A short, soft sweep follows the capsule's expansion.
            Rectangle {
                width: 180; height: panel.height * 2; rotation: 24
                x: -width - 120 + (panel.width + 2 * width + 240) * root.phase(0.27, 0.99)
                y: -panel.height / 2
                opacity: root.config.reducedMotion ? 0 : 0.38 * Math.sin(Math.PI * root.phase(0.27, 0.99))
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 0.5; color: "#809DD9FF" }
                    GradientStop { position: 1; color: "transparent" }
                }
            }
            Row {
                anchors.centerIn: parent; spacing: 8
                opacity: 1 - root.phase(0.22, 0.47)
                Image { source: "rose-theme/clear-blue/mark.png"; width: 26; height: 26; fillMode: Image.PreserveAspectFit }
                Text { text: "AER"; color: "#C7E5FF"; font.family: root.config.fontFamily; font.pixelSize: 15; font.letterSpacing: 3; anchors.verticalCenter: parent.verticalCenter }
            }
            Item {
                id: contents
                width: root.targetWidth
                height: root.targetHeight
                anchors.centerIn: parent
                opacity: root.phase(0.58, 0.80)
                visible: root.presented
                enabled: root.opening
                Item {
                    id: header
                    x: 32; y: 24; width: contents.width - 64; height: 28
                    Row {
                        spacing: 9; anchors.verticalCenter: parent.verticalCenter
                        Image { source: "rose-theme/clear-blue/mark.png"; width: 25; height: 25; fillMode: Image.PreserveAspectFit }
                        Text { text: "AER"; color: "#C7E5FF"; font.family: root.config.fontFamily; font.pixelSize: 15; font.weight: Font.DemiBold; font.letterSpacing: 3; anchors.verticalCenter: parent.verticalCenter }
                    }
                    Text { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: root.apps.length + " applications"; color: "#C7E5FF"; font.family: root.config.fontFamily; font.pixelSize: 13 }
                }
                Rectangle {
                    id: searchBox
                    anchors.horizontalCenter: parent.horizontalCenter; y: 65; width: Math.min(contents.width - 64, 620); height: 61
                    radius: 30; color: "#E584BCEB"; border.color: search.activeFocus ? root.config.accentDeep : root.config.border; border.width: 1
                    Behavior on border.color { ColorAnimation { duration: root.config.reducedMotion ? 0 : 150 } }
                    // A soft kinetic edge and a traveling shimmer respond to each key.
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -5; radius: 35
                        color: "transparent"; border.width: 2; border.color: root.config.accent
                        opacity: root.typingPulse * 0.15
                    }
                    Rectangle {
                        anchors.fill: parent; radius: parent.radius
                        color: "transparent"; border.width: 2; border.color: root.config.accent
                        opacity: root.typingPulse * 0.7
                    }
                    Item {
                        anchors.fill: parent; clip: true
                        Rectangle {
                            width: 150; height: 3; radius: 2; y: parent.height - 5
                            x: Math.max(5, Math.min(parent.width - width - 5, 56 + search.cursorRectangle.x - width / 2))
                            opacity: root.typingPulse * 0.9
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: "transparent" }
                                GradientStop { position: 0.5; color: root.config.accent }
                                GradientStop { position: 1; color: "transparent" }
                            }
                            Behavior on x { NumberAnimation { duration: root.caretMs; easing.type: Easing.OutCubic } }
                        }
                    }
                    // Tiny accent particles trail the insertion point, not the app
                    // icons. All five are idle/invisible between keystrokes.
                    Item {
                        x: 56; width: search.width; height: parent.height; clip: true
                        visible: root.typingPulse > 0.001
                        Repeater {
                            model: 5
                            Rectangle {
                                required property int index
                                readonly property real flight: 1 - root.typingPulse
                                width: index % 2 === 0 ? 3 : 2; height: width
                                radius: width / 2
                                color: root.config.accent
                                x: search.cursorRectangle.x + (10 + index * 6) * flight
                                y: parent.height / 2 + (index - 2) * (7 + flight * 8)
                                opacity: root.typingPulse * (0.50 + (index % 2) * 0.25)
                            }
                        }
                    }
                    Image {
                        id: magnifier; source: "rose-theme/clear-blue/search.png"; x: 18; anchors.verticalCenter: parent.verticalCenter; width: 25; height: 25; fillMode: Image.PreserveAspectFit
                        scale: 1 + 0.14 * root.typingPulse
                        rotation: -8 * root.typingPulse
                    }
                    TextInput {
                        id: search
                        x: 56; width: parent.width - 106; height: parent.height
                        verticalAlignment: TextInput.AlignVCenter
                        selectByMouse: true; clip: true; focus: true
                        font.family: root.config.fontFamily; font.pixelSize: 20
                        color: root.animateInk ? "transparent" : root.config.text; selectionColor: root.config.accentDeep; selectedTextColor: "#E8F5FF"
                        cursorDelegate: Rectangle {
                            width: 2; radius: 1; color: root.config.accent
                            Behavior on x { NumberAnimation { duration: root.caretMs; easing.type: Easing.OutCubic } }
                        }
                        Item {
                            anchors.fill: parent; visible: root.animateInk; clip: true
                            Text {
                                x: search.positionToRectangle(0).x
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.inkPrefix; color: root.config.text; font: search.font
                            }
                            Text {
                                x: search.positionToRectangle(root.inkPrefix.length).x + 4 * (1 - root.inkProgress)
                                y: (parent.height - height) / 2 + 8 * (1 - root.inkProgress)
                                text: root.inkSuffix; font: search.font
                                color: Qt.tint(root.config.text, Qt.rgba(root.config.accent.r, root.config.accent.g, root.config.accent.b, 1 - root.inkProgress))
                                opacity: 0.25 + 0.75 * root.inkProgress
                            }
                        }
                        Keys.priority: Keys.BeforeItem
                        Keys.onPressed: function(event) {
                            var key = event.key;
                            if (key === Qt.Key_Escape) root.dismiss(null);
                            else if (key === Qt.Key_Return || key === Qt.Key_Enter) root.launchSelection();
                            else if (key === Qt.Key_Down) root.moveSelection(root.columns);
                            else if (key === Qt.Key_Up) root.moveSelection(-root.columns);
                            else if (key === Qt.Key_Tab) root.moveSelection(event.modifiers & Qt.ShiftModifier ? -1 : 1);
                            else if (key === Qt.Key_Backtab) root.moveSelection(-1);
                            else if (key === Qt.Key_Right && text.length === 0) root.moveSelection(1);
                            else if (key === Qt.Key_Left && text.length === 0) root.moveSelection(-1);
                            else if (key === Qt.Key_PageDown) root.moveSelection(root.columns * Math.max(1, Math.floor(grid.height / grid.cellHeight)));
                            else if (key === Qt.Key_PageUp) root.moveSelection(-root.columns * Math.max(1, Math.floor(grid.height / grid.cellHeight)));
                            else return;
                            event.accepted = true;
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Find an application…"; color: root.config.muted; font: search.font
                            visible: search.text.length === 0
                        }
                    }
                    Rectangle {
                        width: 33; height: 30; radius: 8; anchors.right: parent.right; anchors.rightMargin: 13; anchors.verticalCenter: parent.verticalCenter
                        color: "#293D52"; visible: search.text.length > 0
                        Text { anchors.centerIn: parent; text: "×"; color: root.config.text; font.pixelSize: 20 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { search.clear(); search.forceActiveFocus(); } }
                    }
                }
                Text {
                    x: 32; y: 143; text: root.actionMode === ";" ? "QUICK NOTE" : root.actionMode === "!" ? "WORKFLOWS" : root.actionMode === "/" ? "FILES & FOLDERS" : root.actionMode === "=" ? "CALCULATOR" : root.actionMode ? (root.query.trim().toLowerCase() === "> restart" ? "TYPE CONFIRM TO RESTART" : "QUICK ACTIONS") : root.query.trim().length ? "SEARCH RESULTS" : "APPLICATIONS"
                    color: "#C7E5FF"; font.family: root.config.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 1.8
                }
                Text {
                    anchors.right: contents.right; anchors.rightMargin: 32; y: 143; text: root.actionMode === ";" ? "LOCAL · PRIVATE" : root.actionMode === "!" ? (root.workflowLoading ? "Loading…" : root.results.length + " available") : root.actionMode === "/" ? (root.fileSearching ? "Searching…" : root.fileRows.length + " found" + (root.fileLimited ? " · partial" : "")) : root.actionMode === "=" ? "LOCAL · OFFLINE" : root.results.length + (root.query.trim().length ? " found" : " available")
                    color: "#C7E5FF"; font.family: root.config.fontFamily; font.pixelSize: 12
                }
                GridView {
                    id: grid
                    visible: root.actionMode !== "=" && root.actionMode !== ";"
                    x: 25; y: 170; width: contents.width - 50; height: Math.max(0, contents.height - 225)
                    clip: true; boundsBehavior: Flickable.StopAtBounds
                    model: resultModel; cellWidth: width / root.columns; cellHeight: Math.max(105, Math.floor(height / Math.max(1, Math.floor(height / 137))))
                    currentIndex: -1
                    cacheBuffer: 100
                    highlightMoveDuration: root.resultMs
                    highlight: Item {
                        width: grid.cellWidth; height: grid.cellHeight
                        opacity: root.phase(0.5, 0.82)
                        Rectangle {
                            width: 90; height: 90
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: -16 + Math.max(8, (grid.cellHeight - 114) / 2)
                            radius: 45
                            color: "#35FFFFFF"
                            border.width: 1
                            border.color: "#C0FFFFFF"
                            Rectangle {
                                anchors.centerIn: parent
                                width: 76; height: 76; radius: 38
                                color: "#32F4FAFF"
                                border.width: 1
                                border.color: "#70FFFFFF"
                            }
                        }
                        Rectangle {
                            width: 6; height: 6; radius: 3; anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom; anchors.bottomMargin: 12; color: root.config.accent
                        }
                    }
                    add: Transition {
                        SequentialAnimation {
                            PauseAnimation { duration: root.effects && root.presented ? Math.min(5, Math.max(0, ViewTransition.index)) * 15 : 0 }
                            ParallelAnimation {
                                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: root.presented ? root.resultMs : 0; easing.type: Easing.OutCubic }
                                NumberAnimation { property: "scale"; from: root.effects ? 0.92 : 1; to: 1; duration: root.presented ? root.resultMs : 0; easing.type: Easing.OutBack }
                                NumberAnimation { property: "y"; from: ViewTransition.destination.y + (root.effects ? 10 : 0); duration: root.presented ? root.resultMs : 0; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                    remove: Transition {
                        ParallelAnimation {
                            NumberAnimation { property: "opacity"; to: 0; duration: root.effects && root.presented ? Math.round(root.resultMs * 0.48) : 0; easing.type: Easing.OutQuad }
                            NumberAnimation { property: "scale"; to: root.effects ? 0.94 : 1; duration: root.effects && root.presented ? Math.round(root.resultMs * 0.48) : 0; easing.type: Easing.OutQuad }
                        }
                    }
                    displaced: Transition {
                        NumberAnimation { properties: "x,y"; duration: root.presented ? root.resultMs : 0; easing.type: Easing.OutCubic }
                    }
                    move: Transition {
                        NumberAnimation { properties: "x,y"; duration: root.presented ? root.resultMs : 0; easing.type: Easing.OutCubic }
                    }
                    delegate: Item {
                        id: tile
                        property alias pulseIcon: appIcon
                        required property string entryKey
                        required property string appName
                        required property string iconSource
                        required property int index
                        readonly property bool chosen: index === root.selected
                        property real focusAmount: chosen ? 1 : 0
                        Behavior on focusAmount {
                            NumberAnimation {
                                duration: root.config.reducedMotion ? 0 : 240
                                easing.type: Easing.OutBack
                            }
                        }
                        readonly property real delay: Math.min(0.28, Math.max(0, Math.min(index, 17) * root.config.tileStaggerMs / Math.max(1, root.config.openMs) * 0.5))
                        readonly property real reveal: root.config.reducedMotion ? 1 : root.clamp((root.progress - 0.50 - delay) / 0.20)
                        width: grid.cellWidth; height: grid.cellHeight
                        Item {
                            id: tileBg
                            anchors.fill: parent; anchors.margins: 5
                            opacity: tile.reveal
                            transform: Translate { y: 18 * (1 - tile.reveal) }
                            Rectangle {
                                width: 62; height: 62; radius: 17; anchors.top: parent.top; anchors.topMargin: Math.max(8, (tileBg.height - 104) / 2); anchors.horizontalCenter: parent.horizontalCenter
                                color: tile.chosen ? "#18FFFFFF" : "transparent"
                                border.width: 0
                                opacity: root.pulseVisible && tile.entryKey === root.pulseKey ? 0 : 1
                                Behavior on color { ColorAnimation { duration: root.config.reducedMotion ? 0 : 140 } }
                                scale: 1 + 0.16 * tile.focusAmount
                                transform: Translate { y: -7 * tile.focusAmount }
                                Image {
                                    id: appIcon
                                    width: 54; height: 54; anchors.centerIn: parent
                                    source: tile.iconSource
                                    sourceSize.width: 64; sourceSize.height: 64
                                    fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true
                                    asynchronous: true
                                    visible: status === Image.Ready
                                }
                                Text { anchors.centerIn: parent; visible: !appIcon.visible; text: String(tile.appName || "?").slice(0,1).toUpperCase(); color: root.config.accent; font.pixelSize: 27; font.weight: Font.DemiBold; font.family: root.config.fontFamily }
                            }
                            Text {
                                anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: 6; anchors.rightMargin: 6; anchors.top: parent.top; anchors.topMargin: Math.max(8, (tileBg.height - 104) / 2) + 72
                                text: tile.appName; color: "#C7E5FF"; font.family: root.config.fontFamily; font.pixelSize: 15; font.weight: Font.Bold
                                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WrapAtWordBoundaryOrAnywhere; elide: Text.ElideRight; maximumLineCount: 2
                            }
                        }
                        MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: { if (root.opening && root.progress > 0.9 && !root.reflowing && tile.index >= 0) root.selected = tile.index; } onClicked: { if (tile.index >= 0 && tile.index < root.results.length && root.appKey(root.results[tile.index]) === tile.entryKey) { root.selected = tile.index; root.launchSelection(); } } }
                    }
                }
                Rectangle {
                    width: 3; radius: 2; x: contents.width - 13; y: grid.y + (grid.contentY - grid.originY) * (grid.height / Math.max(1, grid.height, grid.contentHeight))
                    height: Math.max(22, grid.height * grid.height / Math.max(1, grid.height, grid.contentHeight))
                    color: root.config.accentDeep; opacity: grid.contentHeight > grid.height ? 0.6 : 0
                }
                Column {
                    anchors.centerIn: grid; spacing: 7; opacity: root.results.length === 0 && root.actionMode !== "=" && root.actionMode !== ";" ? 1 : 0; visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: root.resultMs; easing.type: Easing.OutCubic } }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.actionMode === "!" ? (root.workflowLoading ? "Loading workflows…" : root.workflowError ? "Configuration error" : "No matching workflows") : root.actionMode === "/" ? (root.fileQuery.length < 2 ? "Find your files" : root.fileSearching ? "Searching…" : root.fileFailed ? "Search failed" : root.fileLimited ? "No matches in scanned files" : "No matching files") : root.actionMode ? "No matching actions" : "No matching applications"; color: root.config.text; font.family: root.config.fontFamily; font.pixelSize: 19 }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.actionMode === "!" ? (root.workflowError || "Edit workflows.json to add projects.") : root.actionMode === "/" ? (root.fileLimited ? "Try a more specific name or path." : "Search visible files in your home folder.") : root.actionMode ? "Try > lock, > restart, @ downloads or @ github" : "Try a different name or keyword."; color: "#C7E5FF"; font.family: root.config.fontFamily; font.pixelSize: 13 }
                }

                Item {
                    anchors.fill: grid
                    visible: root.actionMode === "=" || root.actionMode === ";"
                    opacity: root.phase(0.50, 0.85)

                    Column {
                        anchors.centerIn: parent
                        width: parent.width
                        spacing: 12

                        Text {
                            width: parent.width
                            text: root.actionMode === ";" ? "QUICK CAPTURE" : root.calcAnswer.ok ? "RESULT" : "ARITHMETIC"
                            horizontalAlignment: Text.AlignHCenter
                            color: root.config.muted
                            font.family: root.uiFont
                            font.pixelSize: 12
                            font.letterSpacing: 2
                            font.weight: Font.DemiBold
                        }

                        Text {
                            width: parent.width - 32
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.actionMode === ";" ? (root.noteValid ? root.noteText || "Write something…" : "Note too long") : root.calcAnswer.text
                            horizontalAlignment: Text.AlignHCenter
                            font.family: root.uiFont
                            font.pixelSize: root.actionMode === ";" ? 25 : root.calcAnswer.ok ? 54 : 24
                            font.weight: Font.Bold
                            fontSizeMode: Text.Fit
                            minimumPixelSize: 14
                            wrapMode: root.actionMode === ";" ? Text.Wrap : Text.NoWrap
                            maximumLineCount: root.actionMode === ";" ? 3 : 1
                            elide: Text.ElideRight
                            color: root.config.accent
                        }

                        Text {
                            width: parent.width
                            text: root.actionMode === ";" ? (root.noteValid ? (root.noteText ? "Enter or click to save" : "Type a note or press Enter to open notes") : "Maximum 4000 characters") : root.calcAnswer.ok ? "Enter or click to copy" : "+   −   ×   ÷   %   ^   ( )"
                            horizontalAlignment: Text.AlignHCenter
                            color: root.config.muted
                            font.family: root.uiFont
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: (root.actionMode === ";" ? root.noteValid : root.calcAnswer.ok) && root.opening
                        cursorShape: enabled
                            ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.launchSelection()
                    }
                }

                Rectangle { x: 32; y: contents.height - 50;
 width: contents.width - 64; height: 1; color: "transparent" }
                Row {
                    x: 33; y: contents.height - 36; spacing: contents.width > 620 ? 20 : 10
                    Repeater {
                        model: root.actionMode === ";" ? ["↵  Save / Open", "Esc  Cancel"] : root.actionMode === "=" ? ["↵  Copy", "Esc  Close"] : ["↑ ↓  Navigate", "Tab  Next", root.actionMode ? "↵  Select" : "↵  Open", "Esc  Close"]
                        Text { required property string modelData; text: modelData; color: "#C7E5FF"; font.family: root.config.fontFamily; font.pixelSize: contents.width > 620 ? 12 : 10 }
                    }
                }
                Text {
                    anchors.right: contents.right; anchors.rightMargin: 32; y: contents.height - 36
                    text: root.results.length && root.selected < root.results.length ? (root.results[root.selected].filePath || root.results[root.selected].name) : ""
                    color: root.config.accent; font.family: root.config.fontFamily; font.pixelSize: 12; width: root.actionMode === "/" ? contents.width * 0.36 : Math.min(180, contents.width * 0.22); horizontalAlignment: Text.AlignRight; elide: root.actionMode === "/" ? Text.ElideLeft : Text.ElideRight
                    visible: contents.width > 620
                }
            }
        }
    }

    Item {
        id: launchPulseLayer
        z: 100
        visible: root.pulseVisible
        x: root.pulseOrigin.x - width / 2
        y: root.pulseOrigin.y - height / 2 - 21 * root.pulseT
        width: root.pulseSize
        height: root.pulseSize

        Rectangle {
            anchors.centerIn: parent
            width: parent.width * (1.05 + 2.1 * root.pulseT)
            height: width
            radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: root.config.accent
            opacity: Math.sin(Math.PI * root.pulseT) * 0.80
        }

        Item {
            anchors.fill: parent
            scale: 1 + 0.90 * root.pulseT
            opacity: 1 - root.clamp((root.pulseT - 0.22) / 0.78)

            Image {
                id: launchPulseIcon
                anchors.fill: parent
                source: root.pulseVisible ? root.pulseSource : ""
                sourceSize.width: 64
                sourceSize.height: 64
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                visible: status === Image.Ready
            }

            Text {
                anchors.centerIn: parent
                visible: !launchPulseIcon.visible
                text: root.pulseLetter
                color: root.config.accent
                font.family: root.config.fontFamily
                font.pixelSize: Math.max(12, parent.width * 0.56)
                font.weight: Font.Bold
            }
        }
    }
}
