
@echo off

set "APP_DIR=%LOCALAPPDATA%\InventorySystem"
set "VENV_PY=%APP_DIR%\venv\Scripts\python.exe"
set "INVENTORY_HOME=%APP_DIR%"

if "%~1"=="--version" (
    CALL :version
    exit /b 0
)

if "%~1"=="-v" (
    CALL :version
    exit /b 0
)

if "%~1"=="--help" (
    CALL :help
    exit /b 0
)

if "%~1"=="-h" (
    CALL :help
    exit /b 0
)

if "%~1"=="update" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%APP_DIR%\repo\scripts\update.ps1"
    exit /b %ERRORLEVEL%
)

if "%~1"=="uninstall" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%APP_DIR%\repo\scripts\uninstall.ps1"
    exit /b 0
)

if not exist "%APP_DIR%\.env" (
    echo Error: Database configuration file not found.
    echo Expected: %APP_DIR%\.env
    exit /b 1
)

cd /d "%APP_DIR%\repo\src"

CALL :run_app %*
set "STATUS=%ERRORLEVEL%"

if "%STATUS%"=="42" (
    echo Server requested an update, updating now...
    powershell -NoProfile -ExecutionPolicy Bypass -File "%APP_DIR%\repo\scripts\update.ps1"

    cd /d "%APP_DIR%\repo\src"

    CALL :run_app %*
    exit /b %ERRORLEVEL%
)

exit /b %STATUS%


:run_app
"%VENV_PY%" -c "import os,runpy,sys; from dotenv import load_dotenv; load_dotenv(os.path.join(os.environ['INVENTORY_HOME'],'.env')); sys.argv=['main.py']+sys.argv[1:]; runpy.run_path('main.py',run_name='__main__')" %*
exit /b %ERRORLEVEL%


:version
git -C "%APP_DIR%\repo" describe --tags --always
exit /b


:help
echo Usage: InventorySystem [options]
echo Options:
echo   -h, --help     Display this help message
echo   -v, --version  Display the current version
echo   update         Update the application to the latest version
echo   uninstall      Remove the application and launcher
exit /b
