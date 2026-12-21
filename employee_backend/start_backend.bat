@echo off
echo Starting ChakoraHub Employee Backend...
cd /d %~dp0
python -m uvicorn main:app --host 0.0.0.0 --port 8040 --reload
pause
