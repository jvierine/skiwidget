import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
    id: root
    moduleName: "jvierine.skiwidget"
    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight
    property bool opened: false
    property double lastAttempt: 0
    property var report: ({})
    property double clockMs: Date.now()
    readonly property bool automatic: setting("autoRefresh", true)
    readonly property string locationJson: JSON.stringify(setting("location", {name:"Tromsø", lat:69.6492, lon:18.9553}))
    property string requestedLocation: ""
    onLocationJsonChanged: {
        report = {}
        selectedDay = 0
        if (automatic && startup) startup.restart()
    }
    readonly property bool fresh: clockMs >= report.fetched && clockMs < report.expires && clockMs - report.fetched < 3600000
    property int selectedDay: 0
    readonly property var days: fresh && report.days ? report.days : []
    readonly property var chosen: days[selectedDay] || ({})
    readonly property var current: fresh && report.current && report.current.code ? report.current : null
    readonly property int level: days.length && days[0].level ? days[0].level : 0
    function shade(n) { return ["#b6bec8","#80cc54","#ffea00","#ff9900","#ed2224","#ff3030"][n] }
    function dateLabel(d) {
        if (!d) return ""
        return new Date(d + "T12:00:00").toLocaleDateString(Qt.locale(Commons.I18n.formatLocale), "ddd dd")
    }
    property int detailTab: 0
    readonly property bool snowView: detailTab !== 0
    readonly property string mapLayer: detailTab === 2 ? "sdfsw" : "sd"
    property string requestedLayer: ""
    property int daysAgo: 0
    property int requestedOffset: -1
    property var snowMap: ({})
    onOpenedChanged: {
        if (opened) selectedDay = 0
        else { detailTab = 0; daysAgo = 0 }
    }
    function loadMap(force = false) {
        snowMap = {}
        if (opened && snowView && !mapQuery.running) {
            mapQuery.force = force
            requestedLayer = mapLayer
            requestedOffset = daysAgo
            mapQuery.running = true
        }
    }
    onDetailTabChanged: Qt.callLater(function() { if (root.snowView) root.loadMap() })
    onDaysAgoChanged: if (snowView) loadMap()
    Process {
        id: mapQuery
        property bool force: false
        command: ["timeout", "25", "python3", "-I", decodeURIComponent(Qt.resolvedUrl("snowmap.py").toString().slice(7)), String(root.requestedOffset), root.requestedLayer, force ? "--refresh" : "--cached"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text)
                    if (result.offset === root.daysAgo && result.layer === root.mapLayer) root.snowMap = result
                } catch (_) { root.snowMap = {} }
            }
        }
        onExited: Qt.callLater(function() {
            if (root.opened && root.snowView && (root.requestedOffset !== root.daysAgo || root.requestedLayer !== root.mapLayer)) root.loadMap()
        })
    }
    onChosenChanged: if (body) body.contentY = 0
    readonly property string danger: (level ? level + " · " : "") + trn.t("d" + level)
    function open() { opened = true }
    function close() { opened = false }
    function refresh() {
        if (query.running) return
        requestedLocation = locationJson
        lastAttempt = Date.now()
        query.running = true
    }
    function icon(code) {
        if (code.includes("thunder")) return ""
        if (code.includes("snow")) return ""
        if (code.includes("sleet")) return ""
        if (code.includes("rain")) return ""
        if (code.includes("fog")) return ""
        if (code === "cloudy") return ""
        const dark = code.includes("night") || code.includes("polartwilight")
        if (code.startsWith("clearsky")) return dark ? "" : ""
        return dark ? "" : ""
    }
    readonly property var dirs: ["N","NE","E","SE","S","SW","W","NW"]
    function from(deg) { return ["N","NE","E","SE","S","SW","W","NW"][Math.round(deg / 45) % 8] }
    function arrow(deg) { return ["↓","↙","←","↖","↑","↗","→","↘"][Math.round(deg / 45) % 8] }
    function fmt(n) { return Commons.I18n.formatNumber(n, 1) }
    Translations { id: trn; directory: Qt.resolvedUrl("i18n") }
    Timer { id: startup; interval: 250; running: root.automatic; onTriggered: root.refresh() }
    Process {
        id: query
        command: ["timeout","20","python3","-I",decodeURIComponent(Qt.resolvedUrl("forecast.py").toString().slice(7)),
                  /^(nb|nn|no)/.test(Commons.I18n.language) ? "no" : "en", "--location", root.requestedLocation]
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.requestedLocation !== root.locationJson) {
                    if (root.automatic) startup.restart()
                    return
                }
                root.clockMs = Date.now()
                try { root.report = JSON.parse(text) } catch (_) { root.report = {} }
            }
        }
    }
    Timer {
        interval: 15000
        repeat: true
        running: root.automatic || root.fresh
        onTriggered: {
            root.clockMs = Date.now()
            const rollover = root.report.expires && root.clockMs >= root.report.expires
            const hourChanged = Math.floor(root.clockMs / 3600000) !== Math.floor(root.report.fetched / 3600000)
            if (root.automatic && (rollover || root.clockMs - root.lastAttempt >= 60000) &&
                (!root.fresh || hourChanged || root.clockMs - root.report.fetched >= 900000)) root.refresh()
        }
    }
    component LabelText: Text {
        textFormat: Text.PlainText
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        color: Commons.Color.popups.text
    }
    component Badge: Rectangle {
        property int rating: root.level
        width: Style.space(19)
        height: width
        radius: Style.space(5)
        color: rating === 5 ? "#151515" : root.shade(rating)
        border.width: rating === 5 ? 2 : 0
        border.color: root.shade(rating)
        LabelText {
            anchors.centerIn: parent
            text: parent.rating || "?"
            font.bold: true
            font.pixelSize: Style.space(13)
            color: parent.rating >= 4 ? "white" : "#12161a"
        }
    }
    WidgetButton {
        id: button
        anchors.fill: parent
        hasVisualContent: true
        fixedWidth: barRow.implicitWidth + Style.space(14)
        tooltipText: trn.t("tip").arg(root.danger)
        onPressed: b => {
            if (b === Qt.RightButton || b === Qt.MiddleButton) root.refresh()
            else root.opened = !root.opened
        }
        Row {
            id: barRow
            anchors.centerIn: parent
            spacing: Style.space(6)
            LabelText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.current ? root.icon(root.current.code) : "Yr"
                font.pixelSize: Style.font.icon
                color: button.foreground
            }
            LabelText {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.setting("showTemperature", true) && root.current !== null
                text: root.current ? Math.round(root.current.temp) + "°" : ""
                color: button.foreground
            }
            LabelText {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.setting("showWind", true) && root.current !== null
                text: root.current ? (root.current.wind ? root.arrow(root.current.direction) + " " : "") + root.fmt(root.current.wind) + " m/s" : ""
                color: button.foreground
            }
            Badge { anchors.verticalCenter: parent.verticalCenter }
        }
    }
    PopupCard {
        id: card
        anchorItem: root
        bar: root.bar
        owner: root
        open: root.opened
        contentWidth: card.fittedContentWidth(Style.space(536))
        contentHeight: card.fittedContentHeight(col.implicitHeight)
        Column {
            id: col
            width: parent.width
            spacing: Style.space(8)
            Row {
                width: parent.width
                LabelText {
                    width: parent.width * 0.58
                    font.pixelSize: Style.font.subtitle
                    font.bold: true
                    elide: Text.ElideRight
                    text: root.report.invalidLocation ? trn.t("invalid") : (root.report.name || "Yr") + "  ·  " + (root.current ? root.fmt(root.current.temp) + "°C" : "Yr")
                }
                LabelText {
                    text: root.current ? root.from(root.current.direction) + "  " + root.fmt(root.current.wind) + " m/s" : trn.t("weather")
                }
            }
            LabelText {
                width: parent.width
                elide: Text.ElideRight
                visible: !!root.report.region
                text: "Varsom · " + (root.report.region || "")
                font.pixelSize: Style.space(12)
            }
            Row {
                width: parent.width
                opacity: 0.75
                LabelText { width: parent.width * 0.22; text: "Yr" }
                LabelText { width: parent.width * 0.26; text: trn.t("range") }
                LabelText { width: parent.width * 0.27; text: trn.t("wind") }
                LabelText { text: trn.t("risk") }
            }
            Repeater {
                model: root.days
                Rectangle {
                    id: line
                    required property var modelData
                    required property int index
                    width: col.width
                    height: Style.space(26)
                    radius: Style.space(5)
                    color: Qt.alpha(Commons.Color.popups.text, root.selectedDay === index ? 0.14 : hover.hovered ? 0.08 : 0)
                    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { root.selectedDay = line.index; root.detailTab = 0 } }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        LabelText { width: parent.width * 0.15; leftPadding: 4; text: line.index ? root.dateLabel(line.modelData.date) : trn.t("today"); font.bold: root.selectedDay === line.index }
                        LabelText { width: parent.width * 0.07; text: line.modelData.code ? root.icon(line.modelData.code) : "–"; font.pixelSize: Style.font.icon }
                        LabelText { width: parent.width * 0.26; text: line.modelData.code ? Math.round(line.modelData.low) + "° / " + Math.round(line.modelData.high) + "°" : "–" }
                        LabelText { width: parent.width * 0.27; text: line.modelData.code ? root.fmt(line.modelData.wind) + " m/s " + root.from(line.modelData.direction) : "–" }
                        Badge { rating: line.modelData.level || 0 }
                        LabelText {
                            leftPadding: Style.space(6)
                            font.pixelSize: Style.space(12)
                            text: line.modelData.trend ? trn.t("trend") : line.modelData.unrated ? trn.t("unrated") : trn.t("d" + (line.modelData.level || 0))
                        }
                    }
                }
            }
            Rectangle { width: parent.width; height: 1; color: Commons.Color.popups.text; opacity: 0.16 }
            Item {
                width: parent.width
                height: Style.space(32)
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(4)
                    Repeater {
                        model: [trn.t("bulletin"), trn.t("depth"), trn.t("freshSnow")]
                        Rectangle {
                            required property int index
                            required property string modelData
                            readonly property bool selected: root.detailTab === index
                            height: Style.space(30)
                            width: title.implicitWidth + Style.space(24)
                            radius: Style.space(7)
                            color: Qt.alpha(Commons.Color.accent, selected ? 0.16 : tabHover.hovered ? 0.08 : 0)
                            HoverHandler { id: tabHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: root.detailTab = index }
                            LabelText {
                                id: title
                                anchors.centerIn: parent
                                text: parent.modelData
                                font.family: "Adwaita Sans"
                                font.weight: Font.DemiBold
                                font.pixelSize: Style.space(14)
                                color: parent.selected ? Commons.Color.accent : Commons.Color.popups.text
                            }
                        }
                    }
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(4)
                    PanelActionButton {
                        fontSize: Style.space(19)
                        size: Style.space(31)
                        iconText: "󰅁"
                        tooltipText: trn.t("previous")
                        enabled: root.snowView ? root.daysAgo < 6 : root.selectedDay > 0
                        onClicked: if (root.snowView) root.daysAgo++; else root.selectedDay--
                    }
                    LabelText {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Style.space(126)
                        horizontalAlignment: Text.AlignHCenter
                        font.family: "Adwaita Sans"
                        font.pixelSize: Style.space(14)
                        font.weight: Font.Medium
                        text: {
                            let iso = root.snowView ? root.snowMap.day : root.chosen.date
                            if (!iso && root.snowView && root.days.length) {
                                const target = new Date(root.days[0].date + "T12:00:00Z")
                                target.setUTCDate(target.getUTCDate() - root.daysAgo)
                                iso = target.toISOString().slice(0,10)
                            }
                            return iso ? new Date(iso + "T12:00:00").toLocaleDateString(Qt.locale(Commons.I18n.formatLocale), "ddd, d MMM yyyy") : "–"
                        }
                    }
                    PanelActionButton {
                        fontSize: Style.space(19)
                        size: Style.space(31)
                        iconText: "󰅂"
                        tooltipText: trn.t("next")
                        enabled: root.snowView ? root.daysAgo > 0 : root.selectedDay + 1 < root.days.length
                        onClicked: if (root.snowView) root.daysAgo--; else root.selectedDay++
                    }
                }
            }
            Column {
                visible: root.snowView
                width: parent.width
                spacing: Style.space(7)
                Item {
                    width: parent.width
                    height: Style.space(18)
                    LabelText {
                        text: "Tromsø  ·  " + (root.detailTab === 2 ? trn.t("accumulation") : trn.t("estimated"))
                        font.family: "Adwaita Sans"
                        font.pixelSize: Style.space(13)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    LabelText {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        color: Commons.Color.accent
                        text: root.daysAgo ? trn.t("today") + "  ›" : root.detailTab === 2 ? trn.t("prediction") : trn.t("today")
                        font.family: "Adwaita Sans"
                        font.pixelSize: Style.space(13)
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.daysAgo = 0 }
                    }
                }
                Rectangle {
                    id: mapFrame
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: Math.min(parent.width / 1.5, Math.max(Style.space(100), card.availableCardHeight - Style.space(530)))
                    width: height * 1.5
                    color: Qt.alpha(Commons.Color.accent, 0.06)
                    radius: Style.space(6)
                    readonly property bool ready: terrain.status === Image.Ready && depthImage.status === Image.Ready
                    Image {
                        id: terrain
                        anchors.fill: parent
                        source: root.snowMap.terrain || ""
                        visible: mapFrame.ready
                        asynchronous: true
                        cache: false
                        mipmap: true
                    }
                    Image {
                        id: depthImage
                        anchors.fill: parent
                        source: root.snowMap.depth || ""
                        visible: mapFrame.ready
                        asynchronous: true
                        cache: false
                        opacity: mapPress.pressed ? 0 : 0.69
                        smooth: false
                    }
                    TapHandler { id: mapPress }
                    LabelText {
                        anchors.centerIn: parent
                        visible: !mapFrame.ready
                        text: mapQuery.running || terrain.status === Image.Loading || depthImage.status === Image.Loading
                            ? trn.t("loading") : trn.t("mapError")
                        font.family: "Adwaita Sans"
                        TapHandler { onTapped: root.loadMap() }
                    }
                }
                Row {
                    width: parent.width
                    Repeater {
                        model: root.detailTab === 2
                            ? ["#ccf57a","#e5e5e5","#d9ffff","#b3ffff","#80ebff","#40ccff","#0099ff","#0019ff","#1d0098"]
                            : ["#ccf57a","#d9ffff","#b3ffff","#80ebff","#40ccff","#0099ff","#0019ff","#1d0098"]
                        Column {
                            required property int index
                            required property string modelData
                            width: parent.width / (root.detailTab === 2 ? 9 : 8)
                            spacing: Style.space(3)
                            Rectangle {
                                width: parent.width - 1
                                height: Style.space(6)
                                color: parent.modelData
                            }
                            LabelText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                font.family: "Adwaita Sans"
                                font.pixelSize: Style.space(11)
                                text: root.detailTab === 2
                                    ? [trn.t("bare"),trn.t("none"),trn.t("possible"),"<5","5–10","10–25","25–50","50–75",">75"][parent.index]
                                    : [trn.t("bare"),"<25","25–50","50–100","100–150","150–200","200–400",">400"][parent.index]
                            }
                        }
                    }
                }
                LabelText {
                    width: parent.width
                    font.family: "Adwaita Sans"
                    font.pixelSize: Style.space(12)
                    opacity: 0.8
                    text: "NVE / seNorge  ·  © Kartverket   ·   " + trn.t("holdMap")
                }
            }
            LabelText {
                font.bold: true
                visible: !root.snowView
                text: (root.chosen.trend ? trn.t("trend") : trn.t("danger")) + "  " + (root.chosen.level ? root.chosen.level + " · " + trn.t("d" + root.chosen.level) : "–")
            }
            Flickable {
                id: body
                visible: !root.snowView
                width: parent.width
                height: Math.min(contentHeight, Style.space(350), Math.max(Style.space(60), card.availableCardHeight - Style.space(465)))
                contentHeight: details.implicitHeight
                contentWidth: width
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: details
                    width: body.width - Style.space(10)
                    spacing: Style.space(8)
                    Repeater {
                        model: root.chosen.winds || []
                        Row {
                            required property string modelData
                            spacing: Style.space(7)
                            LabelText { text: trn.t("mountain"); opacity: 0.8; font.pixelSize: Style.space(12) }
                            LabelText { text: trn.t("up") + " " + parent.modelData; font.bold: true }
                            Canvas {
                                width: Style.space(94)
                                height: Style.space(22)
                                property color accent: Commons.Color.accent
                                onAccentChanged: requestPaint()
                                onPaint: {
                                    const c = getContext("2d")
                                    c.reset()
                                    c.scale(width / 94, height / 22)
                                    c.fillStyle = Qt.alpha(accent,0.3)
                                    c.beginPath()
                                    c.moveTo(19,21); c.lineTo(47,6); c.lineTo(75,21); c.fill()
                                    c.fillStyle = accent
                                    c.beginPath()
                                    c.moveTo(47,6); c.lineTo(75,21); c.lineTo(47,21); c.fill()
                                    c.lineWidth = 1.6
                                    c.strokeStyle = accent
                                    c.beginPath()
                                    c.moveTo(1,14); c.bezierCurveTo(27,14,32,1,47,1)
                                    c.bezierCurveTo(62,1,68,14,91,14)
                                    c.lineTo(84,9); c.moveTo(91,14); c.lineTo(84,19)
                                    c.stroke()
                                }
                            }
                            LabelText { text: trn.t("down") + " " + root.dirs[(root.dirs.indexOf(parent.modelData) + 4) % 8]; font.bold: true }
                        }
                    }
                    Repeater {
                        model: root.chosen.problems || []
                        Row {
                            id: problem
                            required property var modelData
                            width: details.width
                            spacing: Style.space(10)
                            Canvas {
                                id: figure
                                width: Style.space(204)
                                height: Style.space(100)
                                property var dataRow: problem.modelData
                                property color ink: Commons.Color.popups.text
                                property color highlight: Commons.Color.accent
                                onDataRowChanged: requestPaint()
                                onInkChanged: requestPaint()
                                onHighlightChanged: requestPaint()
                                onPaint: {
                                    const c = getContext("2d")
                                    c.reset()
                                    c.scale(width / 204, height / 100)
                                    const p = dataRow
                                    if (!p) return
                                    c.font = "bold 11px sans-serif"
                                    c.textAlign = "center"
                                    c.textBaseline = "middle"
                                    for (let i = 0; i < 8; i++) {
                                        const a = (i - 2) * Math.PI / 4
                                        c.beginPath()
                                        c.moveTo(50,50)
                                        c.arc(50,50,32,a-Math.PI/8+0.023,a+Math.PI/8-0.023)
                                        c.closePath()
                                        c.fillStyle = p.mask[i] === "1" ? highlight : Qt.alpha(ink,0.14)
                                        c.fill()
                                        c.fillStyle = ink
                                        c.fillText(root.dirs[i],50+43*Math.cos(a),50+43*Math.sin(a))
                                    }
                                    c.save()
                                    c.beginPath()
                                    c.moveTo(106,84)
                                    c.lineTo(152,12)
                                    c.lineTo(201,84)
                                    c.closePath()
                                    c.clip()
                                    c.fillStyle = Qt.alpha(ink,0.14)
                                    c.fillRect(105,10,98,76)
                                    c.fillStyle = highlight
                                    if (p.band === 1) c.fillRect(105,10,98,43)
                                    if (p.band === 2) c.fillRect(105,53,98,33)
                                    if (p.band === 3) { c.fillRect(105,10,98,30); c.fillRect(105,64,98,22) }
                                    if (p.band === 4) c.fillRect(105,40,98,24)
                                    c.restore()
                                    c.strokeStyle = ink
                                    c.lineWidth = 1
                                    for (const y of (p.band > 2 ? [40,64] : p.band ? [53] : [])) {
                                        c.beginPath()
                                        c.moveTo(111,y)
                                        c.lineTo(194,y)
                                        c.stroke()
                                    }
                                }
                            }
                            Column {
                                width: parent.width - figure.width - parent.spacing
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: Style.space(4)
                                LabelText {
                                    width: parent.width
                                    text: problem.modelData.name
                                    wrapMode: Text.Wrap
                                    font.bold: true
                                }
                                LabelText {
                                    width: parent.width
                                    wrapMode: Text.Wrap
                                    font.pixelSize: Style.space(12)
                                    text: {
                                        const mask = problem.modelData.mask
                                        const names = root.dirs.filter((v,i) => mask[i] === "1")
                                        return trn.t("exposed") + " · " + (names.length === 8 ? trn.t("all") : names.join(", ") || trn.t("unknown"))
                                    }
                                }
                                LabelText {
                                    text: {
                                        const p = problem.modelData
                                        if (p.band === 1 || p.band === 2) return trn.t(p.band === 1 ? "above" : "below").arg(p.top)
                                        if (p.band > 2) return trn.t(p.band === 3 ? "outside" : "between").arg(p.bottom).arg(p.top)
                                        return trn.t("unknown")
                                    }
                                    color: Commons.Color.accent
                                    font.bold: true
                                }
                            }
                        }
                    }
                    LabelText {
                        visible: !!root.chosen.level && !(root.chosen.problems || []).length
                        text: trn.t("noTerrain")
                        opacity: 0.7
                    }
                    LabelText {
                        id: bulletin
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: root.chosen.summary || (root.chosen.unrated ? trn.t("noRating") : root.chosen.level ? trn.t("noText") : trn.t("missing"))
                    }
                }
                Rectangle {
                    visible: body.contentHeight > body.height
                    width: 3
                    height: body.visibleArea.heightRatio * body.height
                    x: body.width - width
                    y: body.contentY + body.visibleArea.yPosition * body.height
                    color: Commons.Color.popups.text
                    opacity: 0.55
                }
            }
            LabelText {
                visible: !root.snowView
                text: "MET Norway / Yr  ·  NVE" + (root.report.checked ? "  ·  " + trn.t("updated").arg(root.report.checked) : "")
                font.pixelSize: Style.space(11)
                opacity: 0.8
            }
            Row {
                spacing: Style.space(8)
                Button { bordered: true; text: "Varsom ↗"; onClicked: Qt.openUrlExternally("https://www.varsom.no/snoskred/varsling/" + (root.report.region ? "varsel/" + encodeURIComponent(root.report.region) + "/" + (root.chosen.date || "") : "")) }
                Button { bordered: true; text: "Regobs ↗"; onClicked: Qt.openUrlExternally("https://regobs.no/") }
                Button { bordered: true; text: "Yr ↗"; onClicked: Qt.openUrlExternally("https://www.yr.no/en/" + (root.report.point ? "forecast/daily-table/" + root.report.point : "")) }
                Button { text: (root.snowView ? mapQuery.running : query.running) ? "…" : trn.t("refresh"); onClicked: root.snowView ? root.loadMap(true) : root.refresh() }
            }
        }
    }
}
