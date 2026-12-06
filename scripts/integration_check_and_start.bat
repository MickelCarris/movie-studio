@echo off
REM Integration branch: run only the merged features' tests, then start backend + app.
REM Output goes to reports\integration_check.log so Claude can read it.
cd /d D:\movie_studio
set LOG=D:\movie_studio\reports\integration_check.log
echo === %date% %time% branch: > "%LOG%"
git branch --show-current >> "%LOG%" 2>&1
git log --oneline -1 >> "%LOG%" 2>&1

echo [1/4] Backend tests (brain, music pack, still motion, kaggle auto, main)...
echo === BACKEND TESTS >> "%LOG%"
python -m unittest backend.test_brain backend.test_music_pack backend.test_still_motion backend.test_kaggle_auto backend.test_main >> "%LOG%" 2>&1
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
