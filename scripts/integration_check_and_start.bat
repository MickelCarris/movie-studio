@echo off
REM Integration branch: run only the merged features' tests, then start backend + app.
REM Tests MUST run via discover -s backend: the Kaggle mocks patch top-level module names;
REM "backend.test_x" style bypasses them and calls the REAL Kaggle API.
REM Output goes to reports\integration_check.log so Claude can read it.
cd /d D:\movie_studio
set LOG=D:\movie_studio\reports\integration_check.log
echo === %date% %time% branch: > "%LOG%"
git branch --show-current >> "%LOG%" 2>&1
git log --oneline -1 >> "%LOG%" 2>&1

echo [1/4] Backend tests (brain, music pack, still motion, kaggle auto, main)...
echo === BACKEND TESTS >> "%LOG%"
python -m unittest discover -s backend -p "test_brain.py" >> "%LOG%" 2>&1
python -m unittest discover -s backend -p "test_music_pack.py" >> "%LOG%" 2>&1
python -m unittest discover -s backend -p "test_still_motion.py" >> "%LOG%" 2>&1
python -m unittest discover -s backend -p "test_kaggle_auto.py" >> "%LOG%" 2>&1
python -m unittest discover -s backend -p "test_main.py" >> "%LOG%" 2>&1
echo backend exit code %ERRORLEVEL% >> "%LOG%"

echo [2/4] Flutter tests (still motion, make film stage A + slow queue, movie brain)...
echo === FLUTTER TESTS >> "%LOG%"
call flutter pub get >> "%LOG%" 2>&1
call flutter test test/still_motion_test.dart test/make_film_stage_a_test.dart test/make_film_kaggle_slow_test.dart test/movie_brain_orchestrator_test.dart test/movie_brain_adapter_test.dart >> "%LOG%" 2>&1
echo flutter exit code %ERRORLEVEL% >> "%LOG%"

echo [3/4] Starting backend in a new window...
start "MovieStudio backend" cmd /k "cd /d D:\movie_studio\backend && python -m uvicorn main:app --host 127.0.0.1 --port 8000"

echo [4/4] Starting the app in Chrome (port 53173)...
echo === DONE TESTS, app starting >> "%LOG%"
call flutter run -d chrome --web-port 53173
