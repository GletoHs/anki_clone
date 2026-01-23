import os
import sys
from pathlib import Path

from PySide6.QtCore import QObject, Slot, QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine

from core.repo import Repo


class Api(QObject):
    def __init__(self):
        super().__init__()
        self.repo = Repo()

    @Slot(result=list)
    def deckOverview(self):
        rows = self.repo.deck_overview()
        return [{
            "id": r["id"],
            "name": r["name"],
            "group": r["group_path"],
            "due": int(r["due_count"]),
            "new": int(r["new_count"]),
        } for r in rows]

    @Slot(result=list)
    def listGroups(self):
        rows = self.repo.list_groups()
        return [r["group_path"] for r in rows]

    @Slot(str, str)
    def createDeck(self, name, group_path):
        self.repo.create_deck(name, group_path)

    @Slot(int, str)
    def renameDeck(self, deck_id, new_name):
        self.repo.rename_deck(deck_id, new_name)

    @Slot(int, str)
    def setDeckGroup(self, deck_id, group_path):
        self.repo.set_deck_group(deck_id, group_path)

    @Slot(int)
    def deleteDeck(self, deck_id):
        self.repo.delete_deck(deck_id)

    @Slot(int, str, str, result=list)
    def listCards(self, deck_id, query, tag):
        rows = self.repo.list_cards(deck_id, query=query, tag=tag)
        return [{"id": r["id"], "front": r["front"], "back": r["back"], "tags": r["tags"]} for r in rows]

    @Slot(int, str, str, str)
    def createCard(self, deck_id, front, back, tags):
        self.repo.create_card(deck_id, front, back, tags)

    @Slot(int, str, str, str)
    def updateCard(self, card_id, front, back, tags):
        self.repo.update_card(card_id, front, back, tags)

    @Slot(int)
    def deleteCard(self, card_id):
        self.repo.delete_card(card_id)

    @Slot(int, result=str)
    def exportDeckCsv(self, deck_id):
        return self.repo.export_deck_csv(deck_id)

    @Slot(int, str, result=int)
    def importDeckCsv(self, deck_id, csv_text):
        return self.repo.import_deck_csv(deck_id, csv_text)

    @Slot(int, str, result=list)
    def getStudyQueue(self, deck_id, mode):
        mode = (mode or "due").strip().lower()
        queue = []
        if mode == "new":
            queue = self.repo.new_cards(deck_id, limit=50)
        elif mode == "both":
            queue = list(self.repo.due_cards(deck_id)) + list(self.repo.new_cards(deck_id, limit=50))
        else:
            queue = self.repo.due_cards(deck_id)

        return [{"id": r["id"], "front": r["front"], "back": r["back"], "tags": r["tags"]} for r in queue]

    @Slot(int, int)
    def answerCard(self, card_id, rating):
        self.repo.apply_review(card_id, rating)

    @Slot(result=int)
    def todayReviews(self):
        return self.repo.today_review_count()


def main():
    os.environ["QT_QUICK_CONTROLS_STYLE"] = "Material"

    app = QGuiApplication(sys.argv)
    engine = QQmlApplicationEngine()

    api = Api()
    engine.rootContext().setContextProperty("Api", api)

    qml_path = Path(__file__).parent / "ui" / "main.qml"
    engine.load(QUrl.fromLocalFile(str(qml_path)))

    if not engine.rootObjects():
        raise RuntimeError("Failed to load QML")

    sys.exit(app.exec())


if __name__ == "__main__":
    main()

