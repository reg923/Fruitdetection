@echo off
title FruitScan - Fruit Recognition AI System
cd /d "%~dp0"
set OPENBLAS_NUM_THREADS=1
set OMP_NUM_THREADS=1
set MKL_NUM_THREADS=1
set VECLIB_MAXIMUM_THREADS=1
set NUMEXPR_NUM_THREADS=1

echo ==============================================================
echo  FRUITSCAN - FRUIT RECOGNITION AI SYSTEM
echo  Target Fruits: Watermelon, Dragon Fruit, Kiwi, Orange
echo  Models: EfficientNet-B0, ResNet50, MobileNetV3
echo ==============================================================
echo.

netstat -ano | findstr :8000 | findstr LISTENING >nul
if %errorlevel% equ 0 (
    echo [INFO] FruitScan server is already active on http://localhost:8000!
    echo Opening FruitScan in your default browser...
    start http://localhost:8000
    goto end
)

echo Starting FruitScan AI Server on http://localhost:8000...
echo Initializing PyTorch models and Web UI...
start "" cmd /c "timeout /t 2 /nobreak >nul && start http://localhost:8000"
python -m uvicorn backend.server:app --host 0.0.0.0 --port 8000

:end
echo.
echo Press any key to exit this window...
pause >nul
