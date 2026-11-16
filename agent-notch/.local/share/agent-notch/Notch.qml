import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell

// A notch on the right screen edge with one ring per agent, showing the percent
// left of its weekly usage window. Collapsed, only a thin strip shows;
// hovering the strip slides the notch out, and hovering a ring opens a card
// with every window. Clicking a ring refreshes all agents.
//
// The window is a layer-shell surface: it stays above other windows without
// taking space from them. Only its visible parts take mouse input (see
// InputRegion in agent_notch.py), so the transparent parts let clicks through to
// the windows below.
Window {
    id: root

    // Agents and InputRegion, from agent_notch.py
    required property var agents
    required property var inputRegion

    // icons from Custom Icon Fonts, the same ones nvim uses
    // (vim/.config/nvim/lua/shared/glyphs.lua)
    readonly property var glyphs: ({
            claude: "",
            codex: ""
        })

    readonly property int notchW: 76
    readonly property int shoulder: 22 // where the body curves into the screen edge
    readonly property int bodyX: 6 // left edge of the body, inside the notch
    readonly property int cornerR: 18
    readonly property int ringSize: 46
    readonly property int ringBlockH: ringSize + 4 + 18 // ring, spacing, percentage
    readonly property int ringSpacing: 18
    readonly property int cardW: 300
    readonly property int cardGap: 10
    readonly property int stripW: 3
    readonly property int stripH: 60

    readonly property var list: agents.agents
    readonly property int notchH: 2 * shoulder + 28 + list.length * ringBlockH + (list.length - 1) * ringSpacing

    property bool expanded: false
    property int hoveredIndex: -1
    // 0 = collapsed, 1 = fully out
    property real reveal: expanded ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: 150
            easing.type: Easing.OutCubic
        }
    }

    property real now: Date.now() / 1000
    Timer {
        interval: 30 * 1000
        running: root.reveal > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = Date.now() / 1000
    }

    width: notchW + cardGap + cardW
    // room for the card, which grows past the notch with the usage chart
    height: notchH + 340
    color: "transparent"
    visible: true

    // [x, y, width, height] of each part that takes mouse input: the strip when
    // collapsed, otherwise the notch and the open card
    readonly property var inputRects: reveal === 0 ? [[width - stripW, (height - stripH) / 2, stripW, stripH]] : [[width - notchW, notch.y, notchW, notchH]].concat(card.visible ? [[card.x, card.y, card.width, card.height]] : [])
    onInputRectsChanged: inputRegion.set(inputRects)
    Component.onCompleted: inputRegion.set(inputRects)

    // KWin picks the window type from the scope (kwin src/layershellv1window.cpp,
    // scopeToType()); an unknown scope makes a normal window, which "Show
    // desktop" hides, while a dock stays, like Plasma's panels
    LayerShell.Window.scope: "dock"
    LayerShell.Window.anchors: LayerShell.Window.AnchorRight
    LayerShell.Window.layer: LayerShell.Window.LayerTop
    LayerShell.Window.exclusionZone: 0
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone

    // the window's own colors (Window color set of the Plasma color scheme)
    Kirigami.Theme.colorSet: Kirigami.Theme.Window
    Kirigami.Theme.inherit: false
    readonly property color bg: Kirigami.Theme.backgroundColor
    readonly property color fg: Kirigami.Theme.textColor
    readonly property color dim: Kirigami.Theme.disabledTextColor
    readonly property color track: Qt.tint(bg, Qt.rgba(fg.r, fg.g, fg.b, 0.1))

    // the scheme's red, amber and green, blended 30% into the background so
    // they sit softer on it
    function levelColor(left) {
        const c = left < 20 ? Kirigami.Theme.negativeTextColor : left < 50 ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.positiveTextColor;
        return Qt.tint(bg, Qt.rgba(c.r, c.g, c.b, 0.7));
    }
    function faint(alpha) {
        return Qt.rgba(fg.r, fg.g, fg.b, alpha);
    }

    // a window whose reset time has passed is full again, even before the next fetch
    function leftOf(w) {
        return w.resetsAt && w.resetsAt <= now ? 100 : w.left;
    }

    // the general weekly window, or the first one when an agent has none
    function mainWindow(agent) {
        return agent.windows.find(w => w.name === "Weekly") || agent.windows[0] || null;
    }

    function windowLabel(name) {
        return name === "5h" ? "5h session" : name;
    }

    function resetText(t) {
        if (!t)
            return "";
        const d = t - now;
        if (d <= 0)
            return "Reset";
        if (d < 3600)
            return "Resets in " + Math.max(1, Math.round(d / 60)) + " min";
        const date = new Date(t * 1000);
        return "Resets " + (d < 20 * 3600 ? Qt.formatTime(date, "HH:mm") : Qt.formatDateTime(date, "ddd HH:mm"));
    }

    function isStale(agent) {
        return agent.asOf > 0 && now - agent.asOf > 15 * 60;
    }

    function hasError(agent) {
        return agent.error !== "" && agent.errorKind !== "rate_limited";
    }

    Timer {
        id: collapseTimer
        interval: 400
        onTriggered: {
            root.expanded = false;
            root.hoveredIndex = -1;
        }
    }

    Item {
        anchors.fill: parent

        HoverHandler {
            onHoveredChanged: {
                if (hovered) {
                    collapseTimer.stop();
                    root.expanded = true;
                } else {
                    collapseTimer.restart();
                }
            }
        }

        // collapsed state: a thin strip in the accent color
        Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: root.stripW
            height: root.stripH
            radius: width / 2
            color: Kirigami.Theme.highlightColor
            opacity: 0.8 * (1 - root.reveal)
        }

        Shape {
            id: notch
            width: root.notchW
            height: root.notchH
            anchors.verticalCenter: parent.verticalCenter
            x: parent.width - width * root.reveal
            visible: root.reveal > 0
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: Qt.rgba(root.bg.r, root.bg.g, root.bg.b, 0.96)
                strokeColor: "transparent"
                startX: notch.width
                startY: 0
                PathCubic {
                    x: notch.width - root.shoulder
                    y: root.shoulder
                    control1X: notch.width
                    control1Y: root.shoulder * 0.55
                    control2X: notch.width - root.shoulder * 0.45
                    control2Y: root.shoulder
                }
                PathLine {
                    x: root.bodyX + root.cornerR
                    y: root.shoulder
                }
                PathQuad {
                    x: root.bodyX
                    y: root.shoulder + root.cornerR
                    controlX: root.bodyX
                    controlY: root.shoulder
                }
                PathLine {
                    x: root.bodyX
                    y: notch.height - root.shoulder - root.cornerR
                }
                PathQuad {
                    x: root.bodyX + root.cornerR
                    y: notch.height - root.shoulder
                    controlX: root.bodyX
                    controlY: notch.height - root.shoulder
                }
                PathLine {
                    x: notch.width - root.shoulder
                    y: notch.height - root.shoulder
                }
                PathCubic {
                    x: notch.width
                    y: notch.height
                    control1X: notch.width - root.shoulder * 0.45
                    control1Y: notch.height - root.shoulder
                    control2X: notch.width
                    control2Y: notch.height - root.shoulder * 0.55
                }
                PathLine {
                    x: notch.width
                    y: 0
                }
            }

            Column {
                x: root.bodyX
                y: root.shoulder + 14
                width: notch.width - root.bodyX
                spacing: root.ringSpacing

                Repeater {
                    // a count, not the list: every fetch sends a new list, and a
                    // list model would rebuild the delegates, whose new
                    // HoverHandlers briefly all sit at y = 0 and leave
                    // hoveredIndex on the last ring
                    model: root.list.length
                    delegate: Item {
                        id: ringBlock
                        required property int index
                        readonly property var agent: root.list[index]
                        readonly property var shown: root.mainWindow(agent)
                        readonly property real pctLeft: shown ? root.leftOf(shown) : 0

                        width: parent.width
                        height: root.ringBlockH

                        HoverHandler {
                            onHoveredChanged: if (hovered)
                                root.hoveredIndex = ringBlock.index
                        }
                        TapHandler {
                            onTapped: root.agents.refresh()
                        }

                        Item {
                            id: ring
                            width: root.ringSize
                            height: root.ringSize
                            anchors.horizontalCenter: parent.horizontalCenter

                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: root.hoveredIndex === ringBlock.index ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
                            }
                            Shape {
                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer
                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: root.track
                                    strokeWidth: 4
                                    PathAngleArc {
                                        centerX: root.ringSize / 2
                                        centerY: root.ringSize / 2
                                        radiusX: root.ringSize / 2 - 4
                                        radiusY: root.ringSize / 2 - 4
                                        startAngle: 0
                                        sweepAngle: 360
                                    }
                                }
                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: root.levelColor(ringBlock.pctLeft)
                                    strokeWidth: 4
                                    capStyle: ShapePath.RoundCap
                                    PathAngleArc {
                                        centerX: root.ringSize / 2
                                        centerY: root.ringSize / 2
                                        radiusX: root.ringSize / 2 - 4
                                        radiusY: root.ringSize / 2 - 4
                                        startAngle: -90
                                        sweepAngle: ringBlock.shown ? 3.6 * ringBlock.pctLeft : 0
                                    }
                                }
                            }
                            Text {
                                anchors.centerIn: parent
                                text: root.glyphs[ringBlock.agent.id] || ""
                                font.family: "Custom Icon Fonts"
                                font.pixelSize: 20
                                color: root.fg
                            }
                            // a failed fetch other than "asked too often"
                            Rectangle {
                                visible: root.hasError(ringBlock.agent)
                                width: 9
                                height: 9
                                radius: 4.5
                                x: parent.width - width
                                y: 0
                                color: Kirigami.Theme.negativeTextColor
                                border.color: root.bg
                                border.width: 1.5
                            }
                        }
                        Text {
                            anchors.top: ring.bottom
                            anchors.topMargin: 4
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: ringBlock.shown ? Math.round(ringBlock.pctLeft) + "%" : "--"
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: root.isStale(ringBlock.agent) ? root.dim : root.fg
                        }
                    }
                }
            }
        }

        // card for the hovered ring
        Item {
            id: card
            readonly property var agent: root.hoveredIndex >= 0 ? root.list[root.hoveredIndex] : null
            readonly property real ringCenterY: notch.y + root.shoulder + 14 + Math.max(0, root.hoveredIndex) * (root.ringBlockH + root.ringSpacing) + root.ringSize / 2

            visible: agent !== null && root.reveal === 1
            width: root.cardW
            height: content.implicitHeight + 32
            x: 0
            y: Math.max(0, Math.min(parent.height - height, ringCenterY - 40))

            // pointer towards the ring
            Rectangle {
                width: 12
                height: 12
                rotation: 45
                x: card.width - 7
                y: card.ringCenterY - card.y - 6
                color: Qt.rgba(root.bg.r, root.bg.g, root.bg.b, 0.97)
            }
            Rectangle {
                anchors.fill: parent
                radius: 14
                color: Qt.rgba(root.bg.r, root.bg.g, root.bg.b, 0.97)
            }

            Column {
                id: content
                x: 16
                y: 16
                width: card.width - 32
                spacing: 12

                Row {
                    spacing: 8
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: card.agent ? root.glyphs[card.agent.id] || "" : ""
                        font.family: "Custom Icon Fonts"
                        font.pixelSize: 18
                        color: root.fg
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: card.agent ? card.agent.name + " usage" : ""
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: root.fg
                    }
                }

                Repeater {
                    model: card.agent ? card.agent.windows : []
                    delegate: Column {
                        required property var modelData
                        readonly property real pctLeft: root.leftOf(modelData)
                        width: content.width
                        spacing: 6

                        Item {
                            width: parent.width
                            height: 16
                            Text {
                                text: root.windowLabel(modelData.name)
                                font.pixelSize: 12
                                color: root.fg
                            }
                            Text {
                                anchors.right: parent.right
                                text: root.resetText(modelData.resetsAt)
                                font.pixelSize: 12
                                color: root.dim
                            }
                        }
                        Rectangle {
                            width: parent.width
                            height: 6
                            radius: 3
                            color: root.track
                            Rectangle {
                                width: parent.width * parent.parent.pctLeft / 100
                                height: parent.height
                                radius: 3
                                color: root.levelColor(parent.parent.pctLeft)
                            }
                        }
                        Text {
                            text: Math.round(parent.pctLeft) + "% left"
                            font.pixelSize: 12
                            color: root.dim
                        }
                    }
                }

                // the main window's usage so far, against an even pace to the
                // reset and the current pace carried on to the reset
                Item {
                    id: chart
                    readonly property var win: card.agent ? root.mainWindow(card.agent) : null
                    readonly property bool active: win !== null && win.length > 0 && win.resetsAt > root.now

                    readonly property real end: active ? win.resetsAt : 0
                    readonly property real start: active ? end - win.length : 0
                    readonly property real elapsed: Math.max(0, root.now - start)
                    readonly property real used: active ? 100 - root.leftOf(win) : 0
                    readonly property real projected: active && elapsed > 0 ? used * win.length / elapsed : used
                    // the scale stretches past 100% when the pace overshoots, up to 150%
                    readonly property real yMax: Math.min(150, Math.max(100, projected))
                    readonly property real plotH: 90
                    // inset of the plot inside the chart, so the dot and line ends aren't cut off
                    readonly property real pad: 5
                    readonly property color lineColor: active ? root.levelColor(root.leftOf(win)) : root.fg

                    // gridlines at each midnight, or each hour for windows up to two days
                    readonly property real step: active && win.length > 2 * 86400 ? 86400 : 3600
                    readonly property var ticks: {
                        if (!active)
                            return [];
                        const d = new Date(start * 1000);
                        if (step === 86400)
                            d.setHours(24, 0, 0, 0);
                        else
                            d.setMinutes(60, 0, 0);
                        const result = [];
                        while (d.getTime() / 1000 < end) {
                            result.push(d.getTime() / 1000);
                            if (step === 86400)
                                d.setDate(d.getDate() + 1);
                            else
                                d.setHours(d.getHours() + 1);
                        }
                        return result;
                    }
                    // one label per span between gridlines; spans under 40% of a step
                    // (the cut-off ends) stay unlabeled
                    readonly property var spans: {
                        const edges = [start].concat(ticks, [end]);
                        const result = [];
                        for (let i = 0; i + 1 < edges.length; i++) {
                            if (edges[i + 1] - edges[i] < 0.4 * step)
                                continue;
                            const date = new Date(edges[i] * 1000);
                            result.push({
                                mid: (edges[i] + edges[i + 1]) / 2,
                                text: step === 86400 ? Qt.formatDate(date, "ddd") : Qt.formatTime(date, "HH"),
                                current: edges[i] <= root.now && root.now < edges[i + 1]
                            });
                        }
                        return result;
                    }
                    // the recorded points as steps, ending at the current reading
                    readonly property var usedPath: {
                        if (!active)
                            return [];
                        const points = win.history.filter(p => p[0] >= start);
                        const result = [];
                        let last = null;
                        for (const p of points) {
                            if (last !== null)
                                result.push(Qt.point(px(p[0]), py(last)));
                            result.push(Qt.point(px(p[0]), py(p[1])));
                            last = p[1];
                        }
                        if (last !== null)
                            result.push(Qt.point(px(root.now), py(last)));
                        result.push(Qt.point(px(root.now), py(used)));
                        return result;
                    }

                    // the used line closed along the baseline, for the fill under it
                    readonly property var fillPath: usedPath.length ? usedPath.concat([Qt.point(px(root.now), py(0)), Qt.point(usedPath[0].x, py(0))]) : []

                    function px(t) {
                        return pad +(t - start) / (end - start) * (width - 2 * pad);
                    }
                    function py(u) {
                        return pad + (plotH - 2 * pad) * (1 - Math.min(u, yMax) / yMax);
                    }

                    visible: active
                    width: parent.width
                    height: active ? plotH + 22 + summary.height : 0

                    Repeater {
                        model: chart.ticks
                        delegate: Rectangle {
                            required property real modelData
                            x: chart.px(modelData)
                            y: chart.pad
                            width: 1
                            height: chart.plotH - 2 * chart.pad
                            color: root.faint(0.06)
                        }
                    }
                    Repeater {
                        model: chart.spans
                        delegate: Text {
                            required property var modelData
                            x: chart.px(modelData.mid) - width / 2
                            y: chart.plotH + 2
                            text: modelData.text
                            font.pixelSize: 11
                            font.weight: modelData.current ? Font.DemiBold : Font.Normal
                            color: modelData.current ? root.fg : root.dim
                        }
                    }

                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer

                        // limit
                        ShapePath {
                            strokeColor: root.faint(0.3)
                            strokeWidth: 1
                            fillColor: "transparent"
                            startX: chart.px(chart.start)
                            startY: chart.py(100)
                            PathLine {
                                x: chart.px(chart.end)
                                y: chart.py(100)
                            }
                        }
                        // baseline
                        ShapePath {
                            strokeColor: root.faint(0.12)
                            strokeWidth: 1
                            fillColor: "transparent"
                            startX: chart.px(chart.start)
                            startY: chart.py(0)
                            PathLine {
                                x: chart.px(chart.end)
                                y: chart.py(0)
                            }
                        }
                        // even pace
                        ShapePath {
                            strokeColor: root.faint(0.12)
                            strokeWidth: 1
                            strokeStyle: ShapePath.DashLine
                            dashPattern: [1, 3]
                            fillColor: "transparent"
                            startX: chart.px(chart.start)
                            startY: chart.py(0)
                            PathLine {
                                x: chart.px(chart.end)
                                y: chart.py(100)
                            }
                        }
                        // pace now
                        ShapePath {
                            strokeColor: Qt.rgba(chart.lineColor.r, chart.lineColor.g, chart.lineColor.b, 0.7)
                            strokeWidth: 2
                            strokeStyle: ShapePath.DashLine
                            dashPattern: [2, 2]
                            fillColor: "transparent"
                            startX: chart.px(root.now)
                            startY: chart.py(chart.used)
                            PathLine {
                                x: chart.px(chart.end)
                                y: chart.py(chart.projected)
                            }
                        }
                        // used, fill
                        ShapePath {
                            strokeColor: "transparent"
                            fillGradient: LinearGradient {
                                x1: 0
                                y1: chart.py(chart.yMax)
                                x2: 0
                                y2: chart.py(0)
                                GradientStop {
                                    position: 0
                                    color: Qt.rgba(chart.lineColor.r, chart.lineColor.g, chart.lineColor.b, 0.3)
                                }
                                GradientStop {
                                    position: 1
                                    color: Qt.rgba(chart.lineColor.r, chart.lineColor.g, chart.lineColor.b, 0.03)
                                }
                            }
                            PathPolyline {
                                path: chart.fillPath
                            }
                        }
                        // used
                        ShapePath {
                            strokeColor: chart.lineColor
                            strokeWidth: 2
                            joinStyle: ShapePath.RoundJoin
                            capStyle: ShapePath.RoundCap
                            fillColor: "transparent"
                            PathPolyline {
                                path: chart.usedPath
                            }
                        }
                    }
                    Rectangle {
                        width: 8
                        height: 8
                        radius: 4
                        x: chart.px(root.now) - 4
                        y: chart.py(chart.used) - 4
                        color: chart.lineColor
                    }

                    Text {
                        id: summary
                        y: chart.plotH + 22
                        width: parent.width
                        wrapMode: Text.Wrap
                        // past 100%, the time the limit is hit at the current pace
                        text: {
                            if (!chart.active)
                                return "";
                            const head = Math.round(chart.used) + "% used - ";
                            if (chart.projected < 100)
                                return head + "on pace for " + Math.round(chart.projected) + "% by " + Qt.formatDateTime(new Date(chart.end * 1000), "ddd HH:mm");
                            const out = chart.start + chart.elapsed * 100 / Math.max(chart.used, 0.1);
                            return head + "at this pace, out by " + Qt.formatDateTime(new Date(out * 1000), "ddd HH:mm");
                        }
                        font.pixelSize: 12
                        color: chart.projected < 100 ? root.dim : root.levelColor(35)
                    }
                }

                Text {
                    visible: card.agent !== null && card.agent.error !== ""
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: card.agent ? card.agent.error : ""
                    font.pixelSize: 12
                    color: card.agent && root.hasError(card.agent) ? Kirigami.Theme.negativeTextColor : root.dim
                }

                Text {
                    visible: card.agent !== null && card.agent.asOf > 0 && (root.isStale(card.agent) || card.agent.error !== "")
                    text: card.agent ? "as of " + Qt.formatTime(new Date(card.agent.asOf * 1000), "HH:mm") : ""
                    font.pixelSize: 11
                    color: root.dim
                }
            }
        }
    }
}
