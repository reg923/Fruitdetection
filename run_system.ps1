Write-Host "==============================================================" -ForegroundColor Green
Write-Host "FruitScan - Fruit Recognition AI System" -ForegroundColor Cyan
Write-Host "Models Directory: .\models (Inside project folder)" -ForegroundColor Yellow
Write-Host "Target Fruits: Watermelon, Dragon Fruit, Kiwi, Orange" -ForegroundColor Yellow
Write-Host "Architectures: EfficientNet-B0, ResNet50, MobileNetV3" -ForegroundColor Yellow
Write-Host "==============================================================" -ForegroundColor Green
Write-Host ""

$portListening = netstat -ano | Select-String ":8000" | Select-String "LISTENING"
if ($portListening) {
    Write-Host "[INFO] FruitScan server is already running on http://localhost:8000!" -ForegroundColor Green
    Write-Host "Opening http://localhost:8000 in your browser..." -ForegroundColor Cyan
    Start-Process "http://localhost:8000"
} else {
    Write-Host "Starting FastAPI Web Server on http://localhost:8000..." -ForegroundColor Green
    Write-Host "Opening http://localhost:8000 in your browser..." -ForegroundColor Gray
    Start-Process "http://localhost:8000"
    python -m uvicorn backend.server:app --host 0.0.0.0 --port 8000
}
