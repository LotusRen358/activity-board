@echo off
chcp 65001 >nul
cd /d "%~dp0"
where python >nul 2>nul || (echo Python が見つかりません。https://www.python.org/downloads/ から入れて、もう一度実行してください。 & pause & exit /b 1)
python make_voice.py
echo.
echo voice.zip ができました。Claude に添付してください。
pause
