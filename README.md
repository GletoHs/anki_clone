# Oboeru

Oboeru is a desktop flashcard learning application inspired by Anki.  
It allows users to create their own decks and review them using a spaced-repetition approach.

This project was developed as part of a Programming II course project.

---

## Features

- Create, edit, and delete decks
- Organize decks into folders (groups)
- Add, edit, and delete flashcards (front / back / tags)
- Review cards using a spaced-repetition workflow (Again / Good)
- Search and filter cards by text or tags
- Import cards from CSV
- Persistent storage using SQLite
- Packaged as a standalone Windows executable

---

## Technology Stack

- **Language:** Python  
- **UI:** Qt / QML  
- **Database:** SQLite  
- **Packaging:** PyInstaller  

---

## Running the Application

### Option 1: Run the executable (recommended)

1. Download `Oboeru.exe`
2. Double-click to launch  
   (No Python installation required)

User data is stored automatically in the local application data directory.

---

### Option 2: Run from source

#### Requirements
- Python 3.11+
- Windows

#### Setup
```bash
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt

