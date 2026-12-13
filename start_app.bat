@echo off
cd /d "%~dp0app"
start "ChargeGrid server" /min cmd /c ".venv\Scripts\activate && streamlit run app.py --server.headless true"
timeout /t 6 >nul
start chrome --app=http://localhost:8501