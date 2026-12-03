# Windows development

Prerequisites: Git, Python 3.12 or newer, Flutter stable SDK, Docker Desktop for future DB, Visual Studio with Desktop development with C++ for Windows builds, Android tooling for Android builds. Browser support starts with Chrome. iOS/macOS builds require macOS; Linux builds need Linux.

## API
From repo root:
```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r backend/requirements-dev.txt
cd backend
..\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

## Flutter
From repo root:
```powershell
./scripts/bootstrap-flutter.ps1
cd apps/ordix_client
flutter pub get
flutter run -d windows
# Or run in Chrome with the fixed local CORS origin:
flutter run -d chrome --web-hostname localhost --web-port 7357
```
Bootstrap generates missing Android/Windows/Web native runner files without replacing authored source. Review and commit generated runners and app pubspec.lock after validation. For Android emulator use --dart-define=ORDIX_API_URL=http://10.0.2.2:8000 and bind API to a suitable interface for local testing; physical devices need a reachable development host. Do not expose the development API publicly.

## Quality gate
From root: `./scripts/check.ps1`. Run on each changed slice before merge. The script runs Python tests and Flutter format/analyze/test for both packages; manual window resize and real API connectivity remain required. There are no GitHub Actions. Dependency constraints are provisional until local compatibility verification and lockfiles.

Do not copy real documents or secrets into this repo. Local development fixtures must be synthetic.
