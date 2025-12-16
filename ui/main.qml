import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    width: 1000
    height: 650
    visible: true
    title: "GletoCards"

    Material.theme: Material.Dark
    Material.accent: Material.Cyan

    property string view: "decks"

    property var deckRows: []
    property var deckEntries: []
    property string currentGroup: ""

    property var currentDeck: null

    property var cards: []
    property string cardQuery: ""
    property string cardTag: ""

    property var reviewDeck: null
    property var reviewQueue: []
    property int reviewIndex: 0
    property bool revealed: false
    property string studyMode: "due"

    property var pendingDeleteDeck: null
    property var pendingDeleteCard: null
    property var pendingEditCard: null

    function normPath(p) {
        var s = (p || "").trim()
        s = s.replace(/^\/+/, "").replace(/\/+$/, "")
        return s
    }

    function joinPath(a, b) {
        a = normPath(a)
        b = normPath(b)
        if (a === "") return b
        if (b === "") return a
        return a + "/" + b
    }

    function parentPath(p) {
        p = normPath(p)
        var i = p.lastIndexOf("/")
        if (i < 0) return ""
        return p.slice(0, i)
    }

    function startsWithPath(path, prefix) {
        path = normPath(path)
        prefix = normPath(prefix)
        if (prefix === "") return true
        return path === prefix || path.indexOf(prefix + "/") === 0
    }

    function rebuildDeckEntries() {
        var prefix = normPath(currentGroup)

        var folderMap = {}
        for (var i = 0; i < deckRows.length; i++) {
            var d = deckRows[i]
            var g = normPath(d.group)
            if (!startsWithPath(g, prefix)) continue

            var rest = (prefix === "") ? g : (g === prefix ? "" : g.slice(prefix.length + 1))
            if (rest === "") continue

            var seg = rest.split("/")[0]
            var childPath = joinPath(prefix, seg)

            if (!folderMap[childPath]) {
                folderMap[childPath] = { kind: "folder", name: seg, path: childPath, due: 0, newCount: 0 }
            }
            folderMap[childPath].due += d.due
            folderMap[childPath].newCount += d.new
        }

        var folders = []
        for (var k in folderMap) folders.push(folderMap[k])
        folders.sort((a, b) => a.name.localeCompare(b.name))

        var decksHere = []
        for (var j = 0; j < deckRows.length; j++) {
            var dd = deckRows[j]
            var gg = normPath(dd.group)
            if (gg === prefix) {
                decksHere.push({
                    kind: "deck",
                    id: dd.id,
                    name: dd.name,
                    group: gg,
                    due: dd.due,
                    newCount: dd.new
                })
            }
        }
        decksHere.sort((a, b) => a.name.localeCompare(b.name))

        deckEntries = folders.concat(decksHere)
    }

    function refreshDecks() {
        deckRows = Api.deckOverview()
        rebuildDeckEntries()
    }

    function refreshCards() {
        cards = Api.listCards(currentDeck.id, cardQuery, cardTag)
    }

    function openDeck(deck) {
        currentDeck = deck
        cardQuery = ""
        cardTag = ""
        refreshCards()
        view = "cards"
    }

    function startReviewFor(deck) {
        reviewDeck = deck
        reviewQueue = Api.getStudyQueue(deck.id, studyMode)
        reviewIndex = 0
        revealed = false
        view = "review"
    }

    function currentReviewCard() {
        if (reviewQueue.length === 0) return null
        if (reviewIndex < 0 || reviewIndex >= reviewQueue.length) return null
        return reviewQueue[reviewIndex]
    }

    function answer(rating) {
        var card = currentReviewCard()
        if (card === null) return

        Api.answerCard(card.id, rating)

        reviewQueue.splice(reviewIndex, 1)
        if (rating === 0) reviewQueue.push(card)
        reviewQueue = reviewQueue.slice()

        if (reviewIndex >= reviewQueue.length) reviewIndex = 0
        revealed = false
    }

    Component.onCompleted: refreshDecks()

    Dialog {
        id: confirmDeleteDeck
        modal: true
        title: "Delete deck?"
        width: 420
        standardButtons: Dialog.Cancel | Dialog.Ok

        onAccepted: {
            Api.deleteDeck(pendingDeleteDeck.id)
            pendingDeleteDeck = null
            refreshDecks()
        }
        onRejected: pendingDeleteDeck = null

        contentItem: Item {
            implicitHeight: msgDeck.implicitHeight + 24
            Label {
                id: msgDeck
                anchors.fill: parent
                anchors.margins: 12
                text: pendingDeleteDeck ? ("Delete \"" + pendingDeleteDeck.name + "\" and all its cards?") : ""
                wrapMode: Text.WordWrap
            }
        }
    }

    Dialog {
        id: confirmDeleteCard
        modal: true
        title: "Delete card?"
        width: 420
        standardButtons: Dialog.Cancel | Dialog.Ok

        onAccepted: {
            Api.deleteCard(pendingDeleteCard.id)
            pendingDeleteCard = null
            refreshCards()
            refreshDecks()
        }
        onRejected: pendingDeleteCard = null

        contentItem: Item {
            implicitHeight: msgCard.implicitHeight + 24
            Label {
                id: msgCard
                anchors.fill: parent
                anchors.margins: 12
                text: pendingDeleteCard ? ("Delete card: \"" + pendingDeleteCard.front + "\" ?") : ""
                wrapMode: Text.WordWrap
            }
        }
    }

    Dialog {
        id: editCardDialog
        modal: true
        title: "Edit card"
        width: 560
        standardButtons: Dialog.Cancel | Dialog.Ok

        property string editedFront: ""
        property string editedBack: ""
        property string editedTags: ""

        onAccepted: {
            Api.updateCard(pendingEditCard.id, editedFront, editedBack, editedTags)
            pendingEditCard = null
            refreshCards()
            refreshDecks()
        }
        onRejected: pendingEditCard = null

        contentItem: ColumnLayout {
            spacing: 10
            anchors.margins: 12

            TextField {
                Layout.fillWidth: true
                placeholderText: "Front"
                text: editCardDialog.editedFront
                selectByMouse: true
                onTextChanged: editCardDialog.editedFront = text
            }
            TextField {
                Layout.fillWidth: true
                placeholderText: "Back"
                text: editCardDialog.editedBack
                selectByMouse: true
                onTextChanged: editCardDialog.editedBack = text
            }
            TextField {
                Layout.fillWidth: true
                placeholderText: "Tags (comma-separated, e.g. jlpt,n5)"
                text: editCardDialog.editedTags
                selectByMouse: true
                onTextChanged: editCardDialog.editedTags = text
            }
        }
    }

    Dialog {
        id: csvDialog
        modal: true
        title: "Import / Export CSV"
        width: 800
        standardButtons: Dialog.Close

        property string csvText: ""

        contentItem: ColumnLayout {
            spacing: 10
            anchors.margins: 12

            Label { text: "CSV format: front, back, tags"; opacity: 0.8 }

            TextArea {
                id: csvArea
                Layout.fillWidth: true
                Layout.fillHeight: true
                wrapMode: TextArea.Wrap
                text: csvDialog.csvText
                onTextChanged: csvDialog.csvText = text
            }

            RowLayout {
                Button {
                    text: "Export current deck"
                    onClicked: csvDialog.csvText = Api.exportDeckCsv(currentDeck.id)
                }
                Button {
                    text: "Import into current deck"
                    onClicked: {
                        Api.importDeckCsv(currentDeck.id, csvDialog.csvText)
                        refreshCards()
                        refreshDecks()
                    }
                }
            }
        }
    }

    StackLayout {
        anchors.fill: parent
        currentIndex: view === "decks" ? 0 : (view === "cards" ? 1 : 2)

        ColumnLayout {
            anchors.margins: 20
            spacing: 12

            RowLayout {
                TextField {
                    id: deckGroup
                    placeholderText: "Group path"
                    Layout.fillWidth: true
                    text: normPath(currentGroup)
                    onEditingFinished: {
                        currentGroup = normPath(text)
                        rebuildDeckEntries()
                    }
                }
                TextField {
                    id: deckName
                    placeholderText: "New deck name"
                    Layout.fillWidth: true
                }
                Button {
                    text: "Add"
                    onClicked: {
                        var g = normPath(deckGroup.text)
                        Api.createDeck(deckName.text, g)
                        deckName.text = ""
                        refreshDecks()
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Button {
                    text: "Up"
                    enabled: normPath(currentGroup) !== ""
                    onClicked: {
                        currentGroup = parentPath(currentGroup)
                        deckGroup.text = normPath(currentGroup)
                        rebuildDeckEntries()
                    }
                }

                Label {
                    Layout.fillWidth: true
                    text: normPath(currentGroup) === "" ? "Root" : normPath(currentGroup)
                    opacity: 0.8
                    elide: Text.ElideRight
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Label { text: "Group / Folder"; opacity: 0.6; Layout.preferredWidth: 260 }
                Label { text: "Deck"; opacity: 0.6; Layout.fillWidth: true }
                Item { Layout.preferredWidth: 120 }
                Item { Layout.preferredWidth: 300 }
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: deckEntries
                clip: true

                delegate: Rectangle {
                    height: 64
                    width: ListView.view.width
                    radius: 12
                    color: "#161A1D"
                    border.color: "#2A3138"

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 12

                        TextField {
                            Layout.preferredWidth: 260
                            Layout.alignment: Qt.AlignVCenter
                            text: modelData.kind === "folder" ? modelData.name : normPath(modelData.group)
                            readOnly: modelData.kind === "folder"
                            selectByMouse: true
                            color: "white"
                            placeholderText: ""
                            font.pixelSize: 16
                            verticalAlignment: Text.AlignVCenter
                            leftPadding: 0; rightPadding: 0; topPadding: 0; bottomPadding: 0
                            background: Rectangle { color: "transparent"; border.width: 0 }

                            onEditingFinished: {
                                if (modelData.kind !== "deck") return
                                var g = normPath(text)
                                if (g !== normPath(modelData.group)) {
                                    Api.setDeckGroup(modelData.id, g)
                                    refreshDecks()
                                } else {
                                    text = normPath(modelData.group)
                                }
                            }
                        }

                        TextField {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            text: modelData.kind === "folder" ? "" : modelData.name
                            readOnly: modelData.kind === "folder"
                            selectByMouse: true
                            color: "white"
                            placeholderText: ""
                            font.pixelSize: 16
                            verticalAlignment: Text.AlignVCenter
                            leftPadding: 0; rightPadding: 0; topPadding: 0; bottomPadding: 0
                            background: Rectangle { color: "transparent"; border.width: 0 }

                            onEditingFinished: {
                                if (modelData.kind !== "deck") return
                                var v = text.trim()
                                if (v !== "" && v !== modelData.name) {
                                    Api.renameDeck(modelData.id, v)
                                    refreshDecks()
                                } else {
                                    text = modelData.name
                                }
                            }
                        }

                        Label { text: "Due " + modelData.due; opacity: 0.85 }
                        Label { text: "New " + modelData.newCount; opacity: 0.85 }

                        Button {
                            text: modelData.kind === "folder" ? "Enter" : "Open"
                            onClicked: {
                                if (modelData.kind === "folder") {
                                    currentGroup = modelData.path
                                    deckGroup.text = normPath(currentGroup)
                                    rebuildDeckEntries()
                                } else {
                                    openDeck(modelData)
                                }
                            }
                        }

                        Button {
                            visible: modelData.kind === "deck"
                            text: "Study"
                            onClicked: startReviewFor(modelData)
                        }

                        Button {
                            visible: modelData.kind === "deck"
                            text: "Delete"
                            onClicked: {
                                pendingDeleteDeck = modelData
                                confirmDeleteDeck.open()
                            }
                        }
                    }
                }
            }
        }

        ColumnLayout {
            anchors.margins: 20
            spacing: 12
            
           RowLayout {
		     Layout.fillWidth: true

        		Button {
	     		      text: "< Back"
		           onClicked: {
                		view = "decks"
                		currentDeck = null
                		refreshDecks()
            	}
        	}

        Item { Layout.fillWidth: true }
    }

            RowLayout {
                TextField {
                    id: frontText                    
                    placeholderText: "Front"
                    Layout.fillWidth: true
                }
                TextField {
                    id: backText
                    placeholderText: "Back"
                    Layout.fillWidth: true
                }
                TextField {
                    id: tagsText
                    placeholderText: "Tags (comma-separated)"
                    Layout.fillWidth: true
                }
                Button {
                    text: "Add"
                    onClicked: {
                        Api.createCard(currentDeck.id, frontText.text, backText.text, tagsText.text)
                        frontText.text = ""
                        backText.text = ""
                        tagsText.text = ""
                        refreshCards()
                        refreshDecks()
                    }
                }
            }

            RowLayout {
                TextField {
                    Layout.fillWidth: true
                    placeholderText: "Search (front/back/tags)"
                    text: cardQuery
                    onTextChanged: { cardQuery = text; refreshCards() }
                }
                TextField {
                    Layout.preferredWidth: 220
                    placeholderText: "Filter tag (exact)"
                    text: cardTag
                    onTextChanged: { cardTag = text.trim(); refreshCards() }
                }
                Button { text: "CSV"; onClicked: csvDialog.open() }
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: cards
                clip: true

                delegate: Rectangle {
                    height: 86
                    width: ListView.view.width
                    radius: 12
                    color: "#161A1D"
                    border.color: "#2A3138"

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 10

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Label { text: modelData.front; font.pixelSize: 14; elide: Text.ElideRight }
                            Label { text: modelData.back; opacity: 0.7; elide: Text.ElideRight }
                            Label { text: modelData.tags ? ("#" + modelData.tags) : ""; opacity: 0.6; elide: Text.ElideRight }
                        }

                        Button {
                            text: "Edit"
                            onClicked: {
                                pendingEditCard = modelData
                                editCardDialog.editedFront = modelData.front
                                editCardDialog.editedBack = modelData.back
                                editCardDialog.editedTags = modelData.tags
                                editCardDialog.open()
                            }
                        }

                        Button {
                            text: "Delete"
                            onClicked: {
                                pendingDeleteCard = modelData
                                confirmDeleteCard.open()
                            }
                        }
                    }
                }
            }
        }

        ColumnLayout {
            anchors.margins: 20
            spacing: 12

            RowLayout {
                Label { text: "Mode:"; opacity: 0.8 }
                ComboBox {
                    model: ["due", "new", "both"]
                    currentIndex: model.indexOf(studyMode)
                    onActivated: studyMode = model[currentIndex]
                }
                Button {
                    text: "< Back"
                    onClicked: {
                        view = "decks"
                        reviewDeck = null
                        revealed = false
                        refreshDecks()
                    }
                }
                Label {
                    Layout.fillWidth: true
                    text: "Remaining: " + reviewQueue.length
                    horizontalAlignment: Text.AlignRight
                    opacity: 0.8
                }
            }

            Item { Layout.fillHeight: true }

            Rectangle {
                Layout.fillWidth: true
                radius: 16
                color: "#101214"
                border.color: "#2A3138"
                height: 280

                Column {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 10

                    Label {
                        text: {
                            var c = currentReviewCard()
                            if (c === null) return "No cards in queue 🎉"
                            return c.front
                        }
                        font.pixelSize: 22
                        wrapMode: Text.WordWrap
                    }

                    Rectangle {
                        height: 1
                        width: parent.width
                        color: "#2A3138"
                        visible: revealed && currentReviewCard() !== null
                    }

                    Label {
                        visible: revealed && currentReviewCard() !== null
                        text: currentReviewCard() ? currentReviewCard().back : ""
                        opacity: 0.85
                        font.pixelSize: 18
                        wrapMode: Text.WordWrap
                    }

                    Label {
                        visible: currentReviewCard() !== null && currentReviewCard().tags !== ""
                        text: currentReviewCard() ? ("#" + currentReviewCard().tags) : ""
                        opacity: 0.6
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Button {
                    Layout.fillWidth: true
                    text: revealed ? "Hide" : "Reveal"
                    enabled: currentReviewCard() !== null
                    onClicked: revealed = !revealed
                }

                Button { text: "Again"; enabled: revealed && currentReviewCard() !== null; onClicked: answer(0) }
                Button { text: "Hard"; enabled: revealed && currentReviewCard() !== null; onClicked: answer(1) }
                Button { text: "Good"; enabled: revealed && currentReviewCard() !== null; onClicked: answer(2) }
                Button { text: "Easy"; enabled: revealed && currentReviewCard() !== null; onClicked: answer(3) }
            }

            Item { Layout.fillHeight: true }
        }
    }
}



