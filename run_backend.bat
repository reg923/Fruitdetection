@echo off
title FruitScan - AI Backend Server
cd /d "%~dp0"
set OPENBLAS_NUM_THREADS=4
set OMP_NUM_THREADS=4
set MKL_NUM_THREADS=4
set VECLIB_MAXIMUM_THREADS=4
set NUMEXPR_NUM_THREADS=4

echo ==============================================================
echo  FRUITSCAN - FASTAPI PYTORCH BACKEND
echo  Models Directory: .\models
echo  Target Fruits: Watermelon, Dragon Fruit, Kiwi, Orange
echo  Architectures: EfficientNet-B0, ResNet50, MobileNetV3
echo ==============================================================
echo.
echo Starting backend server on http://localhost:8000...
python -m uvicorn backend.server:app --host 0.0.0.0 --port 8000
pause
